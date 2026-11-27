import argparse
from contextlib import redirect_stdout
import importlib.util
import io
import json
import os
import signal
import time
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import Mock, patch

MODULE = Path(__file__).resolve().parents[1] / "workflow/org_task.py"
spec = importlib.util.spec_from_file_location("org_task", MODULE)
task = importlib.util.module_from_spec(spec)
spec.loader.exec_module(task)


class OrgTaskTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.store = task.Store(self.root / "state")
        self.doc = self.root / "tasks.org"
        self.doc.write_text("#+TODO: TODO(t) PROGRESS(p) WAIT(w) REVIEW(r) | DONE(d)\n\n* TODO Fix interaction\nHuman notes\n** Details\n- [ ] Small step\n")
        self.workspace = self.root / "repo"
        self.workspace.mkdir()
        self.git("init", "-q")
        self.git("config", "user.email", "fixture@example.invalid")
        self.git("config", "user.name", "Fixture")
        (self.workspace / "source").write_text("original\n")
        self.git("add", ".")
        self.git("commit", "-qm", "fixture")
        self.env = patch.dict(os.environ, {"ORG_TASK_ROOT": str(self.store.root)}, clear=False)
        self.env.start()
        self.addCleanup(self.env.stop)
        for key in ["ORG_TASK_RUN", "ORG_TASK_ID", "CODEX_THREAD_ID", "REX_SESSION", "REX_BLOCK"]:
            patcher = patch.dict(os.environ)
            patcher.start()
            os.environ.pop(key, None)
            self.addCleanup(patcher.stop)

    def git(self, *args):
        return subprocess.run(["git", "-C", str(self.workspace), *args], check=True, capture_output=True, text=True).stdout

    def record(self, **overrides):
        first = next(h for h in task.headings(self.doc.read_text()) if h["state"])
        text, heading = task.task_at(self.doc, first["start"] + 1)
        task_id = task.assign_id(self.doc, text, heading)
        record = dict(id=task_id, document=str(self.doc), workspace=str(self.workspace),
                      harness="pi", phase="queued", run="attempt", queued_at=task.now(),
                      after=[], resources=[], review_required=False, turn_limit=60, session_ref="fixture-native-session")
        record.update(overrides)
        self.store.save(record)
        return record

    def cli(self, args):
        output = io.StringIO()
        with redirect_stdout(output):
            code = task.main(args)
        return code, output.getvalue()

    def test_selects_nearest_task_not_internal_heading_or_code(self):
        self.doc.write_text("* TODO Parent\n** Research\n#+begin_src org\n*** TODO Fake\n#+end_src\nnotes\n** WAIT Child\nquestion\n")
        _, heading = task.task_at(self.doc, 4)
        self.assertEqual(heading["title"], "Parent")
        _, heading = task.task_at(self.doc, 8)
        self.assertEqual(heading["title"], "Child")

    def test_id_preserves_schedule_properties_and_annotations(self):
        self.doc.write_text("* TODO Fix\n SCHEDULED: <2026-11-20 Fri>\n :PROPERTIES:\n :CUSTOM: human\n :END:\nannotation\n")
        text, heading = task.task_at(self.doc, 1)
        task_id = task.assign_id(self.doc, text, heading)
        updated, heading = task.task_at(self.doc, task_id=task_id)
        self.assertIn(":CUSTOM: human", updated)
        self.assertEqual(updated.count(":PROPERTIES:"), 1)
        self.assertEqual(task.assign_id(self.doc, updated, heading), task_id)
        self.assertIn("annotation", updated)

    def test_atomic_compare_rejects_concurrent_edit(self):
        original = self.doc.read_text()
        self.doc.write_text(original + "human edit\n")
        with self.assertRaisesRegex(ValueError, "Document changed"):
            task.atomic_write(self.doc, "agent rewrite", expected=original)
        self.assertIn("human edit", self.doc.read_text())

    def test_annotations_inside_managed_checkpoint_are_not_silently_overwritten(self):
        record = self.record()
        task.checkpoint(self.store, record, "PROGRESS", "Milestone", next_action="Verify")
        self.doc.write_text(self.doc.read_text().replace("Summary: Milestone", "Summary: Milestone\nHuman correction here"))
        before = self.doc.read_text()
        with self.assertRaisesRegex(ValueError, "annotated/changed"):
            task.checkpoint(self.store, record, "WAIT", "Question", next_action="Answer")
        self.assertEqual(before, self.doc.read_text())

    def test_template_uses_one_current_checkpoint_section(self):
        self.doc.write_text((task.PROJECT / "workflow/task.org").read_text())
        record = self.record()
        task.checkpoint(self.store, record, "PROGRESS", "First milestone", next_action="Verify")
        task.checkpoint(self.store, record, "WAIT", "Question", next_action="Answer")
        text = self.doc.read_text()
        self.assertEqual(text.count("# org-task checkpoint begin"), 1)
        self.assertIn("# org-task checkpoint begin", text.split("** Current checkpoint", 1)[1])
        self.assertIn("** Outcome and acceptance", text)

    def test_nested_checkpoints_do_not_replace_child_notes(self):
        self.doc.write_text("* TODO Parent\nparent note\n** TODO Child\nchild note\n")
        text, child = task.task_at(self.doc, 4)
        child_id = task.assign_id(self.doc, text, child)
        child_record = dict(id=child_id, document=str(self.doc), workspace=str(self.workspace), harness="pi")
        task.checkpoint(self.store, child_record, "WAIT", "child blocked", next_action="answer child")
        child_section = self.doc.read_text().split("** WAIT Child", 1)[1]
        text, parent = task.task_at(self.doc, 1)
        parent_id = task.assign_id(self.doc, text, parent)
        parent_record = {**child_record, "id": parent_id}
        task.checkpoint(self.store, parent_record, "PROGRESS", "parent progress", next_action="continue parent")
        self.assertEqual(self.doc.read_text().split("** WAIT Child", 1)[1], child_section)
        self.assertIn("parent note", self.doc.read_text())

    def test_review_requires_current_validation_or_meaningful_exception(self):
        record = self.record()
        with self.assertRaisesRegex(ValueError, "check -- COMMAND"):
            task.checkpoint(self.store, record, "REVIEW", "fixed", "behavior exercised", "inspect diff")
        record["validation"] = dict(exit_code=0, fingerprint=task.workspace_fingerprint(self.workspace))
        (self.workspace / "source").write_text("new changes")
        with self.assertRaisesRegex(ValueError, "stale"):
            task.checkpoint(self.store, record, "REVIEW", "fixed", "behavior exercised", "inspect diff")
        task.checkpoint(self.store, record, "REVIEW", "research complete", "source citations", "read findings",
                        exception="Read-only research; no code or executable behavior changed")
        self.assertIn("* REVIEW Fix interaction", self.doc.read_text())
        self.assertIn("Human notes", self.doc.read_text())
        self.assertIn("- [ ] Small step", self.doc.read_text())

    def test_independent_review_required_and_human_acceptance_only(self):
        record = self.record(review_required=True)
        with self.assertRaisesRegex(ValueError, "Independent review"):
            task.checkpoint(self.store, record, "REVIEW", "fixed", "browser evidence", "inspect",
                            exception="manual browser check")
        task.checkpoint(self.store, record, "REVIEW", "fixed", "browser evidence", "inspect",
                        exception="manual browser check", review="Reviewer session abc; two findings fixed")
        with self.assertRaisesRegex(ValueError, "only the human"):
            task.checkpoint(self.store, record, "DONE", "done", next_action="none")

    def test_fingerprint_includes_staged_and_untracked_and_excludes_ignored(self):
        original = task.workspace_fingerprint(self.workspace)
        (self.workspace / "source").write_text("staged")
        self.git("add", "source")
        staged = task.workspace_fingerprint(self.workspace)
        self.assertNotEqual(original, staged)
        (self.workspace / "untracked").write_text("first")
        untracked = task.workspace_fingerprint(self.workspace)
        (self.workspace / "untracked").write_text("second")
        self.assertNotEqual(untracked, task.workspace_fingerprint(self.workspace))
        (self.workspace / ".gitignore").write_text("secret.env\n")
        before = task.workspace_fingerprint(self.workspace)
        (self.workspace / "secret.env").write_text("not read")
        self.assertEqual(before, task.workspace_fingerprint(self.workspace))

    def test_stale_session_cannot_modify_current_attempt(self):
        record = self.record()
        with patch.dict(os.environ, {"ORG_TASK_ID": record["id"], "ORG_TASK_RUN": "replaced"}):
            with self.assertRaisesRegex(ValueError, "Stale"):
                self.store.current(record["id"])

    def test_orchestrator_context_can_resume_a_different_explicit_task(self):
        record = self.record(phase="stopped")
        with patch.dict(os.environ, {"ORG_TASK_ID": "parent-task", "ORG_TASK_RUN": "parent-attempt"}):
            with patch.object(task, "dispatch_once"):
                resumed = task.resume(self.store, record["id"])
        self.assertEqual(resumed["phase"], "queued")
        self.assertNotEqual(resumed["run"], "parent-attempt")

    def test_archiving_a_parent_stops_queued_descendants(self):
        self.doc.write_text("* Project :ARCHIVE:\n** TODO Queued child\n")
        record = self.record()
        with patch.object(task, "run") as runner:
            self.assertEqual(task.dispatch(self.store), [])
        runner.assert_not_called()
        with self.assertRaisesRegex(ValueError, "archived"):
            task.checkpoint(self.store, record, "PROGRESS", "should not write", next_action="none")

    def test_withdraw_queued_work_without_changing_task_intent(self):
        record = self.record()
        before = self.doc.read_text()
        self.cli(["unqueue", record["id"]])
        self.assertEqual(self.store.read(record["id"])["phase"], "stopped")
        self.assertEqual(before, self.doc.read_text())

    def test_capture_does_not_schedule_or_launch(self):
        with patch.object(task, "run") as runner:
            self.cli(["create", "Small idea", "--file", str(self.doc)])
        runner.assert_not_called()
        self.assertIn("* TODO Small idea", self.doc.read_text())
        self.assertNotIn("SCHEDULED:", self.doc.read_text())

    def test_subdirectories_of_one_worktree_share_writer_ownership(self):
        frontend = self.workspace / "frontend"
        backend = self.workspace / "backend"
        frontend.mkdir()
        backend.mkdir()
        self.assertTrue(task.conflicts(dict(workspace=str(frontend), resources=[]),
                                      dict(workspace=str(backend), resources=[])))
        outside = self.root / "independent"
        outside.mkdir()
        self.assertFalse(task.conflicts(dict(workspace=str(frontend), resources=[]),
                                       dict(workspace=str(outside), resources=[])))

    def test_dispatch_uses_rex_without_shell_interpolation(self):
        record = self.record()
        with patch.object(task, "run", return_value=argparse.Namespace(stdout='{"block_ids":["block:fixture"],"window_id":"win:fixture"}')) as runner:
            self.assertEqual(task.dispatch(self.store), [record["id"]])
        args = runner.call_args.args[0]
        self.assertIn("--focus=false", args)
        self.assertIn("--autostart=false", args)
        self.assertIn("ORG_TASK_ROOT=" + str(self.store.root), args)
        self.assertEqual(self.store.read(record["id"])["rex_block"], "block:fixture")
        self.assertEqual(self.store.read(record["id"])["phase"], "launching")

    def test_unknown_launch_is_not_retried(self):
        record = self.record()
        with patch.object(task, "run", side_effect=subprocess.CalledProcessError(1, ["rex"])) as runner:
            with self.assertRaises(subprocess.CalledProcessError):
                task.dispatch(self.store)
            self.assertEqual(task.dispatch(self.store), [])
        self.assertEqual(runner.call_count, 1)
        self.assertEqual(self.store.read(record["id"])["phase"], "unknown")

    def test_workspace_resource_dependency_and_review_admission(self):
        first = self.record(phase="active", resources=["e1-suite"])
        second_doc = self.root / "second.org"
        second_doc.write_text("* TODO Second\n :PROPERTIES:\n :ID: second\n :END:\n")
        second = {**first, "id": "second", "document": str(second_doc), "phase": "queued"}
        self.store.save(second)
        with patch.object(task, "run") as runner:
            self.assertEqual(task.dispatch(self.store), [])
            second["workspace"] = str(self.root)
            self.store.save(second)
            self.assertEqual(task.dispatch(self.store), [])
            second.update(resources=[], after=[first["id"]])
            self.store.save(second)
            self.assertEqual(task.dispatch(self.store), [])
            first["phase"] = "review"
            self.store.save(first)
            self.doc.write_text(self.doc.read_text().replace("* TODO", "* REVIEW"))
            second["after"] = []
            self.store.save(second)
            self.assertEqual(task.dispatch(self.store, review_limit=1), [])
        runner.assert_not_called()

    def test_agent_commands_keep_native_session_refs_and_model(self):
        record = self.record(model="model-id", session_ref="native-ref")
        for harness, prefix in [("pi", ["pi", "-e"]), ("codex", ["codex", "resume", "native-ref"]),
                                ("claude", ["claude", "--resume", "native-ref"])]:
            record.update(harness=harness, resuming=True)
            command = task.agent_command(self.store, record, "prompt with 'quotes' and $variables")
            self.assertEqual(command[:len(prefix)], prefix)
            self.assertEqual(command[-1], "prompt with 'quotes' and $variables")
            self.assertIn("model-id", command)

    def test_live_claude_never_types_into_terminal(self):
        record = self.record(harness="claude", runner_pid=os.getpid(), phase="idle")
        with patch.object(task, "run") as runner:
            with self.assertRaisesRegex(ValueError, "live Claude chat"):
                task.resume(self.store, record["id"], "feedback")
        runner.assert_not_called()

    def test_check_records_actual_exit_and_detects_formatting_changes(self):
        record = self.record()
        with patch.dict(os.environ, {"ORG_TASK_ID": record["id"], "ORG_TASK_RUN": record["run"]}):
            code, _ = self.cli(["check", "--", "python3", "-c", "raise SystemExit(3)"])
            self.assertEqual(code, 3)
            self.assertEqual(self.store.read(record["id"])["validation"]["exit_code"], 3)
            code, _ = self.cli(["check", "--", "python3", "-c", "from pathlib import Path; Path('source').write_text('formatted')"])
            self.assertEqual(code, 0)
            self.assertIsNone(self.store.read(record["id"])["validation"]["fingerprint"])

    def test_delegate_dry_validation_does_not_start_without_workspace(self):
        with patch.object(task, "run") as runner:
            with self.assertRaisesRegex(ValueError, "workspace"):
                self.cli(["delegate", str(self.doc), "--line", "3"])
        runner.assert_not_called()
        self.assertNotIn(":ID:", self.doc.read_text())

    def test_worktree_creation_uses_worktrunk_with_explicit_path_and_base(self):
        with patch.object(task.shutil, "which", return_value="/opt/homebrew/bin/wt") as which:
            with patch.object(task, "run") as runner:
                task.create_worktree(str(self.workspace), self.root / "repo/.worktrees/feature", "feature", "main")
        which.assert_called_once_with("wt")
        runner.assert_has_calls([
            unittest.mock.call([
                "wt", "-C", str(self.workspace), "switch", "--create", "feature", "--base", "main",
                "--path", self.root / "repo/.worktrees/feature", "--no-cd", "--format", "json",
            ], capture_output=True),
            unittest.mock.call([
                "wt", "-C", self.root / "repo/.worktrees/feature", "step", "copy-ignored", "--require-include",
            ], capture_output=True),
        ])
        self.assertEqual(runner.call_count, 2)

    def test_worktree_creation_requires_worktrunk(self):
        with patch.object(task.shutil, "which", return_value=None):
            with self.assertRaisesRegex(ValueError, "requires Worktrunk"):
                task.create_worktree(str(self.workspace), self.root / "tree", "feature", "main")

    def test_live_resume_refuses_workspace_conflict(self):
        record = self.record(phase="review", runner_pid=os.getpid())
        other = {**record, "id": "other", "phase": "active"}
        self.store.save(other)
        with patch.object(task, "send_pi") as sender:
            with self.assertRaisesRegex(ValueError, "belongs"):
                task.resume(self.store, record["id"])
        sender.assert_not_called()

    def test_moved_deleted_inactive_task_does_not_break_status(self):
        record = self.record(phase="review")
        self.doc.unlink()
        code, output = self.cli(["status", record["id"]])
        self.assertEqual(code, 0)
        self.assertEqual(json.loads(output)[0]["status"], "UNKNOWN")
        self.assertEqual(task.dispatch(self.store), [])

    def test_simultaneous_delegations_launch_only_once(self):
        fake_bin = self.root / "bin"
        fake_bin.mkdir()
        fake = fake_bin / "rex"
        launches = self.root / "launches"
        fake.write_text("#!/usr/bin/env python3\nfrom pathlib import Path\n"
                        + f"with Path({str(launches)!r}).open('a') as stream: stream.write('launch\\n')\n"
                        + "print('{\"block_ids\":[\"fixture\"]}')\n")
        fake.chmod(0o700)
        env = {**os.environ, "PATH": str(fake_bin) + os.pathsep + os.environ["PATH"]}
        args = [str(task.CLI), "delegate", str(self.doc), "--line", "3", "--workspace", str(self.workspace)]
        processes = [subprocess.Popen(args, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) for _ in range(2)]
        results = [(process.communicate(timeout=10), process.returncode) for process in processes]
        self.assertEqual(sorted(code for _, code in results), [0, 1], results)
        self.assertEqual(launches.read_text().splitlines(), ["launch"])
        self.assertEqual(len(self.store.records()), 1)

    def test_event_dispatcher_wakes_without_polling_agents(self):
        record = self.record(phase="wait")
        fake_bin = self.root / "bin"
        fake_bin.mkdir()
        fake = fake_bin / "rex"
        fake.write_text("#!/usr/bin/env python3\nprint('{\"block_ids\":[\"fixture\"]}')\n")
        fake.chmod(0o700)
        env = {**os.environ, "PATH": str(fake_bin) + os.pathsep + os.environ["PATH"]}
        process = subprocess.Popen([str(task.CLI), "dispatch", "--watch"], env=env,
                                   stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        def wait_for(condition):
            deadline = time.monotonic() + 5
            while not condition() and time.monotonic() < deadline:
                time.sleep(0.01)
            self.assertTrue(condition())
        try:
            wait_for(lambda: (self.store.root / "events.sock").exists())
            second = subprocess.run([str(task.CLI), "dispatch", "--watch"], env=env, capture_output=True, text=True, timeout=5)
            self.assertEqual(second.returncode, 1)
            self.assertIn("Another dispatcher", second.stderr)
            record["phase"] = "queued"
            self.store.save(record)
            self.store.wake()
            wait_for(lambda: self.store.read(record["id"])["phase"] == "launching")
        finally:
            process.send_signal(signal.SIGINT)
            _, error = process.communicate(timeout=5)
        self.assertNotIn("Traceback", error)
        self.assertFalse((self.store.root / "events.sock").exists())

    def test_id_can_be_assigned_to_a_heading_without_final_newline(self):
        self.doc.write_text("* TODO Last line")
        text, heading = task.task_at(self.doc, 1)
        task_id = task.assign_id(self.doc, text, heading)
        self.assertEqual(task.task_at(self.doc, task_id=task_id)[1]["title"], "Last line")

    def test_checkpoint_bookkeeping_in_repo_does_not_invalidate_validation(self):
        self.doc = self.workspace / "task.org"
        self.doc.write_text("* TODO Local document\nHuman annotation\n")
        record = self.record()
        record["validation"] = dict(exit_code=0, fingerprint=task.workspace_fingerprint(self.workspace, self.doc))
        task.checkpoint(self.store, record, "REVIEW", "fixed", "selected test", "inspect")
        with patch.dict(os.environ, {"ORG_TASK_ID": record["id"], "ORG_TASK_RUN": record["run"]}):
            self.cli(["verify-ready"])
        self.assertEqual(self.store.read(record["id"])["phase"], "review")

    def test_file_local_states_are_extended_without_losing_custom_keywords(self):
        self.doc.write_text("#+TODO: TODO(t) NEXT(n) | DONE(d)\n* TODO Fix\n")
        record = self.record()
        task.checkpoint(self.store, record, "WAIT", "Question", next_action="Answer it")
        self.assertIn("#+TODO: TODO(t) NEXT(n) WAIT | DONE(d)", self.doc.read_text())
        self.assertIn("* WAIT Fix", self.doc.read_text())

    def test_ready_is_rechecked_after_parallel_or_late_changes(self):
        record = self.record()
        record["validation"] = dict(exit_code=0, fingerprint=task.workspace_fingerprint(self.workspace))
        task.checkpoint(self.store, record, "REVIEW", "fixed", "focused test passed", "inspect diff")
        (self.workspace / "source").write_text("late change")
        with patch.dict(os.environ, {"ORG_TASK_ID": record["id"], "ORG_TASK_RUN": record["run"]}):
            self.cli(["verify-ready"])
        self.assertEqual(self.store.read(record["id"])["phase"], "active")
        self.assertIn("* PROGRESS", self.doc.read_text())

    def test_disappeared_runner_needs_confirmation_not_a_duplicate(self):
        record = self.record(phase="active", runner_pid=None)
        with self.assertRaisesRegex(ValueError, "confirmed-stopped"):
            task.resume(self.store, record["id"])

    def test_interrupted_runner_preserves_a_surviving_native_process_claim(self):
        record = self.record(phase="launching")
        child = Mock(pid=os.getpid())
        child.wait.side_effect = KeyboardInterrupt()
        child.poll.return_value = None
        with patch.object(task.subprocess, "Popen", return_value=child):
            with self.assertRaises(KeyboardInterrupt):
                task.execute(self.store, record["id"], record["run"])
        saved = self.store.read(record["id"])
        self.assertEqual(saved["phase"], "unknown")
        self.assertEqual(saved["native_pid"], os.getpid())
        self.assertTrue(task.owner_alive(saved))
        with self.assertRaisesRegex(ValueError, "process still exists"):
            self.cli(["release", record["id"], "--confirmed-stopped"])

    def test_real_cli_wrapper_with_fake_native_harnesses(self):
        fake_bin = self.root / "bin"
        fake_bin.mkdir()
        fake = '''#!/usr/bin/env python3
import os, subprocess, sys
cli = os.environ['ORG_TASK_CLI']
if os.environ.get('FIXTURE_FAIL'):
    raise SystemExit(7)
subprocess.run([cli, 'attach', '--session', 'native-fixture'], check=True)
subprocess.run([cli, 'check', '--', sys.executable, '-c', 'assert 2 + 2 == 4'], check=True)
subprocess.run([cli, 'checkpoint', '--status', 'REVIEW', '--summary', 'Fixture outcome',
                '--evidence', 'Executed the selected fixture assertion', '--next', 'Inspect result'], check=True)
'''
        for harness in ["pi", "codex", "claude"]:
            binary = fake_bin / harness
            binary.write_text(fake)
            binary.chmod(0o700)
            record = self.record(phase="launching", harness=harness)
            env = {**os.environ, "PATH": str(fake_bin) + os.pathsep + os.environ["PATH"]}
            result = subprocess.run([str(task.CLI), "run", record["id"], "--run", record["run"]],
                                    env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            saved = self.store.read(record["id"])
            self.assertEqual(saved["session_ref"], "native-fixture")
            self.assertEqual(saved["phase"], "review")
            self.assertIsNone(saved["runner_pid"])
            self.assertNotIn("* DONE", self.doc.read_text())
            self.doc.write_text(self.doc.read_text().replace("* REVIEW", "* TODO"))
        record = self.record(phase="launching")
        env["FIXTURE_FAIL"] = "1"
        result = subprocess.run([str(task.CLI), "run", record["id"], "--run", record["run"]],
                                env=env, capture_output=True, text=True)
        self.assertEqual(result.returncode, 7)
        self.assertEqual(self.store.read(record["id"])["phase"], "error")
        self.assertNotIn("* REVIEW", self.doc.read_text())

    def test_record_permissions_and_path_traversal(self):
        record = self.record()
        path = self.store.directory(record["id"]) / "run.json"
        self.assertEqual(path.stat().st_mode & 0o777, 0o600)
        with self.assertRaises(ValueError):
            self.store.read("../../outside")


if __name__ == "__main__":
    unittest.main()
