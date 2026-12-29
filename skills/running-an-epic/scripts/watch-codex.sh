#!/usr/bin/env bash
# Wait for Codex's review of a PR's head commit, then for CI; print the result.
# Usage: bash watch-codex.sh <owner/repo> <pr-number> <since-utc> [<sha>]
#   <since-utc>: the time the "@codex review" comment was posted, e.g. 2026-12-23T07:00:00Z
#   <sha>: the pushed head commit to wait for (default: the PR's head commit on GitHub). Exits when Codex finishes the
# head commit (prints "CODEX DONE: <state>" then the checks), when Codex says it hit its usage
# limit ("USAGE LIMIT"), or after an hour ("TIMEOUT").
set -u
REPO=$1; N=$2; SINCE=$3
SHA=${4:-$(gh pr view "$N" -R "$REPO" --json headRefOid -q .headRefOid)}
BOT=chatgpt-codex-connector[bot]
for _ in $(seq 1 120); do
  lim=$(gh api "repos/$REPO/issues/$N/comments" --jq ".[] | select(.user.login==\"$BOT\" and .created_at > \"$SINCE\" and (.body | test(\"usage limits\"))) | .created_at" 2>/dev/null | tail -1)
  if [ -n "$lim" ]; then echo "USAGE LIMIT at $lim"; exit 0; fi
  st=$(gh api "repos/$REPO/issues/$N/comments" --jq ".[] | select(.user.login==\"$BOT\") | (.body | capture(\"codex-review-state:v1 (?<s>\\\\{.*?\\\\}) -->\").s)" 2>/dev/null | tail -1)
  if echo "$st" | grep -q "\"commit_sha\":\"$SHA\".*\"status\":\"completed\""; then
    # gh pr checks exits 8 while checks are pending.
    for _ in $(seq 1 30); do gh pr checks "$N" -R "$REPO" >/dev/null 2>&1; [ $? -ne 8 ] && break; sleep 20; done
    echo "CODEX DONE: $st"; gh pr checks "$N" -R "$REPO"; exit 0
  fi
  sleep 30
done
echo TIMEOUT
