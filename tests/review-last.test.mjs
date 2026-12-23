import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtemp, readFile, readdir, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import reviewLast, { createCheckpoint, findWorkspace } from "../pi/extensions/review-last.ts";

async function repo(t) {
  const root = await mkdtemp(join(tmpdir(), "pi-review-test-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const git = (...args) => execFileSync("git", ["-C", root, ...args], { encoding: "utf8" });
  const file = (name, content) => writeFile(join(root, name), content);
  git("init", "-q");
  return { root, git, file };
}

test("captures dirty and untracked baselines without staging or writing to the repository", async (t) => {
  const { root, git, file } = await repo(t);
  await file(".gitignore", "ignored.txt\n");
  await file("tracked.txt", "staged line\n");
  git("add", ".");
  await file("tracked.txt", "pre-existing edit\n");
  await file("delete me.txt", "old untracked content\n");
  const workspace = await findWorkspace(root);
  const index = await readFile(workspace.index);
  const objects = await readdir(workspace.objects, { recursive: true });
  const checkpoint = await createCheckpoint(workspace);
  t.after(checkpoint.dispose);

  await file("tracked.txt", "pre-existing edit\nagent addition\n");
  await file("new.txt", "new untracked content\n");
  await file("ignored.txt", "ignored content\n");
  await rm(join(root, "delete me.txt"));
  assert.equal(await checkpoint.finish(), true);
  const patch = await readFile(checkpoint.patch, "utf8");
  assert.match(patch, /^\+agent addition$/m);
  assert.match(patch, /^ pre-existing edit$/m);
  assert.match(patch, /^\+new untracked content$/m);
  assert.match(patch, /^-old untracked content$/m);
  assert.doesNotMatch(patch, /staged line|ignored content/);
  assert.deepEqual(await readFile(workspace.index), index);
  assert.deepEqual(await readdir(workspace.objects, { recursive: true }), objects);
});

test("no changes in an empty unborn worktree", async (t) => {
  const { root } = await repo(t);
  const checkpoint = await createCheckpoint(await findWorkspace(root));
  t.after(checkpoint.dispose);
  assert.equal(await checkpoint.finish(), false);
});

test("a linked worktree uses its own index and reads shared Git objects", async (t) => {
  const { root, git, file } = await repo(t);
  await file("tracked.txt", "base\n");
  git("add", ".");
  git("-c", "user.name=Test", "-c", "user.email=test@example.test", "commit", "-qm", "base");
  const linked = join(root, "linked space");
  git("worktree", "add", "--detach", linked);
  const workspace = await findWorkspace(linked);
  const index = await readFile(workspace.index);
  const checkpoint = await createCheckpoint(workspace);
  t.after(checkpoint.dispose);
  await writeFile(join(linked, "tracked.txt"), "new content\n");
  assert.equal(await checkpoint.finish(), true);
  assert.match(await readFile(checkpoint.patch, "utf8"), /^\+new content$/m);
  assert.deepEqual(await readFile(workspace.index), index);
  assert.equal(await readFile(join(root, "tracked.txt"), "utf8"), "base\n");
});

test("Rex gets a pane-scoped settled patch, not subsequent workspace edits", async (t) => {
  const { root, file } = await repo(t);
  const { root: home } = await repo(t);
  const events = {};
  const oldEnv = { HOME: process.env.HOME, REX_BLOCK: process.env.REX_BLOCK };
  process.env.HOME = home;
  process.env.REX_BLOCK = "block:test-pane";
  t.after(() => {
    for (const [key, value] of Object.entries(oldEnv)) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  });
  reviewLast({ on: (name, callback) => events[name] = callback });
  await events.session_start();
  const ctx = { cwd: root, hasUI: true, isProjectTrusted: () => true,
    ui: { notify: (message) => assert.fail(message) } };
  const patch = join(home, ".cache", "pi", "review-last", "test-pane.patch");

  await events.before_agent_start({ messageType: "user" }, ctx);
  await assert.rejects(readFile(patch), { code: "ENOENT" });
  await events.tool_call({ toolName: "write" }, ctx);
  await file("review.txt", "end of agent run\n");
  await events.agent_settled({ aborted: false }, ctx);
  await file("review.txt", "user edit after the run\n");
  assert.match(await readFile(patch, "utf8"), /^\+end of agent run$/m);
  assert.doesNotMatch(await readFile(patch, "utf8"), /user edit after the run/);

  // A turn without a mutating tool call captures nothing, so no patch appears.
  await events.before_agent_start({ messageType: "user" }, ctx);
  await assert.rejects(readFile(patch), { code: "ENOENT" });
  await events.agent_settled({ aborted: false }, ctx);
  await assert.rejects(readFile(patch), { code: "ENOENT" });

  // Read-only tool calls never arm the checkpoint, even when files change.
  await events.before_agent_start({ messageType: "user" }, ctx);
  await events.tool_call({ toolName: "read" }, ctx);
  await file("review.txt", "changed without a capture\n");
  await events.agent_settled({ aborted: false }, ctx);
  await assert.rejects(readFile(patch), { code: "ENOENT" });

  await events.before_agent_start({ messageType: "user" }, ctx);
  await events.tool_call({ toolName: "bash" }, ctx);
  await file("review.txt", "another run\n");
  await events.agent_settled({ aborted: false }, ctx);
  await events.session_shutdown();
  await assert.rejects(readFile(patch), { code: "ENOENT" });
});
