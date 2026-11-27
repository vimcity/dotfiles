---
name: worktree
description: Create, use, and clean up Git worktrees with Worktrunk for explicitly requested isolated agent or terminal work.
disable-model-invocation: false
---

# Git worktrees

Use Worktrunk (`wt`) as the worktree lifecycle interface. The configured location is `<repo>/.worktrees/<sanitized-branch>`; do not invent sibling paths or use raw `git worktree add` when Worktrunk is available.

- Create an isolated checkout only when the user or task explicitly requests one. Pick a meaningful branch and base; do not assume dirty changes from another checkout should be copied.
- Worktrunk's post-start hook copies ignored files only when the source worktree has a `.worktreeinclude` allowlist. Keep that allowlist current in your local source checkout and commit it when other clones should share it; without it the hook safely copies nothing. Never broaden it to every ignored file; avoid copying credentials or local caches unless explicitly required.
- Keep agent transcripts/sessions in the harness's normal storage, outside the checkout. A session can outlive a worktree, but resuming code work needs that branch checkout to exist again. Do not remove a checkout while its task or agent may still need it.
- Use `wt list`/`wt switch` to inspect or enter a checkout. Use Worktrunk or the user's Git UI to remove it only after confirming the work is no longer needed; never auto-clean branches or worktrees.
- For terminal navigation, use Worktrunk's zsh integration or Rex's Git worktree picker. Zoxide is a convenient directory fallback, not the source of worktree state.
- For Org task delegation, the explicit `--worktree PATH --base REF` option creates through Worktrunk. Existing workspaces remain the default; there is no implicit worktree creation.
