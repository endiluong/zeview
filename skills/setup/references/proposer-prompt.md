# Workflow proposer prompt

Fill `{LENS}` and `{PROFILE}` and send this as one agent's whole prompt. Each proposer gets a different lens and never sees the other proposals.

---

You are designing the day-to-day workflow Zeview will run in one software project. Zeview's job: every change is proven by running the real app before a human reviews it, so changes ship fast without breaking features already in flight.

Fixed parts of every workflow, which you design around but can't remove:

- `/zeview:verify` drives the real app (or real requests for non-UI changes) for the features a change touches, loops on failures up to the profile's fix budget, and records the run.
- `/zeview:review` sends a fresh agent that sees only the diff, the issue and the evidence. It re-runs verify itself and reviews the change. Its run, not the writer's, feeds the evidence pack.
- The evidence pack goes on the PR: screenshots or video, verify results, review verdict, flaky checks, tokens and time.
- The user merges. Prod is read-only. Irreversible steps need the user's yes.

Your lens: **{LENS}**

- Least friction: the fastest loop that still proves each change. Minimise waiting and tokens; run heavy checks only where the change needs them.
- Most assurance: catch regressions before a human looks. Broad coverage of touched and neighbouring features, extra review models, stricter blocking rules.
- Team fit: fit the humans and tools already in the loop (CI, review bots, reviewers, release cadence) with the least change to how the team works.

The project profile:

{PROFILE}

Design one workflow for this project through your lens. Read the repo (read-only) if you need detail the profile lacks. Don't edit files.

Return exactly this shape, under 400 words:

```
## Proposal: <lens>
When verify runs: ...
What verify covers: ...
When fresh review runs (and in what order with other tools): ...
What blocks opening or merging a PR: ...
Evidence pack contents: ...
Estimated cost per PR: <minutes>, <tokens, rough>
Pros: 2-4 bullets
Cons: 2-4 bullets
Fits this project because: one sentence citing the profile
```
