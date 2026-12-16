---
name: watching-pr-for-codex
description: Use when a PR has just been raised, or "@codex review" has just been posted on one, and the work isn't finished until Codex comes back with no findings; also when the user asks to "listen for comments", "watch the PR" or keep going "until Codex is happy". Covers GitHub PRs reviewed by the chatgpt-codex-connector bot.
---

# Watching a PR until Codex is clean

## Overview

Raising a PR starts a review loop, it doesn't end the task. Codex reviews the PR (by itself when it opens, then on each `@codex review`), and each round of findings is fixed and re-requested until Codex answers "Didn't find any major issues" for the PR's current head. This skill keeps the session listening between rounds without polling by hand.

## How to listen

Run `watch-pr.sh` (next to this file) under the **Monitor** tool:

- command: `bash <absolute path to this skill>/watch-pr.sh <pr-number>`, from any checkout of the repo (the main one or
  a worktree: the script only needs the repo, not the branch)
- `timeout_ms`: `1800000` (the maximum), description: `Codex review on PR <n>`

The script anchors on your latest `@codex review` comment (or the PR's creation, before there is one), reports only what came after it, prints one batch of lines, and exits. If the main checkout has an `.envrc` (a per-repo GitHub token loaded by `direnv`), it runs `gh` through that, so it works from a worktree; otherwise it uses plain `gh`. After changing it, run `bash watch-pr_test.sh` (fixtures and a fake `gh`; no network). Don't use `ScheduleWakeup` or a foreground `sleep` loop for this: `ScheduleWakeup` only works inside `/loop`, and a foreground loop blocks the session.

## What each line means

One wake-up can carry several lines. If any is a `finding`, treat the batch as findings, even beside a `codex-clean`.

| Line | Do this |
|---|---|
| `finding inline / comment / review ...` | Run the **resolving-pr-review-comments** skill for the whole PR (it fetches every open thread, not only these). Its last step posts `@codex review`. Check that the push landed (the PR's head is your local `HEAD`) and that the new request exists, then start the watch again. |
| `codex-clean receipt <id> <sha>` or `codex-clean thumbs-up <id>` | Done. Send a PushNotification, then report the rounds (below). |
| `codex-stale <reviewed> <head>` | Codex passed an older commit. Post one `@codex review` and start the watch again. |
| `codex-note <id>` | Codex said something other than a review (e.g. "create an environment for this repo"). Read it. If Codex can't review, post one `@codex review` to retry and start the watch again; if the same note comes back, send a PushNotification quoting it and stop: only the user can fix Codex's setup. |
| `codex-silent <minutes>` | No answer for an hour. Send a PushNotification and stop; don't post more requests. Say that Codex may have answered with only a 👍 on the PR, which our token can't read, so the user should look at the PR page. |
| `watch-error ...` | Fix what it names (often `gh auth status`, or `direnv allow` in the main checkout). If you can't, send a PushNotification and stop. |
| `pr-closed merged` or `pr-closed closed` | Stop. Nothing pushed to the branch now reaches the base, so if fixes landed after the merge, tell the user which commits and offer a follow-up PR; don't push more to the old branch. |
| Monitor expired with no line | Start the same command again at once. Nothing is lost: the script keeps no state. |

Codex's 👀 on a request means it is still reviewing. The script ignores it; so should you.

## Keep going

The user asked for a clean review, so keep looping however many rounds it takes (ten is not unusual), and say in one or two lines what each round found and fixed. A finding that is the user's call (scope creep, another repo, a cross-repo contract) still gets its reply in the thread per resolving-pr-review-comments, and the loop continues.

The one reason to stop early: Codex raises again something a previous round fixed or pushed back on, and a second answer wouldn't change its mind. Reply in the thread, send a PushNotification naming the thread, and wait for the user.

## When it ends, report

- the clean commit and how many rounds it took;
- per round: what Codex raised, what was fixed (commit SHAs), what was pushed back on and why;
- anything left for the user: checks you couldn't run or read, things not tried in a browser.

## Common mistakes

- Treating Codex's review **receipt** as clean. A findings review carries the same `codex-review-receipt` marker; only "Didn't find any major issues" is clean.
- Watching only Codex. A person's comment on the PR is a finding too. Comments posted from the account the session uses (the user's own, here) are filtered out as yours, so the user tells the session about those directly.
- Starting the watch before the new `@codex review` is posted: it would anchor on the old request and report the round you just fixed.
- Running `gh` directly in a worktree when the token comes from the main checkout's `.envrc`: there is no token there. Use `direnv exec <main checkout> gh ...`.
