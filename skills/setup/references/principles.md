# Principle docs

Draft `PRODUCT.md`, `DESIGN.md` and `SECURITY.md` from the repo and have the user correct them. They tell the reviewer how this product is meant to work, so it can catch a change that runs fine but goes against what the user wants. A missing doc never blocks anything: reviews print a warning, skip that doc's check and go on.

## 1. See what exists

Run `"${CLAUDE_PLUGIN_ROOT}/scripts/zeview-docs.sh"`. Work only on the docs it reports `missing`, unless the user asked to revise one that exists.

Never overwrite an existing doc. If it lacks sections the template has, show the additions and add them only after the user says yes. A `docs/SECURITY.md` that only says how to report a vulnerability is a common case: keep that text and offer to add the threat model below it. With `local` or `home` storage, leave the repo's file alone and write the threat model as a private doc (step 4), which wins over the repo's.

## 2. Draft

Start from `${CLAUDE_PLUGIN_ROOT}/templates/docs/`. Fill each file from what the repo shows:

- **PRODUCT**: README, existing docs, CLAUDE.md and AGENTS.md, landing page text, onboarding flows. Issues and PRs that reversed or rejected a change are the best source for what the user doesn't want.
- **DESIGN**: design tokens and theme files, shared components, lint rules for UI or accessibility, copy and error messages. With no UI: API naming, response and error shapes, CLI output.
- **SECURITY**: auth and session code, middleware, public routes, input validation, secret handling, and the profile's Environments and Data access sections.

Rules for the draft:

- Under a page each (about 60 lines). The reviewer reads all three on every review, so length costs tokens every time.
- Write rules that a change can be checked against. "Delete always asks first" works; "be user-friendly" doesn't.
- Put a rule under **Must** only when breaking it should stop a merge. In CI with the gate, a broken Must turns the check red. When unsure, use **Prefer**.
- Code shows what the product does, not what the user wants. Cite the file or PR behind each rule in the draft you show the user, and mark guesses as guesses.
- Put no secrets, internal hostnames or unfixed weaknesses in any of them. If you find a weakness while drafting, tell the user in the session.

Write drafts to `<runs_dir>/principles-draft/`, not the project.

## 3. Correct with the user

Show one doc at a time, short enough to read in the session. Then ask with `AskUserQuestion`, at most four questions per doc, about what the repo can't show:

- PRODUCT: who it's for, what must never happen, what is out of scope.
- DESIGN: which screens or components are the reference, what looks wrong today and shouldn't be copied.
- SECURITY: who can reach the app, what would hurt most if it leaked, which risks are fine to accept.

Confirm every Must rule and every accepted risk explicitly. Remove a guess the user didn't confirm. If the user skips a doc, don't write it.

## 4. Save

Where they go follows the profile's `storage`:

- `committed`: `<repo_root>/docs/`. They are new, uncommitted files. Tell the user to merge them through a normal PR, because reviews read them from the PR's base branch.
- `local` or `home`: `<zeview_dir>/docs/`, so nothing is added to the repo. Reviews name the rule a PR breaks but don't quote these private docs on the PR. CI can't see them there and will warn. If the user wants them in the repo's `docs/` instead, that is their yes for those files.

On a public repo, tell the user that GitHub shows `docs/SECURITY.md` as the repo's security policy, so its text should be fine for anyone to read.

Remove every `<...>` placeholder and the citations you added for the user. Run `zeview-docs.sh` again to confirm it finds them, then update the profile's `Principles` row in Setup phases (add the row if the profile predates it).
