---
name: running-an-epic
description: Use when the user asks to start, run, continue or finish a whole Jira epic or phase in any project (e.g. "start Phase 5", "do the APP-90 epic", "continue the epic", "what's next?" mid-epic) rather than a single ticket.
---

# Running an epic

## Overview

An epic is run as a chain: each child ticket in build order goes from Jira to a merged PR, then the next starts,
without stopping to ask between tickets. The user is the reviewer of last resort; Codex's review is the gate.
This skill sets the rules for the whole run; it holds nothing about any one project. Everything that differs per
project (base branch, Jira ids, commands, extra checks) comes from the project's **Epic facts** (below). For each
ticket's own steps, also follow `working-on-a-ticket` and `resolving-pr-review-comments` where they apply, except where
this skill or the Epic facts say otherwise: for epic work they win, including the base branch.

**Core principle:** never idle and never defer. Either you are building, or a watcher is waiting on Codex for you.
Every Codex finding gets fixed.

**"Wrap it up fast" means fewer rounds, not fewer steps.** When the user pushes for speed, self-review harder before
the PR. It never means skipping the watcher, deferring a finding, or merging before the head commit is clean.

## Epic facts: read them first

Each project keeps its facts in an `## Epic facts` section of its `docs/ticket-workflow.md` (see
[`templates/ticket-workflow.md`](../../templates/ticket-workflow.md)). Read it before
anything else. The section has these entries:

```markdown
## Epic facts

- **Repo / base:** <owner/repo>, PRs into `<base>`
- **Jira:** site <site>, project <KEY>, cloudId <id>; transitions <id> To Do, <id> In Progress, <id> Testing, <id> Done
- **Verify:** <format command>; <lint command>; <full test command> (<how long it takes>)
- **Review:** <reviewer, e.g. Codex via "@codex review">
- **Merge:** <who merges, e.g. "merge myself when Codex is clean and CI green">
- **Standing rules:** <decisions that hold for every epic in this project, or "none">
- **Extra checks:** <this project's own self-review lines, added as reviews find new kinds of bug>
```

**No section, or an entry missing:** work it out once (the git remote and default branch,
`getTransitionsForJiraIssue` on a ticket, the repo's CI config and README for commands), ask the user only for
what you can't find (who merges, if nothing says), then add or complete the section in `docs/ticket-workflow.md` as part of the
epic's first PR. Don't create a separate file for it.

**Keeping it current:** when a review finds a kind of bug the checklists below don't cover, add a line for it to
**Extra checks** in the same PR as the fix. When the user states a rule meant for every epic, add it to
**Standing rules**.

## Before the first ticket: ask once

1. Read the epic (`getJiraIssue`) and its children: `searchJiraIssuesUsingJql` with
   `parent = <EPIC> ORDER BY key`, fields `summary, status`. The build order is the epic's "Tickets" (or
   "Children") list, else key order. Check each ticket's "Depends on": a dependency outside the epic that isn't Done stops the
   chain at that ticket; say which and ask.
2. Ask **one** `AskUserQuestion` covering the whole epic:
   - **Where:** same checkout for the whole epic (recommended unless another session works in it: check
     `git worktree list` and any other agent sessions you have running) or a new worktree.
   - **Base:** each ticket's PR straight into the base branch (recommended), or stacked on an epic branch,
     if the user has asked for that before.
   Don't ask either again for this epic's tickets. Save the answer as a project memory named
   `<epic-key>-epic-run` (e.g. `app-90-epic-run`); update it rather than adding a second.
3. Save (or confirm) a memory that, for this epic, a PR is merged when Codex is clean and CI green
   (see Merging), in that same memory. That overrides "never merge" in `working-on-a-ticket` for this epic only.
4. A child already Done is skipped. A child at Idea / "Later" is asked about before the chain reaches it.

## Each ticket

| Step | Do |
|---|---|
| Start | `git fetch`; then Jira transition to In Progress; then `git switch -c <KEY>-<n>-<slug> origin/<base>`; `git branch --unset-upstream` |
| Build | Test-first; only the ticket's Scope; each "Done when" line has a test |
| Self-review | Run the checklist below and the Epic facts' **Extra checks** **before** opening the PR |
| Verify | The **Verify** commands from the Epic facts; a suite over 2 min runs with a 300000 ms timeout or in the background |
| PR | Commit, `git push -u origin <branch>`, `gh pr create --base <base>`; `gh pr comment <n> --body "@codex review"`; note the UTC time |
| Track | Jira to Testing + comment with the PR link |
| Listen | Start the watcher (below) in the background **in the same turn**, then end the turn |
| Findings | Fix every one (below), push, reply on each thread, `@codex review` again, restart the watcher |
| Merge | When clean (below), merge as the Epic facts' **Merge** says, Jira to Done + comment, `git fetch && git switch <base> && git merge --ff-only origin/<base>`, start the next ticket |

## Listening: the watcher

Right after every `@codex review` comment, start this in the background (`run_in_background: true`), passing the
commit you just pushed:

```bash
bash .claude/skills/running-an-epic/scripts/watch-codex.sh <owner/repo> <pr> <utc-time-of-the-comment> <pushed-sha>
```

