#!/usr/bin/env bash
# Watches a PR for the answer to its latest "@codex review" request. Meant to run under the Monitor tool: every
# stdout line wakes the agent.
#
#   bash watch-pr.sh <pr-number> [request-comment-id]
#
# Only activity created after the request counts (after the PR was opened, when there is no request yet: Codex
# reviews a new PR by itself), so the script keeps no state: re-arming it after the Monitor's 30-minute limit
# neither repeats nor misses anything. It prints, then exits:
#   codex-clean <how>                      Codex finished and found nothing (its receipt comment, or a 👍 on the PR)
#   codex-stale <reviewed> <head>          Codex found nothing, but in a commit older than the PR's head
#   finding inline <id> <login> <path:line>  a new inline review comment from anyone but you
#   finding comment <id> <login>             a new top-level comment from a person (not you, not the preview bot)
#   codex-note <id>                          a Codex comment that is neither a review nor its summary (a setup message,
#                                            such as "create an environment for this repo")
#   finding review <id> <login> <state>      a new review with a body or a change request from someone other than Codex
#   codex-silent <minutes>                   nothing at all since the request for WATCH_MAX_MINUTES (default 60)
#   pr-closed merged|closed                  the PR was merged or closed: nothing more will be reviewed here
#   watch-error <reason>                     the PR or request can't be read, or three reads in a row failed
# Codex's 👀 on the request only means it is still reviewing, so it is ignored.
set -uo pipefail

pr=${1:?usage: watch-pr.sh <pr-number> [request-comment-id]}
interval=${WATCH_INTERVAL:-60}
max_minutes=${WATCH_MAX_MINUTES:-60}
# Tests: WATCH_GH replaces gh with a fake that serves fixtures, and WATCH_ONCE=1 runs a single check, prints it and
# exits (3 when there was nothing to report).
once=${WATCH_ONCE:-}

# If the main checkout has an .envrc (a per-repo GitHub token loaded by direnv), run gh through it: worktrees don't
# load it, and this may run in one. Otherwise plain gh.
if [ -n "${WATCH_GH:-}" ]; then
  main=.
  gh_() { "$WATCH_GH" "$@" 2>/dev/null; }
else
  main=$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")
  if [ -f "$main/.envrc" ] && command -v direnv >/dev/null 2>&1; then
    gh_() { direnv exec "$main" gh "$@" 2>/dev/null; }
  else
    gh_() { gh "$@" 2>/dev/null; }
  fi
fi
# Every page of a list endpoint as one JSON array.
list() { gh_ api "$1" --paginate | jq -s 'add // []'; }

repo=$(gh_ repo view --json nameWithOwner --jq .nameWithOwner) || { echo "watch-error gh can't read the repo (gh auth status? direnv allow in $main?)"; exit 1; }
me=$(gh_ api user --jq .login) || { echo "watch-error gh can't read the signed-in user"; exit 1; }

request=${2:-}
if [ -z "$request" ]; then
  request=$(list "repos/$repo/issues/$pr/comments" |
    jq -r --arg me "$me" '[.[] | select(.user.login == $me and (.body | test("^\\s*@codex review")))] | last | .id // empty')
fi
if [ -n "$request" ]; then
  since=$(gh_ api "repos/$repo/issues/comments/$request" --jq .created_at) || { echo "watch-error can't read request $request"; exit 1; }
else
  since=$(gh_ api "repos/$repo/pulls/$pr" --jq .created_at) || { echo "watch-error can't read PR $pr"; exit 1; }
fi

check() {
  local inline comments reviews reactions head pull
  pull=$(gh_ api "repos/$repo/pulls/$pr") || return 1
  # A merged or closed PR gets no more reviews, and new pushes to its branch don't reach the base.
  if [ "$(jq -r .state <<<"$pull")" = closed ]; then
    if [ "$(jq -r .merged <<<"$pull")" = true ]; then echo "pr-closed merged"; else echo "pr-closed closed"; fi
    return 0
  fi
  head=$(jq -r .head.sha <<<"$pull")
  inline=$(list "repos/$repo/pulls/$pr/comments?since=$since") || return 1
  comments=$(list "repos/$repo/issues/$pr/comments?since=$since") || return 1
  reviews=$(list "repos/$repo/pulls/$pr/reviews") || return 1
  # Codex's clean 👍 goes on the PR itself. Our token can't read PR reactions (403), so that check is skipped then:
  # in this repo every clean review has also come with a receipt comment, which is what usually ends the watch.
  reactions=$(list "repos/$repo/issues/$pr/reactions") || reactions='[]'

  # Codex's replies inside a thread answer the thread (often with a setup note), not the review request; its
  # findings always open new threads. A person's reply in a thread still counts.
  jq -r --arg me "$me" --arg since "$since" '.[] | select(.created_at > $since and .user.login != $me
      and ((.user.login | test("codex")) and .in_reply_to_id != null | not))
    | "finding inline \(.id) \(.user.login) \(.path):\(.line // .original_line // "-")"' <<<"$inline"
  # A clean receipt names the commit it reviewed ("Reviewed commit: `f14a75120f`"); one older than the head is stale.
  # Codex's "review summary" comment is a status board it keeps editing, not a review.
  jq -r --arg me "$me" --arg since "$since" --arg head "$head" '.[] | select(.created_at > $since
      and .user.login != $me and .user.login != "github-actions[bot]"
      and (.body | test("codex-pull-request-review-summary") | not))
    | if (.body | test("codex-review-receipt")) and (.body | test("Didn.t find any major issues")) then
        ((.body | capture("Reviewed commit:\\*\\* `(?<sha>[0-9a-f]+)`") | .sha) // "") as $sha
        | if $sha == "" or ($head | startswith($sha)) then "codex-clean receipt \(.id) \($sha)"
          else "codex-stale \($sha) \($head[0:10])" end
      elif (.user.login | test("codex")) then "codex-note \(.id)"
      else "finding comment \(.id) \(.user.login)" end' <<<"$comments"
  # Codex's own review body only introduces its inline comments, which are reported above.
  jq -r --arg me "$me" --arg since "$since" '.[] | select(.submitted_at > $since and .user.login != $me
      and (.user.login | test("codex") | not) and ((.body // "") != "" or .state == "CHANGES_REQUESTED"))
    | "finding review \(.id) \(.user.login) \(.state)"' <<<"$reviews"
  jq -r --arg since "$since" '.[] | select(.content == "+1" and .created_at > $since and (.user.login | test("codex")))
    | "codex-clean thumbs-up \(.id)"' <<<"$reactions"
}

started=$(date -u -j -f '%Y-%m-%dT%H:%M:%SZ' "$since" +%s 2>/dev/null || date -u -d "$since" +%s)
fails=0
while true; do
  if events=$(check); then
    fails=0
    if [ -n "$events" ]; then
      echo "$events"
      exit 0
    fi
    [ -n "$once" ] && exit 3
    waited=$(( ($(date +%s) - started) / 60 ))
    if [ "$waited" -ge "$max_minutes" ]; then
      echo "codex-silent $waited"
      exit 0
    fi
  else
    [ -n "$once" ] && { echo "watch-error read failed"; exit 1; }
    fails=$((fails + 1))
    if [ "$fails" -ge 3 ]; then
      echo "watch-error three reads of PR $pr failed in a row"
      exit 1
    fi
  fi
  sleep "$interval"
done
