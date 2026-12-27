---
name: readable-output
description: Present a complex explanation as a concise thought map or a readable HTML document instead of a long chat response. Use for visual explanations, branching ideas, comparisons, or review briefs.
---

# Readable output

Keep ordinary chat short. Choose the smallest useful shape, not a universal template.

- Direct question: answer first; no recap, routine narration, or tutorial unless needed.
- Branching prompt: a small nested outline; keep main ideas, conditions, and considerations related. Prefer three levels or fewer.
- Substantial explanation/comparison: one readable artifact plus a short takeaway/link in chat. Do not generate two full versions.
- Review: decision, findings, evidence, material risks, and unresolved questions. Static review output does not constitute approval or task completion.

The local `/present` extension supports `auto`, `brief`, `map`, `visual`, and `review`. The user can select a mode with an optional prompt, for example `/present visual explain the architecture`. `auto` restores native response behavior. Changing modes is refused while the agent is busy. Do not simulate typing commands into a live agent.

When `present_document` is active, supply content, not layout code:

- `title`, `summary`, and only useful `sections`.
- Section kinds: `notes`, `conditions`, `tree`, `steps`, `choices`, `evidence`, `risks`, `questions`.
- Each section has a title and items with `text`; optional `detail`, `children` (plain child points), and an HTTPS source `url`.
- These are plain-text fields, not Markdown/HTML. The renderer escapes them. No arbitrary scripts, external fonts, chart libraries, or generated app scaffold.
- Use semantic sections because they clarify relationships, not to fill every slot. Keep material caveats in the summary when they change the recommendation.
- Set `open: true` only when explicitly asked to show/open a visual, including `/present visual`. Otherwise save only. A successful launch request is not proof the page rendered.
- The tool is disabled outside visual/review modes to avoid adding its schema to ordinary conversations. If unavailable, use a concise outline and explain that `/present visual` enables the reader; don't install another package automatically.

Artifacts are private derived HTML under `~/.local/state/pi-present/`. Session metadata stores a path, not a second transcript. `/present open` requests a new Rex split while retaining focus; `/present open browser` uses the default macOS browser. Do not retry viewer failures automatically or claim success from process launch alone. There is no live file watcher, annotation channel, Mermaid engine, or automatic decision model in this first slice.

Status already belongs to native Pi/Rex lifecycle events. Do not call another model to rewrite answers or summarize every tool event. Presentation never grants permissions, selects a workspace, starts work, schedules Org tasks, or accepts DONE.
