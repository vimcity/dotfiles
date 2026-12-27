import { createHash, randomUUID } from "node:crypto";
import { execFile } from "node:child_process";
import { lstat, mkdir, realpath, writeFile } from "node:fs/promises";
import { homedir } from "node:os";
import { join, relative, isAbsolute } from "node:path";
import { promisify } from "node:util";
import { pathToFileURL } from "node:url";

export const presentationModes = ["auto", "brief", "map", "visual", "review"] as const;
export type PresentationMode = typeof presentationModes[number];
export const sectionKinds = ["notes", "conditions", "tree", "steps", "choices", "evidence", "risks", "questions"] as const;
export type PresentationItem = { text: string; detail?: string; children?: string[]; url?: string };
export type PresentationDocument = {
  title: string;
  summary: string;
  sections: { title: string; kind: typeof sectionKinds[number]; items: PresentationItem[] }[];
};
export const artifactRoot = join(homedir(), ".local", "state", "pi-present");

export function isPresentationMode(value: unknown): value is PresentationMode {
  return typeof value === "string" && presentationModes.includes(value as PresentationMode);
}

export function presentationInstruction(mode: PresentationMode): string | undefined {
  const shared = "Presentation changes format, not task scope or permissions. Preserve material risks and uncertainty. Do not repeat the request or duplicate a full artifact in chat.";
  switch (mode) {
    case "auto": return undefined;
    case "brief": return `${shared} Answer directly in a short paragraph or a few useful bullets. Expand only when correctness requires it. Skip routine progress narration.`;
    case "map": return `${shared} Organize the answer as a small nested thought outline: main points, then their conditions or considerations. Prefer at most three levels; no large box-drawing diagrams. Keep unrelated branches separate.`;
    case "visual": return `${shared} Use present_document for a readable document with a concise summary and only useful semantic sections. Prefer a tree for relationships, choices for alternatives, evidence for sources. Set open only when the user asks to show it or invokes /present visual. End chat with the takeaway and artifact link. Do not generate an elaborate app.`;
    case "review": return `${shared} Use present_document for a review brief: decision, findings, evidence, material risks, and unresolved questions. Save without opening unless asked. This is a static reading surface, not an annotation or approval system. End chat with the decision and artifact link.`;
  }
}