The script calls `gh`: if the Epic facts' **Standing rules** say how to run `gh` in this repo (a token to unset, a
`direnv exec`), run the script the same way, e.g. `env -u GH_TOKEN bash .../watch-codex.sh ...`.

It exits when Codex finishes the head commit (`CODEX DONE: {...}` plus the CI checks), when Codex replies that it
hit its usage limit (`USAGE LIMIT`), or after an hour (`TIMEOUT`, so restart it). The harness wakes you when it
exits. Never end a turn after a `@codex review` without a watcher running: a review that sits unread stalls
the whole chain.

On `USAGE LIMIT`: tell the user and wait for them; don't merge on an unreviewed commit.
On `TIMEOUT`: restart it once; after a second timeout, post `@codex review` again and restart; after a third, tell
the user Codex isn't answering.

## Findings: fix every one

Read the findings on the head commit:

```bash
gh api repos/<owner/repo>/pulls/<n>/comments --jq '.[] | select(.in_reply_to_id==null and .original_commit_id=="<sha>")'
```

(Empty but `has_any_findings:true`: read the latest review's comments, `gh api .../pulls/<n>/reviews --jq '.[-1].id'`
then `.../reviews/<id>/comments`.)

For each finding: write a regression test, confirm it fails on the current code, fix, confirm it passes. Then run the
full suite, commit, push, and reply on the thread:
`gh api repos/<owner/repo>/pulls/<n>/comments/<id>/replies -f body="Fixed in <sha>: <what changed>. Test: <name>."`

**Never defer a finding**, however minor ("display-only", "follow-up ticket", "edge case"). The rule is: fix
all findings. If a finding is truly wrong, reply with the evidence and still re-request review; only a real product
decision goes to the user.

## Self-review checklist (to keep rounds few)

Review findings repeat. Before opening each PR, check the change against each line here and each of the project's
**Extra checks**, and add a test for any that apply:

- **Races:** two requests or a background job acting on one record at once. Lock the row (and check the database
  really locks: SQLite ignores `FOR UPDATE`). Unique constraints for anything that must happen once.
- **Outbound calls:** reserve the unique id (row) before the call; on an unknown outcome keep the claim, never roll
  it back; only a surely-failed call frees it.
- **Stale state:** what happens when config, knowledge or the record's links (e.g. an offering) change between
  when something is recorded and when it is acted on? Judge things at the time they happen.
- **Every path:** the UI, the API and background jobs must open and close the same records the same way.
- **Async:** no blocking DB or network call inside an async handler.
- **Live updates:** if pages update live, a new kind of record must make open pages redraw without wiping what the
  user is typing.
- **Existing data:** does the migration need a backfill so old rows get the new behaviour?
- **Docs:** README, API docs, event lists, decision logs, and any test that lists routes or events.

## Merging

Clean means Codex's state marker for the **head commit** says `"status":"completed"` and
`"has_any_findings":false`, and every CI check passes. `"status":"failed"` is not a review: it usually comes with a
"usage limits" comment, so treat it as `USAGE LIMIT`.
An older commit's clean review doesn't count. If the Epic facts' **Merge** says the user merges, stop at clean, tell
them the PR is ready, and wait. Otherwise:

```bash
gh pr merge <n> --merge --match-head-commit <sha>
```

Jira to Done with a comment (PR link, what Codex found and how it was fixed), update the base locally, and start the
next ticket in the same turn. Say in one line what merged and what's starting.

- **Codex clean, CI red:** not clean. Read the failing job (`gh run view --log-failed`), fix it like a finding (test
  first where it's a real bug), push, `@codex review`, watcher.
- **Merge conflict with the base:** `git fetch && git rebase origin/<base>`, resolve, full suite, `git push
  --force-with-lease`, `@codex review`, watcher. The new head needs its own clean review.
- **Jira tools unavailable:** keep going; list the Jira transitions and comments you owe in your message and do them
  when the tools come back.

## When to stop and ask

- A real product decision: the ticket and the plan disagree, or a scope choice changes what the user gets.
- An outward-facing step (a real send to a real number, a deploy): never do it yourself. Cover the behaviour with
  tests, note the step in the PR and the Jira comment as the user's to do, and carry on with the chain; the ticket
  can still merge. Mention it again when reporting the epic done.
- A dependency outside the epic isn't Done.
- Codex hit its usage limit.
- After the last child is Done: report what the epic delivered and what is still the user's to do, then ask
  whether to close the epic (Done + summary comment), as a plain question in your message with the choices
  (close / leave open). Never close it unasked.

## Common mistakes

| Mistake | Instead |
|---|---|
| Ending the turn after `@codex review` with nothing watching | Start the watcher in the same turn |
| "This finding is minor, I'll note it as a follow-up" | Fix it now, with a test |
| Opening the PR straight after the tests pass | Self-review checklist first: each Codex round costs more than the check |
| Asking "same checkout or worktree?" on every ticket | Ask once per epic |
| Hard-coding a project's ids or commands in this skill | They go in that project's Epic facts |
| Merging on an older commit's clean review | Only the head commit's state counts |
| Waiting for the user after a merge | Start the next ticket |
| Closing the epic when the last ticket merges | Ask first |
