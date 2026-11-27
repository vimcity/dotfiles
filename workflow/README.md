# Org tasks, native agents, Rex

Small workflow glue, not a replacement agent harness. Python 3.10+, Rex, and the selected native agent are required; Worktrunk is required only when using `--worktree`. Pi integration targets the installed Pi 1.5 lifecycle (`agent_before_settle`); other versions need that API. The workflow installs no package, model service, database, or background daemon.

## Start here

The dotfiles installer already links `bin/` into the shell's scripts path and `pi/extensions/` into Pi. `bin/org-task` can also be invoked directly; symlinks are supported. Launching Pi through this CLI explicitly loads the companion extension, so the task workflow does not depend on skill discovery or modifying shared repository instructions.

```sh
org-task create 'Investigate the unexpected UI behavior'  # capture only, unscheduled
org-task inspect ~/Documents/org/todos.org --line 20      # read only
org-task organize ~/Documents/org/inbox.org              # agent organizes documents only
org-task delegate ~/Documents/org/todos.org --line 20 --workspace ~/Projects/CMT-Reboot
org-task status                                         # native session, workspace, Rex placement, attempt activity
org-task resume TASK_ID                                 # explicitly apply current saved feedback
```

Use the actual heading line, not the example's 20. Nothing starts until `delegate`, `organize`, or an explicit `resume`. `organize` opens a normal agent conversation authorized only to organize the supplied document and specific related links; it does not autonomously execute the resulting tasks.

- `--harness pi|codex|claude`; optional `--model MODEL` passes the native model selector unchanged.
- Workspace is explicit or inferred from one existing `WORKSPACE`/`REPO` property or project path in the task. No cwd guessing or vault-wide repository search. An interpreting agent can resolve ambiguous links before calling the CLI.
- `--worktree PATH --base REF [--branch NAME]` creates an explicitly selected Git worktree through Worktrunk (`wt`). Uncommitted base changes are not copied. Worktrunk's post-start hook copies only ignored files selected by a `.worktreeinclude` allowlist in the source worktree. The command does not clean up branches/worktrees; agent sessions remain in their native session stores, but resuming code work requires the checkout to exist.
- `--after TASK_ID` waits for that enrolled task's Org heading to be DONE. Repeat it for multiple prerequisites. Dependencies are human acceptance by default, not process exit or self-reported readiness.
- `--resource e1-suite` prevents overlap for that named resource. Repeat for other conflicts. Declare shared ports/apps/test environments where appropriate; there is no automatic global port allocator.
- `--review-required` requires a recorded independent review reference and findings/disposition before REVIEW.
- `--turn-limit 60`, optional `--token-limit N` and `--max-cost USD` limit **Pi** attempts. Cost uses configured model prices and native reported usage; it is an estimate, not a billing guarantee. A cost cap refuses an unpriced model. These are between-response guards and can overshoot by the current response/tool batch, not hard provider spending limits. Token/cost totals persist; explicit resume resets the response allowance only. Raise an exhausted allowance explicitly with `resume TASK_ID --token-limit N` / `--max-cost USD`; `--turn-limit N` adjusts the response allowance. These counters cover the primary Pi session's reported usage; child-agent costs are not aggregated. No gateway accounting, monthly allocation, or automatic provider switching.

## Neovim

After loading the updated Org config:

| Action | Command / binding |
| --- | --- |
| Delegate current task | `:OrgTaskDelegate [pi|codex|claude] [workspace]`, `<leader>otd` |
| Resume with saved notes | `:OrgTaskResume`, `<leader>otr` |
| Inspect native/Rex references | `:OrgTaskStatus`, `<leader>ots` |
| Organize current brain dump only | `:OrgTaskOrganize`, `<leader>otg` |
| Needs me | Agenda (`<leader>oa`), then `m` |
| Set a named state | Existing `cit` in Org / `t` in agenda, then `t`, `p`, `w`, `r`, or `d` |

Save annotations before delegate/resume. Disk changes trigger `checktime`, not forced buffer replacement. Unsaved human buffers cannot be protected by a CLI filesystem lock: retain Neovim's file-change warning, reread/merge before saving, and never force-write a stale buffer. Org saves also reconsider already-delegated queued tasks; they do not delegate captured tasks.

Global states: TODO, PROGRESS, WAIT, REVIEW, DONE. WAIT is an external dependency/question, not a scheduling choice. Unscheduled/deprioritized work can be TODO. Delete/archive unwanted work yourself. No HOLD/DROPPED taxonomy. Native fast-access menus avoid cycling through every state.

The agenda now includes `plans/**/*.org`; Markdown remains linked context. Existing file-local `#+TODO:` declarations are respected. When checkpointing a missing WAIT/REVIEW state, the CLI adds it to that file's first sequence without removing its custom keywords.

## Documents and feedback

