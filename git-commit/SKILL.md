---
name: git-commit
description: Enforces git commit discipline inside repositories — commits verified, completed changes promptly with clear descriptive messages, and gates every push to a remote or public repository behind the sensitive-info-check skill. Load when finishing file edits in a git repo, or when the user says "commit", "save this", "commit and push", or "push my changes". Do NOT load for a standalone sensitive-information scan — sensitive-info-check owns that task. Do NOT load outside git repositories.
---

# Skill: git-commit

## Purpose

Never leave completed work uncommitted in a git repository, and never let anything reach a remote without a sensitive-information check. This skill owns commit discipline and the push gate; the `sensitive-info-check` skill owns the scan itself.

## Core Rules

- At the end of any task that modified files, check whether the directory is a git repository (`git rev-parse --is-inside-work-tree`). If yes, commit the completed changes before reporting done.
- Only commit work that is complete and verified (tests/build pass or the change is trivially safe). Do not commit half-finished work without saying so explicitly.
- Before **any** `git push`, load the `sensitive-info-check` skill and complete it first. Do not duplicate its scan rules here — defer to it by name.
- If the remote repository is public, or visibility is unclear, the sensitive-info-check is mandatory even if the user only said "push".
- Never commit secrets, `.env` files, keys, or credentials. If one is found in the changes, stop, do not stage it, and report it to the user.
- Never amend, rebase, or force-push commits that already exist on the remote unless the user explicitly asks.

## Workflow

1. Confirm repository and branch:

   ```bash
   git rev-parse --is-inside-work-tree
   git branch --show-current
   git status --short
   ```

2. Run the project's tests or build if the changes are non-trivial and a test runner exists.

3. Stage deliberately — prefer explicit paths over `git add -A` so stray files (`.env`, logs, dumps) are not swept in:

   ```bash
   git add src/foo.py tests/test_foo.py
   ```

4. Review what will actually be committed:

   ```bash
   git diff --cached --stat
   ```

5. Commit with a descriptive message (conventional style when the repo history uses it — check `git log --oneline -5`):

   ```bash
   git commit -m "$(cat <<'EOF'
   fix(auth): prevent token refresh loop on expired session

   - retry once with fresh token before failing
   - add regression test for expired-session path
   EOF
   )"
   ```

6. Report the commit hash and summary to the user.

## Push Gate (mandatory)

Before running `git push` or opening a PR:

1. Load the `sensitive-info-check` skill with the `skill` tool.
2. Follow that skill's workflow against the commits/diff being pushed.
3. If CRITICAL or HIGH findings: remediate per that skill, re-verify, and commit the fixes.
4. Push only after the scan is clean, or after presenting findings and getting explicit user approval.
5. If the repo uses feature branches + PRs (default branch is protected), do not push to `main`/`master` directly — create a feature branch and confirm with the user.

## Anti-Patterns

- Leaving verified changes uncommitted when the task ends.
- Pushing to a remote or public repo without running `sensitive-info-check`.
- Vague commit messages: "fix", "update", "wip", "changes".
- Blind `git add -A` / `git add .` without reviewing the staged file list.
- Committing on the default branch when the project clearly uses feature-branch flow.
- Amending or force-pushing already-pushed history unprompted.
- Re-implementing the sensitive-info scan here — defer to the `sensitive-info-check` skill by name.

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| Not a git repository | Wrong directory or no repo | Confirm with the user; do not `git init` unprompted |
| Nothing to commit | Changes already committed or nothing staged | `git log -1` to verify; report honestly |
| Merge conflicts on commit/push | Branch diverged | Pull/rebase only with user awareness; never silently force |
| Repo requires signed commits | `commit.gpgsign` set | Let the sign flow proceed; do not disable signing |
