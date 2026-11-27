---
name: handoff
description: Create or update a concise plan so another session can continue the current work.
argument-hint: "<plan path> [topic or scope]"
disable-model-invocation: true
---

# Handoff

Use this when the user wants to continue work in a fresh session or preserve the current session as a concise plan.

## Workflow

1. Reuse the current task document or an existing linked/related plan for the same outcome. A task and handoff can be one Org heading; a small task needs no separate plan. Use `~/Documents/org/plans` only when a substantive new document is useful. Prefer Org for new agenda-visible work; preserve existing Markdown.
2. Read immediately before editing. Preserve human annotations, historical findings and unrelated sections. Refresh one current checkpoint instead of appending competing "latest" summaries. If the document changed while preparing an update, reread and apply a scoped change; never overwrite a whole file from an old copy.
3. Reuse context already in the session and specific links before doing more research. Verify the handoff against current files, workspace/ref and native session. Do not copy full transcripts or claim stale test results are current.
4. Keep only useful sections:
   - Outcome and acceptance
   - Decisions and boundaries
   - Findings/evidence and reference links
   - Feedback/questions
   - Current checkpoint: session/workspace, verification limitations and next action
5. Keep task status in its authoritative Org heading, not a second Todo State copy. Use TODO headings for independently tracked outcomes and checkboxes for internal steps. Agent-ready means REVIEW; only human acceptance means DONE. Do not archive or delete resources automatically.
6. In delegated `org-task` sessions, use `task_checkpoint` or `org-task checkpoint` for the managed checkpoint and readiness checks. Update human-readable findings/decisions separately with scoped edits. Checkpoint at milestones, planned stops, review/blocker handoff or explicit request, not after every tool call.