A small task body is sufficient. Larger work can use [task.org](task.org); omit unused sections. TODO headings represent independently prioritized/delegated outcomes, checkboxes represent internal steps. A task may involve several repositories. A plan and handoff are the same document; do not duplicate their task status elsewhere.

Capture, organize, and delegate are different actions. A brain dump touching three existing outcomes should update those documents, not create three competing copies. Organization is model interpretation; launch admission and resource checks are deterministic.

The CLI assigns an Org ID on delegation. Native session IDs and Rex IDs remain native references. Private bookkeeping under `$ORG_TASK_ROOT` (default `$HOME/.local/state/org-task`) has one current `run.json` per enrolled task plus control/lock files. Keep runtime state outside your source workspaces. It stores routing, attempt ownership, declared limits and the latest validation receipt—not transcripts or a second authoritative business status. Private attempt nonces reject stale worker updates; users do not manage feedback IDs.

- Chat feedback is immediate. Record material decisions at the next meaningful checkpoint.
- Org feedback is ordinary prose until an explicit `resume`. Read it with the live conversation; mark addressed/deferred notes in place.
- `resume TASK_ID --feedback 'Clarification'` adds explicit continuation context without a new ticket.
- `resume TASK_ID --fresh` starts a fresh native session only after the original runner exits.
- `unqueue TASK_ID` withdraws pending delegation without deleting or rescheduling the task.
- After refiling, `relink TASK_ID NEW_FILE` verifies the same ID exists in the destination. No whole-vault search/index is maintained.
- Only the human marks DONE, archives, deletes tasks, or authorizes destructive cleanup. Deleting/moving an active task stops dispatch until its ownership is reconciled; deleting inactive work does not launch anything.

Checkpoints replace only delimited bookkeeping in the task's `Current checkpoint` section (or its own heading body when no such section exists) and its state. Child tasks and other text are preserved. Put annotations in Feedback/findings, outside the managed markers. If someone edits inside the managed block, its stored digest detects that and refuses replacement rather than dropping the annotations; preserve/move those notes and remove the old marker lines before regenerating a checkpoint. Updates compare the file read with current disk contents before atomic replacement. This detects ordinary competing edits but is not a transactional editor/filesystem protocol; a non-cooperating writer can still race the final replacement. Never rewrite an entire plan from a cached copy.

## Execution and continuation

Pi task-mode uses one bounded continuation owner: the companion extension. **Do not start `/goal` simultaneously.** Ordinary Pi sessions still work normally and the extension is inert without task environment variables. Startup/reload uses native session discovery and records the exact native session file. Continuation uses `agent_before_settle`, activity uses native Pi/Rex status, and `agent_settled` never proves success.

The Pi adapter:

- Continues safe known next steps until a REVIEW/WAIT checkpoint, user interruption, provider error, repeated identical tool failure (three attempts), response limit or optional usage limit.
- Warns near limits so the agent can checkpoint; a hard stop cannot make a dead model write a final summary.
- Exposes `task_checkpoint` and `/task-pause`, `/task-resume`.
- Uses a private Unix socket for explicit live continuation, not simulated keystrokes. Acknowledgement means queued, not that work succeeded. There is no automatic retry after ambiguous delivery.
- Records usage from native session entries; response counts survive reload. A fresh/resumed attempt still verifies its task against live files.

Cross-harness behavior is deliberately explicit:

| Adapter | Native interaction | Continuation / limits |
| --- | --- | --- |
| Pi | Original interactive TUI in Rex; direct takeover | Automatic bounded continuation; private live feedback socket; usage guards |
| Codex | Original TUI, exact `resume`; agent first registers `$CODEX_THREAD_ID` using `org-task attach` | Native `codex queue --thread ... --resume` for live feedback; continuation/readiness procedure in kickoff instructions, not Pi-level enforcement |
| Claude | Original TUI with preassigned `--session-id`; exact `--resume` after exit | Direct chat while live; explicit native resume after exit. No unverified live API or terminal injection |

All three can run the same check/checkpoint commands. Codex must register its real thread before REVIEW. A zero native process exit becomes stopped, never REVIEW/DONE. Native Codex/Claude cost/turn/token enforcement is **not** claimed: only Pi currently enforces the workflow usage guards; token/cost-cap requests for those adapters are rejected. Existing native sandbox/approval settings are inherited, never silently changed to YOLO. Shared checkout ownership for untracked interactive sessions remains an operator responsibility.

## Local verification and readiness

Inside a delegated session, environment variables identify the current task/attempt:

