import { execFile } from "node:child_process";
import { promisify } from "node:util";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

const execFileAsync = promisify(execFile);

/**
 * Name the Rex pane (block) hosting Pi after the Pi session name.
 *
 * Tab (window) titles are deliberately left alone. Rex derives them natively
 * from the focused pane's terminal title, which Pi already updates whenever
 * the session name changes (setTitle "π - <name> - <cwd>"). Setting an
 * explicit window label would pin the tab and stop it following pane
 * switches, so we never touch window labels here.
 *
 * Block labels are only ever reset when they still match what we set, so a
 * pane reused by another session (or renamed by hand) is never clobbered.
 */

const rexBlock = process.env.REX_BLOCK;

function sanitizeLabel(label: string): string {
    return label.replace(/[\u0000-\u001f\u007f]/g, "").trim().slice(0, 128);
}

async function runRex(args: string[]): Promise<string> {
    const { stdout } = await execFileAsync("rex", args, { timeout: 5000 });
    return stdout;
}

async function currentBlockLabel(): Promise<string | undefined> {
    const out = await runRex(["block", "inspect", rexBlock as string, "--json"]);
    const parsed = JSON.parse(out) as { block?: { label?: string } };
    return parsed.block?.label;
}

export default function rexPaneTitle(pi: ExtensionAPI): void {
    let appliedLabel: string | undefined;

    const applyLabel = async (name: string | undefined): Promise<void> => {
        if (!rexBlock) return;
        const label = sanitizeLabel(name ?? "");
        if (!label) return;
        try {
            await runRex(["block", "rename", rexBlock, label]);
            appliedLabel = label;
        } catch (error) {
            console.error("Rex pane rename failed:", error instanceof Error ? error.message : error);
        }
    };

    // Covers startup, resume, and fork: a session that already has a name
    // re-labels its pane.
    pi.on("session_start", async () => {
        await applyLabel(pi.getSessionName());
    });

    pi.on("session_info_changed", async (event) => {
        await applyLabel(event.name);
    });

    // Clear the pane label on exit only if it is still the one we set. An
    // earlier version cleared window labels through the shared REX_BLOCK on
    // shutdown and could wipe another session's tab name; comparing first
    // keeps cleanup from touching anything else.
    pi.on("session_shutdown", async () => {
        if (!rexBlock || !appliedLabel) return;
        try {
            if ((await currentBlockLabel()) === appliedLabel) {
                await runRex(["block", "rename", rexBlock, " "]);
            }
        } catch {
            // Cleanup is best-effort.
        }
    });
}