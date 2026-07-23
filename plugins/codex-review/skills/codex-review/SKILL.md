---
name: codex-review
description: Send the current implementation plan to Codex for an independent review, show the findings numbered, and let the user accept all, handpick, or reject them before revising the plan. Use when the user says "have codex review this", "codex review", "get a second opinion on the plan", or asks to run another review round.
allowed-tools: Bash(${CLAUDE_SKILL_DIR}/run-codex.sh *) Read Write Edit AskUserQuestion
---

# Codex plan review

Run one review round on an implementation plan. Follow these steps in order.
Do not skip step 4 — the picker is the point of this skill.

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

## 4. Ask what to do with them

Call **AskUserQuestion** with a single question, `multiSelect: false`:

- question: `What should I do with these?`
- header: `Review` (12 chars max)
- options:
  - `Agree with all` — apply every point
  - `Handpick` — choose which points to apply
  - `Reject all` — discard the review, leave the plan as is

An `Other` option is appended automatically. If the user types numbers into it
(`2, 5, 7`), treat that as a handpick selection and skip step 5.

## 5. If they chose Handpick

Ask in plain text: `Which numbers?` — nothing fancy, no second picker. On a
phone the keyboard is already open, and typing `1, 2, 5` is faster than
tapping through batched multi-selects.

Accept ranges and mixed formats (`1,2,5` / `1 2 5` / `1-3, 6`).

## 6. Revise and record the dispositions

Rewrite the plan file addressing only the selected findings. Then report back:

- which numbers you applied, and what changed in the plan for each
- which numbers you deliberately ignored, listed by number and title

Do not quietly fix something they rejected. If applying a selected point would
break the plan, say so instead of applying it.

If they chose `Reject all`, change nothing and say so.

Then append the disposition of every finding this round to the ledger at
`.review/<plan-stem>/ledger.md` (create it if missing). One line per finding —
this is what stops a future round from re-raising a point you already ruled out,
so the REJECTED reason matters most:

```
Round N · #K · <severity> · "<short title>" · APPLIED — <what changed>
Round N · #K · <severity> · "<short title>" · REJECTED — <why not>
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