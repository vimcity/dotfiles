import { execFile } from "node:child_process";
import { chmod, unlink } from "node:fs/promises";
import { createServer, type Server } from "node:net";
import { join } from "node:path";
import { promisify } from "node:util";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";

const exec = promisify(execFile);

type TaskRecord = {
  id: string;
  run: string;
  workspace: string;
  phase: string;
  turn_limit: number;
  token_limit?: number;
  max_cost?: number;
  estimated_cost?: number;
  tokens?: number;
  responses?: number;
};

export default function orgTask(pi: ExtensionAPI): void {
  const id = process.env.ORG_TASK_ID;
  const cli = process.env.ORG_TASK_CLI;
  const root = process.env.ORG_TASK_ROOT;
  const attempt = process.env.ORG_TASK_RUN;
  if (!id || !cli || !root || !attempt) return;
  // Native children inherit task context, but must not take over the parent's session/socket.
  const owner = process.env.ORG_TASK_AGENT_PID;
  if (owner && owner !== String(process.pid)) return;
  process.env.ORG_TASK_AGENT_PID = String(process.pid);

  let server: Server | undefined;
  let ownsSocket = false;
  let record: TaskRecord;
  let halted = false;
  let turns = 0;
  let warned = false;
  const failures = new Map<string, number>();
  let usageBaseline = { tokens: 0, cost: 0 };
  let savedUsage = { tokens: 0, cost: 0 };
  const socketPath = join(root, id, "control.sock");

  async function call(args: string[]): Promise<string> {
    const result = await exec(cli!, args, { maxBuffer: 1024 * 1024 });
    return result.stdout;
  }

  async function refresh(): Promise<TaskRecord> {
    const records = JSON.parse(await call(["status", id!])) as TaskRecord[];
    record = records[0];
    if (record.run !== attempt) throw new Error("This task attempt was replaced; resume the current task instead");
    return record;
  }

  function usage(ctx: ExtensionContext): { tokens: number; cost: number } {
    let tokens = 0;
    let cost = 0;
    for (const entry of ctx.sessionManager.getBranch()) {
      if (entry.type !== "message" || entry.message.role !== "assistant") continue;
      tokens += entry.message.usage.totalTokens;
      cost += entry.message.usage.cost.total;
    }
    return { tokens, cost };
  }

  async function stop(ctx: ExtensionContext, reason: string): Promise<void> {
    halted = true;
    ctx.abort();
    try {
      await call(["lifecycle", "--phase", "stopped"]);
    } catch (error) {
      ctx.ui.notify(`Stopped locally; bookkeeping failed: ${String(error)}`, "error");
    }
    ctx.ui.notify(`${reason}. Resume explicitly after inspecting the task/session.`, "warning");
  }

  async function close(): Promise<void> {
    if (!server) return;
    const closing = server;
    server = undefined;
    await new Promise<void>((resolve) => closing.close(() => resolve()));
    if (ownsSocket) {
      ownsSocket = false;
      await unlink(socketPath).catch((error: NodeJS.ErrnoException) => {
        if (error.code !== "ENOENT") throw error;
      });
    }
  }

  pi.on("session_start", async (_event, ctx) => {
    try {
      await refresh();
      if (ctx.cwd !== record.workspace) throw new Error("Task workspace does not match this Pi session");
      const ref = ctx.sessionManager.getSessionFile();
      if (ref) await call(["attach", "--session", ref]);
      savedUsage = { tokens: record.tokens ?? 0, cost: record.estimated_cost ?? 0 };
      usageBaseline = usage(ctx);
      turns = record.responses ?? 0;
      warned = false;
      failures.clear();
      halted = false;
      if (record.max_cost && !Object.values(ctx.model?.cost ?? {}).some((price) => typeof price === "number" && price > 0)) {
        throw new Error("Cost cap requested, but this model has no usable configured prices");
      }
      server = createServer((connection) => {
        connection.setTimeout(5000, () => connection.destroy());
        let buffer = "";
        let handled = false;
        connection.on("error", (error) => console.error(`org-task control: ${String(error)}`));
        connection.on("data", (data) => {
          if (handled) return;
          buffer += data.toString();
          if (buffer.length > 128 * 1024) {
            connection.destroy();
            return;
          }
          if (!buffer.includes("\n")) return;
          handled = true;
          try {
            const request = JSON.parse(buffer.slice(0, buffer.indexOf("\n"))) as {
              run: string; action: string; message: string;
            };
            if (request.run !== attempt || request.action !== "resume" || !request.message?.trim()) {
              throw new Error("Invalid or stale continuation request");
            }
            halted = false;
            turns = 0;
            warned = false;
            failures.clear();
            // The CLI holds the bookkeeping lock until delivery is acknowledged.
            connection.end('{"ok":true}\n', () => {
              try {
                pi.sendUserMessage(request.message, { deliverAs: "followUp" });
              } catch (error) {
                void stop(ctx, `Continuation delivery failed: ${String(error)}`);
              }
            });
          } catch (error) {
            connection.end(JSON.stringify({ ok: false, error: String(error) }) + "\n");
          }
        });
      });
      await new Promise<void>((resolve, reject) => {
        server!.once("error", reject);
        server!.listen(socketPath, resolve);
      });
      ownsSocket = true;
      server.on("error", (error) => { void stop(ctx, `Task control failed: ${String(error)}`); });
      await chmod(socketPath, 0o600);
    } catch (error) {
      halted = true;
      ctx.ui.notify(`Task integration stopped: ${String(error)}`, "error");
    }
  });

  pi.on("before_agent_start", async (_event, ctx) => {
    if (halted) {
      ctx.abort();
      return;
    }
    try {
      await refresh();
      if (turns >= record.turn_limit || (record.token_limit && (record.tokens ?? 0) >= record.token_limit)
          || (record.max_cost && (record.estimated_cost ?? 0) >= record.max_cost)) {
        await stop(ctx, "Task response/usage limit exhausted");
        return;
      }
      if (record.max_cost && !Object.values(ctx.model?.cost ?? {}).some((price) => typeof price === "number" && price > 0)) {
        await stop(ctx, "Cost cap cannot be enforced for an unpriced model");
        return;
      }
      await call(["lifecycle", "--phase", "active", "--activate"]);
    } catch (error) {
      await stop(ctx, String(error));
    }
  });

  pi.on("tool_call", () => {
    if (halted) return { block: true, terminate: true, reason: "Task attempt paused; resume explicitly" };
  });

  pi.on("turn_end", async (event, ctx) => {
    try {
      if (event.message.role !== "assistant") return;
      if (event.message.stopReason === "error" || event.message.stopReason === "aborted") {
        await stop(ctx, "Provider error or interruption");
        return;
      }
      turns += 1;
      const current = usage(ctx);
      const tokens = savedUsage.tokens + Math.max(0, current.tokens - usageBaseline.tokens);
      const cost = savedUsage.cost + Math.max(0, current.cost - usageBaseline.cost);
      await call(["lifecycle", "--phase", "active", "--tokens", String(tokens), "--cost", String(cost), "--responses", String(turns)]);
      await refresh();
      if (record.phase === "review" || record.phase === "wait") return;
      if (turns >= record.turn_limit || (record.token_limit && tokens >= record.token_limit)
          || (record.max_cost && cost >= record.max_cost)) {
        await stop(ctx, "Task response/usage limit reached; native session history is preserved");
      } else if (!warned && (turns >= Math.max(1, record.turn_limit - 3)
          || (record.token_limit && tokens >= record.token_limit * 0.9)
          || (record.max_cost && cost >= record.max_cost * 0.9))) {
        warned = true;
        return { entries: [...event.entries, {
          type: "custom_message" as const,
          customType: "org-task-limit-warning",
          display: false,
          content: "Task limit is approaching. Checkpoint findings, current verification and the next action now. "
            + "Avoid starting another substantial change; leave a resumable state before the hard stop.",
        }] };
      }
    } catch (error) {
      await stop(ctx, String(error));
    }
  });

  pi.on("tool_result", async (event, ctx) => {
    const key = event.toolName + JSON.stringify(event.input);
    if (!event.isError) {
      failures.delete(key);
      return;
    }
    const count = (failures.get(key) ?? 0) + 1;
    failures.set(key, count);
    if (count >= 3) await stop(ctx, "The same tool request failed three times");
  });

  pi.on("agent_before_settle", async (event, ctx) => {
    if (halted) return;
    try {
      await call(["verify-ready"]);
      await refresh();
      if (["review", "wait", "stopped", "error"].includes(record.phase)) return;
      if (turns >= record.turn_limit) {
        await stop(ctx, "Task response limit reached");
        return;
      }
      return {
        entries: [...event.entries, {
          type: "custom_message" as const,
          customType: "org-task-continue",
          display: false,
          content: "Continue the delegated outcome through known safe steps and appropriate verification. "
            + "Before stopping, use task_checkpoint for REVIEW with evidence, or WAIT with the genuine blocker. "
            + "Consult the task and linked context before asking. Do not start Goal mode. "
            + `Responses used this activation: ${turns}/${record.turn_limit}. Checkpoint before limits.`,
        }],
        continue: true,
      };
    } catch (error) {
      await stop(ctx, String(error));
    }
  });

  pi.on("agent_settled", async (event, ctx) => {
    try {
      if (event.aborted) halted = true;
      await call(["lifecycle", "--phase", halted ? "stopped" : "idle"]);
    } catch (error) {
      halted = true;
      ctx.ui.notify(`Task bookkeeping failed: ${String(error)}`, "error");
    }
  });

  pi.on("session_shutdown", async () => {
    try {
      await close();
    } catch (error) {
      console.error(`org-task shutdown: ${String(error)}`);
    }
  });

  pi.registerTool({
    name: "task_checkpoint",
    label: "Task checkpoint",
    description: "Checkpoint the delegated Org task. REVIEW needs current validation/evidence; WAIT needs a real blocker. Never accepts DONE.",
    parameters: Type.Object({
      status: Type.Union([Type.Literal("PROGRESS"), Type.Literal("WAIT"), Type.Literal("REVIEW")]),
      summary: Type.String(),
      evidence: Type.Optional(Type.String()),
      next: Type.String(),
      exception: Type.Optional(Type.String()),
      review: Type.Optional(Type.String()),
    }),
    async execute(_toolCallId, params) {
      try {
        const args = ["checkpoint"];
        for (const [key, value] of Object.entries(params)) args.push(`--${key}`, value);
        return { content: [{ type: "text", text: await call(args) }], details: {} };
      } catch (error) {
        return { content: [{ type: "text", text: String(error) }], details: {}, isError: true };
      }
    },
  });

  pi.registerCommand("task-resume", {
    description: "Continue this delegated task using its current notes and native conversation",
    handler: async (_args, ctx) => {
      if (!ctx.isIdle()) {
        ctx.ui.notify("Pause or wait for the active response before resuming", "warning");
        return;
      }
      halted = false;
      turns = 0;
      warned = false;
      failures.clear();
      pi.sendUserMessage("Resume the delegated task. Read current task notes, verify the workspace, and continue to REVIEW or WAIT.");
    },
  });

  pi.registerCommand("task-pause", {
    description: "Pause delegated work without accepting or losing the native session",
    handler: async (_args, ctx) => stop(ctx, "Paused by operator"),
  });
}