function escapeHtml(value: string): string {
  return value.replace(/[&<>"']/g, (character) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[character]!);
}

function boundedText(value: unknown, label: string, max: number): asserts value is string {
  if (typeof value !== "string" || !value.trim() || value.length > max) {
    throw new Error(`${label} must be nonblank text of at most ${max} characters`);
  }
}

export function validateDocument(document: PresentationDocument): void {
  if (!document || typeof document !== "object") throw new Error("A presentation document is required");
  boundedText(document.title, "Title", 160);
  boundedText(document.summary, "Summary", 1200);
  if (!Array.isArray(document.sections) || document.sections.length > 12) throw new Error("Use at most 12 sections");
  for (const section of document.sections) {
    if (!section || !sectionKinds.includes(section.kind)) throw new Error("Unknown section kind");
    boundedText(section.title, "Section title", 160);
    if (!Array.isArray(section.items) || !section.items.length || section.items.length > 16) throw new Error("Use 1–16 items per section");
    for (const item of section.items) {
      if (!item || typeof item !== "object") throw new Error("An item is required");
      boundedText(item.text, "Item", 1000);
      if (item.detail !== undefined) boundedText(item.detail, "Detail", 2400);
      if (item.children !== undefined) {
        if (!Array.isArray(item.children) || item.children.length > 12) throw new Error("Use at most 12 child points");
        for (const child of item.children) boundedText(child, "Child point", 1000);
      }
      if (item.url !== undefined) {
        boundedText(item.url, "Source URL", 2048);
        let url: URL;
        try { url = new URL(item.url); } catch { throw new Error("Source links must be HTTPS URLs without credentials"); }
        if (url.protocol !== "https:" || url.username || url.password) throw new Error("Source links must be HTTPS URLs without credentials");
      }
    }
  }
}

export function renderDocument(document: PresentationDocument): string {
  validateDocument(document);
  const sections = document.sections.map((section) => {
    const list = section.kind === "steps" ? "ol" : "ul";
    const items = section.items.map((item) => {
      const text = escapeHtml(item.text);
      const label = item.url ? `<a href="${escapeHtml(item.url)}" rel="noreferrer noopener">${text}</a>` : text;
      const children = item.children?.length ? `<ul class="branches">${item.children.map((child) => `<li>${escapeHtml(child)}</li>`).join("")}</ul>` : "";
      const detail = item.detail ? `<p class="detail">${escapeHtml(item.detail)}</p>` : "";
      return `<li><span>${label}</span>${detail}${children}</li>`;
    }).join("");
    return `<section class="${section.kind}"><p class="kind">${section.kind}</p><h2>${escapeHtml(section.title)}</h2><${list}${section.kind === "tree" ? ' class="branches"' : ""}>${items}</${list}></section>`;
  }).join("\n");
  return `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<title>${escapeHtml(document.title)}</title>
<style>
:root{color-scheme:light dark;--bg:#f5f3ed;--paper:#fffef9;--fg:#202c2a;--muted:#53625d;--line:#d7ddd3;--accent:#166b58;--tint:#e6f0e9;--risk:#965124}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:18px/1.6 -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif}main{max-width:1040px;margin:auto;padding:44px 28px 80px}header{max-width:760px;margin-bottom:30px}h1{font-size:clamp(32px,5vw,52px);letter-spacing:-.035em;line-height:1.15;margin:8px 0 22px}h2{font-size:23px;line-height:1.3;margin:4px 0 18px}.summary{font-size:22px}.grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:20px;align-items:start}section{border:1px solid var(--line);border-radius:14px;background:var(--paper);padding:24px;overflow-wrap:anywhere}section.tree,section.steps{grid-column:1/-1}.kind{font-size:12px;text-transform:uppercase;letter-spacing:.1em;color:var(--accent);font-weight:700;margin:0}.risks{border-top:4px solid var(--risk)}.risks .kind{color:var(--risk)}p,li{white-space:pre-wrap}ul,ol{padding-left:23px;margin-bottom:0}li{margin:0 0 13px}li:last-child{margin-bottom:0}.detail{font-size:16px;color:var(--muted);margin:6px 0 0}a{color:var(--accent);text-underline-offset:3px}.branches{list-style:none;border-left:2px solid var(--line);padding-left:20px}.branches>li{position:relative;padding-left:8px}.branches>li:before{content:"";position:absolute;left:-21px;top:14px;width:19px;border-top:2px solid var(--line)}li>.branches{margin-top:12px}.label,footer{font-size:13px;color:var(--muted)}footer{margin-top:30px}@media(max-width:700px){main{padding:24px 18px}.grid{grid-template-columns:1fr}section{padding:20px}.summary{font-size:20px}}@media(prefers-color-scheme:dark){:root{--bg:#16201e;--paper:#202c28;--fg:#e8eee6;--muted:#aabbb0;--line:#3a4b42;--accent:#91d8ba;--tint:#2a4136;--risk:#efba86}}@media print{body{font-size:12pt}.grid{display:block}section{break-inside:avoid;margin-bottom:16px}main{padding:0}}
</style></head><body><main><header><p class="label">Pi · reading surface</p><h1>${escapeHtml(document.title)}</h1><p class="summary">${escapeHtml(document.summary)}</p></header><div class="grid">${sections}</div><footer>Generated reading artifact · verify claims against their sources · not task acceptance</footer></main></body></html>\n`;
}

export async function writeDocument(document: PresentationDocument, sessionId: string, root = artifactRoot): Promise<string> {
  const html = renderDocument(document);
  if (Buffer.byteLength(html, "utf8") > 512 * 1024) throw new Error("Keep a reading document under 512 KiB; split the content instead of truncating facts");
  const session = createHash("sha256").update(sessionId).digest("hex").slice(0, 24);
  const directory = join(root, session);
  for (const path of [root, directory]) {
    await mkdir(path, { recursive: true, mode: 0o700 });
    const info = await lstat(path);
    if (!info.isDirectory() || info.isSymbolicLink()) throw new Error("Presentation directories must not be symlinks");
  }
  const path = join(directory, `${randomUUID()}.html`);
  await writeFile(path, html, { encoding: "utf8", flag: "wx", mode: 0o600 });
  return path;
}

export async function resolveArtifact(path: string, root = artifactRoot): Promise<string> {
  const base = await realpath(root);
  const actual = await realpath(path);
  const local = relative(base, actual);
  if (!local || local.startsWith("..") || isAbsolute(local) || !actual.endsWith(".html")) throw new Error("Open only generated HTML inside the Pi presentation directory");
  const info = await lstat(actual);
  if (!info.isFile() || info.size > 2 * 1024 * 1024) throw new Error("Not a bounded presentation artifact");
  return actual;
}

export type RunCommand = (command: string, args: string[]) => Promise<{ stdout: string }>;
const exec = promisify(execFile);
const runCommand: RunCommand = (command, args) => exec(command, args, { timeout: 15000, maxBuffer: 1024 * 1024 });

export async function openDocument(path: string, options: {
  browser?: boolean;
  root?: string;
  env?: NodeJS.ProcessEnv;
  platform?: string;
  run?: RunCommand;
} = {}): Promise<string> {
  const artifact = await resolveArtifact(path, options.root);
  const env = options.env ?? process.env;
  const run = options.run ?? runCommand;
  if (options.browser || !env.REX_BLOCK) {
    if ((options.platform ?? process.platform) !== "darwin") throw new Error(`Open this file in your browser: ${artifact}`);
    await run("/usr/bin/open", [artifact]);
    return "Requested opening in your default browser";
  }
  const { stdout } = await run("rex", ["whoami", "--json"]);
  const rex = JSON.parse(stdout) as { block_id?: string; endpoint?: string };
  if (rex.block_id !== env.REX_BLOCK || !rex.endpoint?.startsWith("unix:///")) throw new Error("Cannot identify the originating local Rex pane; use /present open browser");
  const result = await run("rex", ["split", "-b", rex.block_id, "--split=right", "--ratio", "45", "--focus=false", "--shell=none", "--label", "Reading", "--json", "--", "/usr/bin/env", "TERMINAL_BROWSER_NO_TELEMETRY=1", "terminal-browser", "open", pathToFileURL(artifact).href]);
  const pane = JSON.parse(result.stdout) as { block_ids?: string[] };
  return `Requested a Rex reading pane${pane.block_ids?.[0] ? ` (${pane.block_ids[0]})` : ""}; if the viewer fails, use /present open browser`;
}
