import { execFile } from "node:child_process";
import { copyFile, mkdir, mkdtemp, rm, stat, symlink, writeFile } from "node:fs/promises";
import { homedir, tmpdir } from "node:os";
import { join } from "node:path";
import { promisify } from "node:util";
import type { ExtensionAPI } from "@mariozechner/pi-coding-agent";

const exec = promisify(execFile);
const gitOptions = ["-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false", "-c", "core.splitIndex=false"];

// Built-in tools that cannot modify the worktree. Any other tool (including
// unknown extension tools) may write, so the first one arms the checkpoint.
const READ_ONLY_TOOLS = new Set(["read", "find", "grep", "ls"]);

type Workspace = { root: string; index: string; objects: string };

export async function findWorkspace(cwd: string): Promise<Workspace | undefined> {
	try {
		const path = async (...args: string[]) => {
			const { stdout } = await exec("git", ["rev-parse", "--path-format=absolute", ...args], { cwd, timeout: 5_000 });
			return stdout.replace(/\r?\n$/, "");
		};
		const root = await path("--show-toplevel");
		const [index, objects] = await Promise.all([path("--git-path", "index"), path("--git-path", "objects")]);
		return { root, index, objects };
	} catch {
		return undefined;
	}
}

export async function createCheckpoint(workspace: Workspace) {
	const dir = await mkdtemp(join(tmpdir(), "pi-review-last-"));
	const objects = join(dir, "objects");
	const index = join(dir, "index");
	const patch = join(dir, "review.patch");
	const dispose = () => rm(dir, { recursive: true, force: true });
	const git = async (...args: string[]) => {
		const { stdout } = await exec("git", [...gitOptions, ...args], {
			cwd: workspace.root,
			env: { ...process.env, GIT_INDEX_FILE: index, GIT_OBJECT_DIRECTORY: objects },
			timeout: 15_000,
		});
		return stdout.trim();
	};
	const snapshot = async () => {
		await rm(index, { force: true });
		try {
			await copyFile(workspace.index, index);
		} catch (error) {
			if ((error as NodeJS.ErrnoException).code !== "ENOENT") throw error;
		}
		// Stage the worktree in a disposable index; the real index is only a seed for tracked paths.
		await git("add", "--all", "--", ".");
		return git("write-tree");
	};

	try {
		await mkdir(join(objects, "info"), { recursive: true });
		if (workspace.objects.includes("\n")) throw new Error("Unsupported Git object path");
		await writeFile(join(objects, "info", "alternates"), `${workspace.objects}\n`);
		const before = await snapshot();
		return {
			patch,
			dispose,
			async finish() {
				const after = await snapshot();
				if (before === after) return false;
				await git("diff", "--no-ext-diff", "--no-textconv", "--no-color", "--src-prefix=a/", "--dst-prefix=b/",
					"--patch", `--output=${patch}`, before, after, "--");
				return (await stat(patch)).size > 0;
			},
		};
	} catch (error) {
		await dispose();
		throw error;
	}
}

type Checkpoint = Awaited<ReturnType<typeof createCheckpoint>>;

export default function reviewLast(pi: ExtensionAPI) {
	const block = process.env.REX_BLOCK?.replace(/^block:/, "");
	if (!block || !/^[a-zA-Z0-9-]+$/.test(block)) return;

	const directory = join(homedir(), ".cache", "pi", "review-last");
	const latest = join(directory, `${block}.patch`);
	let pending: Checkpoint | undefined;
	let ready: Checkpoint | undefined;
	let captureArmed = false;
	const clear = async () => {
		await rm(latest, { force: true });
		await pending?.dispose();
		await ready?.dispose();
		pending = ready = undefined;
		captureArmed = false;
	};

	pi.on("session_start", clear);
	pi.on("session_shutdown", clear);

	// Keep prompt submission instant: only arm the checkpoint here. The actual
	// worktree snapshot happens on the first tool call that may write files, so
	// read-only turns never pay for it.
	pi.on("before_agent_start", async (event, ctx) => {
		if (event.messageType !== "user" || !ctx.hasUI) return;
		await clear();
		captureArmed = ctx.isProjectTrusted();
	});

	pi.on("tool_call", async (event, ctx) => {
		if (!captureArmed || READ_ONLY_TOOLS.has(event.toolName)) return;
		captureArmed = false;
		if (pending) return;
		const workspace = await findWorkspace(ctx.cwd);
		if (!workspace) return;
		try {
			pending = await createCheckpoint(workspace);
		} catch {
			ctx.ui.notify("Could not capture the pre-prompt Git workspace for Rex review.", "warning");
		}
	});

	pi.on("agent_settled", async (_event, ctx) => {
		const checkpoint = pending;
		pending = undefined;
		if (!checkpoint) return;
		try {
			if (await checkpoint.finish()) {
				await mkdir(directory, { recursive: true, mode: 0o700 });
				await symlink(checkpoint.patch, latest);
				ready = checkpoint;
				return;
			}
		} catch {
			ctx.ui.notify("Could not prepare the last-prompt patch for Rex review.", "warning");
		}
		await checkpoint.dispose();
	});
}
