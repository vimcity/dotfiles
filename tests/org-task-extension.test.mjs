import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, realpathSync, rmSync, statSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { promisify } from "node:util";
import { execFile } from "node:child_process";
import { afterEach, beforeEach, test } from "node:test";
import { fileURLToPath } from "node:url";

const project = resolve(dirname(fileURLToPath(import.meta.url)), "..");
if (!process.env.PI_MONO) throw new Error("Set PI_MONO to the installed Pi source checkout; no packages are installed by this test");
const require = createRequire(join(process.env.PI_MONO, "package.json"));
const { createJiti } = require("jiti");
const jiti = createJiti(import.meta.url, { alias: { typebox: require.resolve("typebox") } });
const extension = await jiti.import(join(project, "pi/extensions/org-task.ts"), { default: true });
const exec = promisify(execFile);
const cli = join(project, "bin/org-task");
let root, events, commands, tools, ctx, entries, messages, notices, aborted;
let originalEnv;

const recordPath = () => join(root, "state/task/run.json");
const record = () => JSON.parse(readFileSync(recordPath(), "utf8"));
const emit = async (name, event = {}) => events.get(name)?.(event, ctx);

beforeEach(async () => {
  originalEnv = { ...process.env };
  root = realpathSync(mkdtempSync(join(tmpdir(), "org-task-")));
  execFileSync("python3", ["-c", "from pathlib import Path; import sys; Path(sys.argv[1]).mkdir(parents=True)", join(root, "state/task")]);
  writeFileSync(join(root, "task.org"), "* PROGRESS Example\n :PROPERTIES:\n :ID: task\n :END:\nHuman annotation\n");
  writeFileSync(recordPath(), JSON.stringify({
    id: "task", run: "attempt", phase: "active", workspace: root, harness: "pi",
    document: join(root, "task.org"), queued_at: "2026-11-17", after: [], resources: [],
    turn_limit: 5, runner_pid: process.pid, review_required: false,
  }));
  delete process.env.ORG_TASK_AGENT_PID;
  Object.assign(process.env, {
    ORG_TASK_ID: "task", ORG_TASK_RUN: "attempt", ORG_TASK_ROOT: join(root, "state"), ORG_TASK_CLI: cli,
  });
  events = new Map(); commands = new Map(); tools = new Map();
  entries = []; messages = []; notices = []; aborted = 0;
  ctx = {
    cwd: root,
    sessionManager: { getSessionFile: () => join(root, "native.jsonl"), getBranch: () => entries },
    model: { cost: { input: 1, output: 1 } },
    isIdle: () => true,
    abort: () => { aborted += 1; },
    ui: { notify: (...args) => notices.push(args) },
  };
  extension({
    on: (name, handler) => events.set(name, handler),
    registerCommand: (name, command) => commands.set(name, command),
    registerTool: (tool) => tools.set(tool.name, tool),
    sendUserMessage: (...args) => messages.push(args),
  });
  await emit("session_start");
});

afterEach(async () => {
  await emit("session_shutdown");
  process.env = originalEnv;
  rmSync(root, { recursive: true, force: true });
});

test("native children do not inherit ownership of the parent task integration", () => {
  process.env.ORG_TASK_AGENT_PID = "a-different-native-process";
  const childEvents = new Map();
  extension({ on: (name, handler) => childEvents.set(name, handler) });
  assert.equal(childEvents.size, 0);
});

test("attaches native session and private control socket without a model call", () => {
  assert.equal(record().session_ref, join(root, "native.jsonl"));
  assert.equal(statSync(join(root, "state/task/control.sock")).mode & 0o777, 0o600);
  assert.equal(messages.length, 0);
});

