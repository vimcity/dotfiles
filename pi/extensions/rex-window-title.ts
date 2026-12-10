import { execFile } from "node:child_process";
import { promisify } from "node:util";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

const execFileAsync = promisify(execFile);
const rexBlock = process.env.REX_BLOCK;

async function setBlockAndWindowLabels(label: string): Promise<void> {
  if (!rexBlock) return;

  try {
    const { stdout } = await execFileAsync("rex", ["block", "inspect", rexBlock, "--json"], { timeout: 5000 });
    const { block, session_id } = JSON.parse(stdout);
    const blockId = block?.block_id;
    const windowId = block?.window_id;
    if (!blockId || !session_id) return;

    const safeLabel = label.replace(/[\u0000-\u001f\u007f]/g, "").slice(0, 128);
    
    // Set block label
    const blockArgs = JSON.stringify({ session_id, block_id: blockId, label: safeLabel });
    await execFileAsync("rex", ["api", "call", "session.set_block_label", blockArgs], { timeout: 5000 });

    // Also set window/tab label to match
    if (windowId) {
      const windowArgs = JSON.stringify({ session_id, window_id: windowId, label: safeLabel });
      await execFileAsync("rex", ["api", "call", "session.set_window_label", windowArgs], { timeout: 5000 });
    }
  } catch (error) {
    console.error("Rex block/window rename failed:", error instanceof Error ? error.message : error);
  }
}

async function resetLabels(): Promise<void> {
  if (!rexBlock) return;

  try {
    const { stdout } = await execFileAsync("rex", ["block", "inspect", rexBlock, "--json"], { timeout: 5000 });
    const { block, session_id } = JSON.parse(stdout);
    const blockId = block?.block_id;
    const windowId = block?.window_id;
    if (!blockId || !session_id) return;

    // Reset block label to default (empty string restores default)
    const blockArgs = JSON.stringify({ session_id, block_id: blockId, label: "" });
    await execFileAsync("rex", ["api", "call", "session.set_block_label", blockArgs], { timeout: 5000 });

    // Reset window label to default
    if (windowId) {
      const windowArgs = JSON.stringify({ session_id, window_id: windowId, label: "" });
      await execFileAsync("rex", ["api", "call", "session.set_window_label", windowArgs], { timeout: 5000 });
    }
  } catch (error) {
    // Silently fail - this is cleanup, not critical
  }
}

export default function (pi: ExtensionAPI): void {
  pi.on("session_start", async () => {
    const name = pi.getSessionName();
    if (name) await setBlockAndWindowLabels(name);
  });

  pi.on("session_info_changed", async (event) => {
    await setBlockAndWindowLabels(event.name ?? "");
  });

  pi.on("session_shutdown", async () => {
    await resetLabels();
  });
}