```sh
org-task attach --session EXACT_NATIVE_SESSION_REFERENCE  # Pi does this automatically
org-task check -- python3 -m unittest discover -s tests -p 'test_example.py'
org-task checkpoint --status PROGRESS --summary 'Milestone reached' --next 'Verify interaction'
org-task checkpoint --status REVIEW --summary 'Behavior fixed' \
  --evidence 'Focused regression executed; browser interaction exercised; limitations ...' \
  --next 'Inspect the diff and behavior' --review 'Reviewer session/report; findings and disposition'
org-task checkpoint --status WAIT --summary 'Blocked by missing access' \
  --evidence 'Exact sanitized failure' --next 'Operator supplies the required access/decision'
```

`check` runs argv directly in the selected workspace, preserves output in the terminal and returns the actual exit code. It fingerprints HEAD, tracked working changes and untracked nonignored file contents (excluding the authoritative task document so checkpoint bookkeeping does not invalidate itself); successful checks that themselves change files need a subsequent clean check. Submodule internals, ignored files, running-app identity and external environments are not attested by this fingerprint.

REVIEW requires a native session, summary, acceptance evidence, next inspection action, and either a successful current validation receipt or an explicit `--exception` explaining non-command verification. Required review needs a nonempty review reference/disposition. Pi rechecks command verification at its final boundary to catch late changes. Receipts establish execution/currentness, **not test quality or truthful independent review**; interpretation and human acceptance still matter.

For research/manual checks, `--exception 'Read-only research; verified sources ...'` is intentional. Do not run `true` to make an irrelevant test look green. Record screenshots/traces/report references when useful; no forced artifact store.

Local execution is the default. CMT's `bin/dev-tomcat.sh` supports app/debug/Vite/Redis port overrides; read the selected worktree's script before use. Microservice `.vscode/launch.json`/tasks can reveal main class, module, VM args and local profile, but may be stale: verify against source. Do not read secret env files. Docker, installs, Jenkins builds/deploys, commits, publication, messages, cloud writes and cleanup are not implied by delegation. AWS is read-only. QA/deployment context tools are consulted only when relevant.

## Admission and Rex

Default: two active attempts, stop admitting at three REVIEW tasks. Shared workspace/resource ownership is held while the task's native runner remains alive, including an idle review conversation. Exit that conversation before assigning its workspace to another task; the recorded session stays resumable. Separate worktrees can proceed independently. No elapsed-human-time estimates or token-capacity guessing.

Explicit delegation/checkpoint/exit and Org saves reconsider the queue. For configurable limits or headless dependency updates, optionally run:

```sh
org-task dispatch --watch --concurrency 2 --review-limit 3
```

This foreground dispatcher uses a local event socket, not terminal polling or periodic model calls. It can run in a Rex tab. It is optional; normal commands dispatch once themselves. A second watcher is refused. If killed ungracefully, verify it stopped before removing its stale `$ORG_TASK_ROOT/events.sock`; no blind socket replacement or automatic restart loop.

Agents start as unfocused, kept-open Rex tabs in the supplied/inherited Rex session. Use Rex's own session/tab switcher to enter the conversation. `status`/`locate` retain placement and native references. No client GUI Remote Control or remote host is required. Dedicated Rex sessions can be created normally and passed with `--rex-session SESSION`.

Apps, tests, logs and TUI verification can use additional Rex panes through the normal Rex skill. No new terminal runtime is introduced. Detached blocks are available through Rex's native API, but this first implementation defaults to visible tabs.

## Failure and recovery

- No retry/rerouting on an external launch/service/permission failure. An uncertain Rex launch stays `unknown`: inspect before trying anything else.
- A vanished runner in an active/unknown state, or a stale Pi control socket, requires `release TASK_ID --confirmed-stopped` after inspection. It removes only that stale task socket and never kills a process. Then resume the recorded native session. This avoids orphaned native agents becoming duplicate writers.
- Normal native exit preserves the session and last checkpoint. Process exit is not acceptance. A killed model cannot write a handoff; resume its native session and verify live files.
- If an original Rex pane disappeared, normal resume can launch the same native session into a new tab after ownership is reconciled. Old pane IDs are not task identity. `rex-resume` remains separate optional pane recovery and is not changed here.
- No automatic branch/worktree/session cleanup or plan archival.
- These instructions, locks and checkpoints are not a security sandbox. Existing native restrictions remain in effect; no new sandbox is installed.

## Verification of this implementation

```sh
python3 -m unittest discover -s tests -p 'test_org_task.py'
PI_MONO=~/Projects/pi-mono node --test tests/org-task-extension.test.mjs
ORG_PATH="$(mktemp -d)" nvim --headless -u NONE -i NONE -l tests/org-task-editor.test.lua
```

Tests use temporary Org/Git fixtures, fake native agents, and mocked Rex launch results. They do not call models, work MCPs, application deployments, or your live tasks. The Pi test uses the already-installed checkout's Jiti/TypeBox, installing nothing. Real Rex/native-agent takeover and application verification remain the first supervised pilot; successful fixture tests are not a claim that those integrations have been exercised live.