test("continues known work, but WAIT prevents both continuation and false readiness", async () => {
  assert.equal((await emit("agent_before_settle", { entries: [] })).continue, true);
  const result = await tools.get("task_checkpoint").execute("call", {
    status: "WAIT", summary: "Need expected behavior", evidence: "Conflicting requirements", next: "Operator decides A or B",
  });
  assert.notEqual(result.isError, true);
  assert.equal(await emit("agent_before_settle", { entries: [] }), undefined);
  await emit("turn_end", { message: { role: "assistant", stopReason: "stop" } });
  await emit("agent_settled", { aborted: false });
  assert.equal(record().phase, "wait");
  assert.match(readFileSync(join(root, "task.org"), "utf8"), /\* WAIT Example/);
});

test("readiness tool refuses unsupported claims; research exception stays explicit", async () => {
  const params = { status: "REVIEW", summary: "Learned", evidence: "Cited source", next: "Read findings" };
  assert.equal((await tools.get("task_checkpoint").execute("call", params)).isError, true);
  const accepted = await tools.get("task_checkpoint").execute("call", {
    ...params, exception: "Read-only research; no executable changes",
  });
  assert.notEqual(accepted.isError, true);
  assert.equal(record().phase, "review");
});

test("response limit stops instead of scheduling endless turns", async () => {
  const state = record(); state.turn_limit = 1; writeFileSync(recordPath(), JSON.stringify(state));
  entries.push({ type: "message", message: { role: "assistant", usage: { totalTokens: 20, cost: { total: 0.02 } } } });
  await emit("turn_end", { message: { role: "assistant", stopReason: "stop" } });
  assert.equal(record().tokens, 20);
  assert.equal(record().estimated_cost, 0.02);
  assert.equal(record().phase, "stopped");
  assert.equal(aborted, 1);
  assert.equal(await emit("agent_before_settle", { entries: [] }), undefined);
  assert.equal((await emit("tool_call")).block, true);
});

test("provider error or user pause cannot turn into an automatic continuation", async () => {
  await emit("turn_end", { message: { role: "assistant", stopReason: "error" } });
  assert.equal(await emit("agent_before_settle", { entries: [] }), undefined);
  await commands.get("task-resume").handler("", ctx);
  assert.equal(messages.length, 1);
  await commands.get("task-pause").handler("", ctx);
  assert.equal((await emit("tool_call")).terminate, true);
});

test("live resume uses the private socket, not terminal injection", async () => {
  await exec(cli, ["resume", "task", "--feedback", "Use the latest saved requirement"], { env: process.env });
  assert.equal(messages.length, 1);
  assert.match(messages[0][0], /Use the latest saved requirement/);
  assert.deepEqual(messages[0][1], { deliverAs: "followUp" });
});

test("repeated identical tool errors stop useful-work retries", async () => {
  const failure = { toolName: "bash", input: { command: "failing-check" }, isError: true };
  await emit("tool_result", failure);
  await emit("tool_result", failure);
  assert.equal(aborted, 0);
  await emit("tool_result", failure);
  assert.equal(aborted, 1);
  assert.equal(record().phase, "stopped");
});

test("exhausted usage prevents a new response, not just the next continuation", async () => {
  const state = record(); state.token_limit = 100; state.tokens = 100;
  writeFileSync(recordPath(), JSON.stringify(state));
  await emit("before_agent_start");
  assert.equal(aborted, 1);
  assert.equal((await emit("tool_call")).block, true);
});

test("a model switch cannot bypass an estimated cost cap with unknown pricing", async () => {
  const state = record(); state.max_cost = 1;
  writeFileSync(recordPath(), JSON.stringify(state));
  ctx.model.cost = { input: 0, output: 0 };
  await emit("before_agent_start");
  assert.equal(aborted, 1);
  assert.match(notices.at(-1)[0], /unpriced/);
});

test("a replaced attempt cannot continue or update state", async () => {
  const state = record(); state.run = "replacement"; writeFileSync(recordPath(), JSON.stringify(state));
  await assert.rejects(() => exec(cli, ["checkpoint", "--status", "WAIT", "--summary", "stale", "--next", "none"], { env: process.env }));
  assert.equal(await emit("agent_before_settle", { entries: [] }), undefined);
  assert.equal(record().run, "replacement");
});
