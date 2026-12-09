import { execFile } from "node:child_process";
import { promisify } from "node:util";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

const execFileAsync = promisify(execFile);
const rexSession = process.env.REX_SESSION;
const rexBlock = process.env.REX_BLOCK;

async function setWindowLabel(label: string): Promise<void> {
  if (!rexSession || !rexBlock) return;

  try {
    const { stdout } = await execFileAsync("rex", ["block", "inspect", rexBlock, "--json"], { timeout: 5000 });
    const { block } = JSON.parse(stdout);
    const windowId = block?.window_id;
    if (!windowId) return;

    const safeLabel = label.replace(/[\u0000-\u001f\u007f]/g, "").slice(0, 128);
    const args = JSON.stringify({ session_id: rexSession, window_id: windowId, label: safeLabel });
    await execFileAsync("rex", ["api", "call", "session.set_window_label", args], { timeout: 5000 });
  } catch (error) {
    console.error("Rex window rename failed:", error instanceof Error ? error.message : error);
  }
}

export default function (pi: ExtensionAPI): void {
  pi.on("session_start", async () => {
    const name = pi.getSessionName();
    if (name) await setWindowLabel(name);
  });

  pi.on("session_info_changed", async (event) => {
    await setWindowLabel(event.name ?? "");
  });
}
