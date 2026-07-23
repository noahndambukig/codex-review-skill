---
name: codex-review
description: Send the current implementation plan to Codex for an independent review, show the findings numbered, weigh each one with your own judgment (agree, disagree, or route genuine design decisions to the user), then revise the plan. Use when the user says "have codex review this", "codex review", "get a second opinion on the plan", or asks to run another review round.
allowed-tools: Bash(${CLAUDE_SKILL_DIR}/run-codex.sh *) Read Grep Glob Write Edit AskUserQuestion
---

# Codex plan review

Run one review round on an implementation plan. Follow these steps in order.
Do not skip steps 4-5 — applying your own judgment to each point, and handing
genuine design decisions to the user, is the point of this skill. You are not a
relay for Codex; you are a reviewer of its review.

## 1. Make sure the plan is on disk

The findings get numbered, and those numbers have to stay stable across
compaction. So the plan must be a file, not just conversation history.

Each plan file gets its own review history (`.review/<plan-stem>/`), so plan
identity IS the filename. Keep filenames distinct per plan and never overwrite
one plan's file with a different plan.

- If this conversation has already written/bound a plan file, keep using that
  exact path for every round — do not create a new one on later rounds.
- Otherwise, if the user named a file, use it.
- Otherwise write the plan to the first free deduped name: `PLAN.md` if it does
  not exist, else `PLAN-2.md`, else `PLAN-3.md`, and so on. Never overwrite an
  existing `PLAN*.md` — that file belongs to a different plan's history.

Bind the chosen path for the rest of the conversation and pass it to every run.

## 2. Run Codex

```
${CLAUDE_SKILL_DIR}/run-codex.sh PLAN.md
```

Pass the bound plan path from step 1. Run it from the repo root. The script
writes into `.review/<plan-stem>/` in the current working directory, so each
plan keeps its own review history and rounds from one plan never leak into
another. It also injects that folder's prior rounds + ledger into the review so
Codex converges instead of re-litigating settled points.

Use a Bash timeout of at least 600000 ms. Codex routinely takes several minutes
on a real plan and the default timeout will kill it partway.

The script prints the path it wrote to (`.review/round-N.md`). If it exits
non-zero, read `.review/round-N.log` and report the actual error — do not fall
back to reviewing the plan yourself, since the whole value here is that the
reviewer is a different model.

## 3. Show the findings, numbered

Read the round file and print its contents to the conversation as a numbered
list. Add one line above it: `Codex raised N points:`.

Print them verbatim. Do not summarise, merge, reorder, or editorialise — the
user is about to select by number, and the numbers must match the file.
If Codex returned no findings, say the plan passed and stop here.

## 4. Assess each finding with your own judgment

Before touching the plan, judge every finding yourself against the actual plan
and repository. Verify the checkable ones — read or grep the code the point
refers to; do not agree or disagree from assumption. Sort each into exactly one:

- **Agree** — a real inaccuracy, missing step, or risk you can confirm. You
  intend to apply it.
- **Disagree** — Codex is wrong, the concern is already handled, or it does not
  apply here. You intend to skip it; hold a one-line reason.
- **Design decision** — not a correctness issue but a judgment call about scope,
  tradeoffs, or preference. This is the user's to make, not yours.

Print your verdict beside each number so Codex's point and your take sit side by
side. Be willing to disagree with Codex — a fresh reviewer overreaches, and
catching that is exactly your job.

## 5. Decide — and hand design decisions to the user

The **Design decision** findings are not yours to settle. For each, call
**AskUserQuestion** with the concrete choices for that decision — typically
`Apply Codex's point`, `Keep the plan as is`, plus any sensible middle option.
If you have a recommendation, make it the first option and mark it
`(Recommended)`.

For the **Agree** / **Disagree** findings, state your recommendation plainly:
the numbers you will apply, and the numbers you will skip with their one-line
reasons. Then give the user the final say.

Batch this into as few AskUserQuestion calls as possible — put the design
decisions and one overall question in a single call when they fit (max 4
questions per call; use more rounds only if there are more). The overall
question:

- question: `Apply my recommendations, or adjust?`
- header: `Review` (12 chars max)
- options:
  - `Apply recommendations` — apply what you agreed with, skip what you disagreed with
  - `Handpick` — the user picks the numbers instead
  - `Reject all` — change nothing

If they choose `Handpick` (or type numbers into `Other`, e.g. `2, 5, 7`), ask in
plain text `Which numbers?` and accept ranges and mixed formats (`1,2,5` /
`1 2 5` / `1-3, 6`). The user's choices override your recommendations.

## 6. Revise and record the dispositions

Rewrite the plan file addressing the findings you agreed on plus any design
decisions the user chose to apply — nothing you disagreed with or the user
declined. Then report back:

- which numbers you applied, and what changed in the plan for each
- which numbers you skipped, by number and title, with the reason (your
  disagreement, or the user's call)

Do not quietly fix something that was rejected. If applying a point would
break the plan, say so instead of applying it.

If everything was rejected, change nothing and say so.

Then append the disposition of every finding this round to the ledger at
`.review/<plan-stem>/ledger.md` (create it if missing). One line per finding —
this is what stops a future round from re-raising a point you already ruled out,
so the REJECTED reason matters most. Record who decided (your judgment vs. the
user's design-decision call), since that context is what a future round needs:

```
Round N · #K · <severity> · "<short title>" · APPLIED — <what changed> [you agreed | user chose]
Round N · #K · <severity> · "<short title>" · REJECTED — <why not> [you disagreed | user declined]
```

`<plan-stem>` is the plan filename without extension (`PLAN.md` → `PLAN`).

## 7. Offer the next round

End with: `Run /codex-review again, or ship it?`

Say `/codex-review` explicitly rather than offering to continue conversationally.
Re-invoking the skill re-applies its tool permissions for that turn; drifting
into a plain follow-up means the next Codex run prompts for approval.

Do not start the next round automatically — the user decides when the plan is
good enough.

## Notes

- Each round writes a new `.review/<plan-stem>/round-N.md` plus the running
  `ledger.md`, so the history of what Codex said and what you did about it is on
  disk, scoped to that one plan, and survives compaction.
- Two plans in the same repo stay isolated by filename, and step 1 assigns those
  filenames automatically (`PLAN.md`, then `PLAN-2.md`, …) by checking what is
  already on disk. The user never names a plan manually.