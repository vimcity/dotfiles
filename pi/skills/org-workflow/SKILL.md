---
name: org-workflow
description: Organize a brain dump into existing Org tasks, explicitly delegate bounded outcomes through Rex, inspect or resume native Pi/Codex/Claude sessions, and preserve a compact handoff.
disable-model-invocation: true
---

# Org workflow

Use `org-task` from PATH. Read `org-task --help` and the source repository's `workflow/README.md` for syntax and supported limits. If locating the CLI/docs through this skill, resolve the skill directory's symlink first; the repository root is three parents above that real directory. No model router, credential setup, installation or remote access is required.

## Organize before execution only when needed

- Capture is not delegation. Organize-only requests authorize document edits, not workers or code edits.
- Read the supplied task/dump, then its specific linked plans and relevant repository instructions. Do not scan the whole vault.
- Reuse related existing tasks. A task can span repositories. Split only independently tracked/resumable outcomes; use checkboxes for internal steps.
- Preserve human notes. Read immediately before a scoped update; do not replace a whole plan or duplicate active task status.
- Prefer one Org heading/document as both task and handoff. Existing Markdown remains valid linked context; no wholesale migration.
- Use TODO, PROGRESS, WAIT, REVIEW and DONE. Scheduling is separate. WAIT means an actual dependency or decision, not merely "not doing this today". Deprioritized work returns to TODO. The user deletes or archives cancelled work.

## Decision support without automatic authority

Use the current conversation model for occasional interpretation first; do not add a decision-model call to every action. Read only the supplied task/dump and specifically related candidates. Rules and exact IDs/paths take precedence over model ranking.

Useful bounded decisions:
- Capture routing: suggest an existing outcome or a new independent parent; give the exact Org heading/file and the reason. Distinguish a project from a reference note.
- Duplicate detection: propose related headings and what differs; do not merge or delete from similarity alone.
- Next-action grooming: suggest one concrete next action and any actual prerequisite. Do not invent deadlines or treat deprioritization as WAIT.
- Review triage: surface unanswered questions, stale evidence, or a missing acceptance check. Process exit and agent confidence do not establish readiness.
- Session resolution: rank a small set of known native references when exact matching is inconclusive. Ask before changing workspace or resuming a different conversation.
- Presentation routing: choose brief, thought map, or readable document in the same response; this does not require another model endpoint.

For each proposal provide the candidate reference, recommendation, supporting evidence, and consequential uncertainty. Say “no suitable candidate” instead of fabricating a match. Show a small preview, not a vault-wide rewrite. Scheduling, merging, dispatch, archive/delete, and permission changes require authorization for that action; only the human accepts DONE.

A dedicated classifier can be evaluated later against a labeled set of these decisions, with abstention and disagreement checks. Its output remains a proposal passed through deterministic validation and explicit authority—not an automatically executable command. Do not provision credentials or start a service merely to make this skill work.

## Delegate explicitly

- Resolve repository/workspace from links and current state; ask only for consequential ambiguity. Never guess the working directory from an unrelated shell cwd.
- `delegate FILE --line N --workspace DIR` authorizes one task; `--harness pi|codex|claude` selects its native agent.
- Use `--worktree PATH --base REF` for an explicitly chosen isolated branch, or an existing suitable workspace. It uses Worktrunk and copies only ignored files allowed by `.worktreeinclude` before launching the agent. Dirty changes are not copied into new worktrees.
- Multiple outcomes may be delegated together only when the operator authorizes that scope. Express dependencies with `--after ID` and shared contention with `--resource NAME`.
- One writer per workspace. Respect running work, review backlog, app ports, and repository-specific test constraints.
- The current workflow supports at most one response-continuation owner: task-mode Pi uses its task extension, not `/goal` simultaneously.

## Execute and return evidence

- Native/local execution first. Read actual launchers and VS Code launch/tasks settings; verify main class, modules, profiles and port ownership rather than trusting a stale launch label.
- CMT has `bin/dev-tomcat.sh`; inspect the selected checkout's version. Microservices often have `.vscode/launch.json`. Do not read secret env files or print credentials.
- Docker, installs, Jenkins builds/deployments, commits, publication, messages and destructive cleanup need explicit authorization. `jk`/`cst` are optional context tools, not default execution stages. AWS reads only.
- Continue through known safe next steps, meaningful validation and fixing relevant failures. Native subagents fit bounded results returned to a parent; independently steerable outcomes fit separate Rex sessions/tabs.
- Independent review is risk-based, or required when the task says so. Record findings/disposition; do not call self-review independent.
- Stop on missing access, external tool/service failure, interruption, repeated ineffective work, or configured limits. No rerouting or credential repair.
- `check -- COMMAND` records actual exit status and Git contents. It does not prove the test is meaningful. Explicit verification exceptions support research/manual checks.
- `checkpoint` writes only the current heading's state and managed checkpoint. Keep decisions/findings in human-readable sections, not a transcript copy. Milestones, planned stops, blocking questions and final review are checkpoint boundaries.
- REVIEW is ready for human review, not accepted. Only the human marks DONE. No automatic archival or resource deletion.

## Feedback and recovery

- Live chat is immediate feedback. Reflect material decisions at a meaningful checkpoint.
- Org prose is not an automatically dispatched command. `resume ID` explicitly applies current saved notes; mark addressed/deferred feedback in place without a feedback-ID system.
- Prefer the recorded native session; verify the task against live files before continuing. Use `resume --fresh` only after the original process has exited.
- `status`/`locate` show native session/workspace and Rex references. Use Rex's own switcher for takeover.
- If a task is refiled, use `relink ID FILE`. If Rex launch outcome is unknown, inspect it before `release --confirmed-stopped`; never blindly retry.
- Improvements to this workflow are ordinary reviewable tasks, not permission for self-modification during unrelated work.
