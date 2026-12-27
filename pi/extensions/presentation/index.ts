import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";
import {
  isPresentationMode, openDocument, presentationInstruction, sectionKinds, writeDocument,
  type PresentationMode,
} from "./document.ts";

const entryType = "readable-output";
const toolName = "present_document";
const usage = "/present auto|brief|map|visual|review [prompt] · /present open [browser]";

type PresentationState = { mode: PresentationMode; artifact?: string };

export default function presentation(pi: ExtensionAPI): void {
  let state: PresentationState = { mode: "auto" };

  function apply(ctx: ExtensionContext): void {
    const active = pi.getActiveTools().filter((name) => name !== toolName);
    if (state.mode === "visual" || state.mode === "review") active.push(toolName);
    pi.setActiveTools(active);
    if (ctx.hasUI) ctx.ui.setStatus(entryType, state.mode === "auto" ? undefined : `view: ${state.mode}`);
  }

  function restore(ctx: ExtensionContext): void {
    state = { mode: "auto" };
    for (const entry of ctx.sessionManager.getBranch()) {
      if (entry.type !== "custom" || entry.customType !== entryType) continue;
      const saved = entry.data as Partial<PresentationState> | undefined;
      if (isPresentationMode(saved?.mode)) state = { mode: saved.mode, artifact: typeof saved.artifact === "string" ? saved.artifact : undefined };
    }
    apply(ctx);
  }

  pi.on("session_start", (_event, ctx) => restore(ctx));
  pi.on("session_tree", (_event, ctx) => restore(ctx));
  pi.on("before_agent_start", (event) => {
    const instruction = presentationInstruction(state.mode);
    if (instruction) event.systemPromptOptions.sections.readable_output = instruction;
    else delete event.systemPromptOptions.sections.readable_output;
  });

  pi.registerCommand("present", {
    description: "Choose a response shape or open the latest reading artifact",
    handler: async (args, ctx) => {
      const input = args.trim();
      if (!input) return ctx.ui.notify(`Current view: ${state.mode}. ${usage}`, "info");
      const [action, ...rest] = input.split(/\s+/);
      if (action === "open") {
        if (rest.length > 1 || (rest.length === 1 && rest[0] !== "browser")) return ctx.ui.notify(usage, "warning");
        if (!state.artifact) return ctx.ui.notify("No reading artifact on this session branch yet. Use /present visual <request>.", "warning");
        try { ctx.ui.notify(await openDocument(state.artifact, { browser: rest[0] === "browser" }), "info"); }
        catch (error) { ctx.ui.notify(`Viewer unavailable: ${String(error)}. Artifact: ${state.artifact}`, "warning"); }
        return;
      }
      if (!isPresentationMode(action)) return ctx.ui.notify(usage, "warning");
      if (!ctx.isIdle()) return ctx.ui.notify("Change presentation after the current run settles; the running task was left unchanged.", "warning");
      state = { ...state, mode: action };
      pi.appendEntry(entryType, state);
      apply(ctx);
      const prompt = input.slice(action.length).trim();
      if (prompt) pi.sendUserMessage(prompt);
      else ctx.ui.notify(`View: ${action}. ${action === "auto" ? "Native response style restored." : "Applies to this session branch until changed."}`, "info");
    },
  });

  pi.registerTool({
    name: toolName,
    label: "Reading document",
    defaultActive: false,
    description: "Render concise content as a private, offline HTML reading document. Plain text only; no scripts or arbitrary HTML. Available in /present visual or review. Use semantic sections instead of generating layout code. Opening is optional and does not prove rendering succeeded.",
    parameters: Type.Object({
      title: Type.String({ minLength: 1, maxLength: 160 }),
      summary: Type.String({ minLength: 1, maxLength: 1200 }),
      sections: Type.Array(Type.Object({
        title: Type.String({ minLength: 1, maxLength: 160 }),
        kind: Type.Union(sectionKinds.map((kind) => Type.Literal(kind))),
        items: Type.Array(Type.Object({
          text: Type.String({ minLength: 1, maxLength: 1000 }),
          detail: Type.Optional(Type.String({ minLength: 1, maxLength: 2400 })),
          children: Type.Optional(Type.Array(Type.String({ minLength: 1, maxLength: 1000 }), { maxItems: 12 })),
          url: Type.Optional(Type.String({ maxLength: 2048, description: "Optional HTTPS source link, without credentials" })),
        }), { minItems: 1, maxItems: 16 }),
      }), { maxItems: 12 }),
      open: Type.Optional(Type.Boolean({ description: "Request a reading pane only when the user asks to see the document; false by default" })),
    }),
    async execute(_id, params, signal, _onUpdate, ctx) {
      signal?.throwIfAborted();
      const path = await writeDocument(params, ctx.sessionManager.getSessionId());
      state = { ...state, artifact: path };
      pi.appendEntry(entryType, state);
      let viewer = "Saved; /present open opens it in Rex, /present open browser uses your browser.";
      if (params.open && ctx.hasUI && !signal?.aborted) {
        try { viewer = await openDocument(path); }
        catch (error) { viewer = `Saved, but viewer unavailable: ${String(error)}. Try /present open browser; do not retry automatically.`; }
      }
      return { content: [{ type: "text", text: `Reading artifact: ${path}\n${viewer}\nReturn a short takeaway and this link; do not repeat the document.` }], details: { path, viewer } };
    },
  });
}
