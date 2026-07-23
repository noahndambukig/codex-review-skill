# codex-review

A [Claude Code](https://code.claude.com) skill that runs iterative [Codex](https://github.com/openai/codex) reviews of an **implementation plan** (not code). Each round returns numbered findings; you accept all, handpick, or reject them, and Claude revises the plan.

**Made for remote control.** Because a review is a single `/codex-review` away, you don't need to be at your desk to get a second model's eyes on a plan. Fire it from your phone while you're out — kick off a round, read the numbered findings, and reply with the ones you want applied. Your plan keeps converging over a coffee break, on the train, wherever you are, without opening a laptop.

Its distinguishing feature: **per-plan review history**. Every round is recorded to disk with the disposition of each finding (applied or rejected, with your reasoning). Later rounds feed that history back to Codex, so the review *converges* instead of a fresh reviewer re-raising points you already ruled out.

## What it does

1. Writes the plan under discussion to a file (`PLAN.md`, or the next free `PLAN-2.md`, … — never overwriting another plan).
2. Runs Codex over it via `run-codex.sh`, injecting that plan's prior rounds + disposition ledger.
3. Prints numbered findings and asks: **Agree with all / Handpick / Reject all**.
4. Revises the plan for the chosen findings and appends the dispositions to the ledger.
5. Offers the next round. Repeat until Codex returns nothing.

History is scoped per plan under `.review/<plan-stem>/` (`round-N.md` + `ledger.md`), so two plans in the same repo never mix.

## Prerequisites

- **Claude Code** (`/plugin` support for the plugin install route).
- **[Codex CLI](https://github.com/openai/codex)** installed, **logged in**, and on your `PATH` — the skill shells out to `codex exec`, so you must have run `codex login` (or otherwise authenticated) beforehand. It errors clearly if the binary is missing.
- **Bash** — `run-codex.sh` is a bash script. Native on macOS/Linux; on Windows it runs through Claude Code's Bash tool.

## Install

### Option A — plugin (recommended)

```
/plugin marketplace add https://github.com/noahndambukig/codex-review-skill
/plugin install codex-review@codex-review-marketplace
```

Update later with `/plugin marketplace update codex-review-marketplace`.

### Option B — manual (plain skill folder)

Copy the skill folder into your skills directory:

```bash
# personal (available in every project)
git clone https://github.com/noahndambukig/codex-review-skill /tmp/codex-review-skill
cp -r /tmp/codex-review-skill/plugins/codex-review/skills/codex-review ~/.claude/skills/

# or project-scoped (committed with a repo)
cp -r /tmp/codex-review-skill/plugins/codex-review/skills/codex-review <project>/.claude/skills/
```

Both routes point at the same skill files.

## Usage

```
# plan something with Claude, then:
/codex-review
# pick findings -> Claude revises -> run again -> ... -> ship
```

You never name plan files or manage folders — the skill assigns filenames and scopes history automatically.

## What it writes into *your* repo

- `PLAN.md` / `PLAN-*.md` — the plan(s) under review.
- `.review/<plan-stem>/` — `round-N.md` findings and `ledger.md` dispositions.

Add both to your project's `.gitignore` if you don't want them tracked.

## License

MIT
