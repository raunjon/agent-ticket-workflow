#!/usr/bin/env bash
# Tests for watch-pr.sh against a fake gh that serves fixtures. No network, no token.
#
#   bash .claude/skills/watching-pr-for-codex/watch-pr_test.sh
#
# Each case starts from an open PR 1 (head abc1234567…) with one "@codex review" request from "me" at 10:00, then
# changes only the fixtures it is about. A fixture missing from the directory is a failed read (as a 403 would be).
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fake="$tmp/gh"
cat >"$fake" <<'FAKE'
#!/usr/bin/env bash
if [ "$1" = repo ]; then echo o/r; exit 0; fi
shift
path=$1; shift
expr=
while [ $# -gt 0 ]; do case $1 in --jq) expr=$2; shift 2 ;; *) shift ;; esac; done
if [ "$path" = user ]; then echo '{"login":"me"}' | jq -r "$expr"; exit 0; fi
file="$FIX/$(printf '%s' "${path%%\?*}" | tr / _).json"
[ -f "$file" ] || exit 1
if [ -n "$expr" ]; then jq -r "$expr" "$file"; else cat "$file"; fi
FAKE
chmod +x "$fake"

REQUEST='{"id":100,"user":{"login":"me"},"body":"@codex review","created_at":"2026-01-01T10:00:00Z"}'
put() { printf '%s' "$2" >"$FIX/$(printf '%s' "$1" | tr / _).json"; }
drop() { rm -f "$FIX/$(printf '%s' "$1" | tr / _).json"; }

fresh() {
  export FIX="$tmp/fix-$RANDOM$RANDOM"
  mkdir -p "$FIX"
  put repos/o/r/pulls/1 '{"state":"open","merged":false,"head":{"sha":"abc1234567890"},"created_at":"2026-01-01T09:00:00Z"}'
  put repos/o/r/issues/1/comments "[$REQUEST]"
  put repos/o/r/issues/comments/100 "$REQUEST"
  put repos/o/r/pulls/1/comments '[]'
  put repos/o/r/pulls/1/reviews '[]'
  # No repos/o/r/issues/1/reactions: our token gets a 403 on PR reactions.
}

watch() { WATCH_GH="$fake" WATCH_ONCE=1 bash "$here/watch-pr.sh" 1; }

passed=0
failed=0
expect() { # expect <case name> <expected output> <expected exit>
  local out code
  out=$(watch)
  code=$?
  if [ "$out" = "$2" ] && [ "$code" = "$3" ]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    printf 'FAIL %s\n  expected (exit %s): %s\n  got      (exit %s): %s\n' "$1" "$3" "$2" "$code" "$out"
  fi
}

inline() { # inline <id> <login> <created_at> [in_reply_to_id]
  printf '{"id":%s,"user":{"login":"%s"},"created_at":"%s","path":"a.ts","line":3,"in_reply_to_id":%s}' "$1" "$2" "$3" "${4:-null}"
}
comment() { # comment <id> <login> <created_at> <body>
  jq -cn --argjson id "$1" --arg login "$2" --arg at "$3" --arg body "$4" '{id:$id,user:{login:$login},created_at:$at,body:$body}'
}
CODEX=chatgpt-codex-connector[bot]
receipt() { printf '<!-- codex-review-receipt:v1 -->\n\nCodex Review: Didn'"'"'t find any major issues. Swish!\n\n**Reviewed commit:** `%s`' "$1"; }

# --- nothing yet -----------------------------------------------------------------------------------------------
fresh
expect "nothing after the request: nothing to report" "" 3

# --- the PR itself --------------------------------------------------------------------------------------------
fresh
put repos/o/r/pulls/1 '{"state":"closed","merged":true,"head":{"sha":"abc1234567890"}}'
expect "a merged PR stops the watch" "pr-closed merged" 0
fresh
put repos/o/r/pulls/1 '{"state":"closed","merged":false,"head":{"sha":"abc1234567890"}}'
expect "a closed, unmerged PR stops the watch" "pr-closed closed" 0
fresh
drop repos/o/r/pulls/1
expect "an unreadable PR is a read error" "watch-error read failed" 1

# --- inline comments ------------------------------------------------------------------------------------------
fresh
put repos/o/r/pulls/1/comments "[$(inline 1 "$CODEX" 2026-01-01T10:05:00Z)]"
expect "Codex opening a thread is a finding" "finding inline 1 $CODEX a.ts:3" 0
fresh
put repos/o/r/pulls/1/comments "[$(inline 2 "$CODEX" 2026-01-01T10:05:00Z 1)]"
expect "Codex replying inside a thread is not" "" 3
fresh
put repos/o/r/pulls/1/comments "[$(inline 3 reviewer 2026-01-01T10:05:00Z 1)]"
expect "a person replying inside a thread is a finding" "finding inline 3 reviewer a.ts:3" 0
fresh
put repos/o/r/pulls/1/comments "[$(inline 4 "$CODEX" 2026-01-01T09:30:00Z), $(inline 5 me 2026-01-01T10:05:00Z)]"
expect "comments before the request, and your own, are not" "" 3

# --- top-level comments ---------------------------------------------------------------------------------------
fresh
put repos/o/r/issues/1/comments "[$REQUEST, $(comment 10 "$CODEX" 2026-01-01T10:06:00Z "$(receipt abc1234567)")]"
expect "a clean receipt for the head ends the watch" "codex-clean receipt 10 abc1234567" 0
fresh
put repos/o/r/issues/1/comments "[$REQUEST, $(comment 11 "$CODEX" 2026-01-01T10:06:00Z "$(receipt 0dd0000000)")]"
expect "a clean receipt for an older commit is stale" "codex-stale 0dd0000000 abc1234567" 0
fresh
put repos/o/r/issues/1/comments "[$REQUEST, $(comment 12 "$CODEX" 2026-01-01T10:06:00Z "To use Codex here, create an environment for this repo.")]"
expect "any other Codex comment is a note" "codex-note 12" 0
fresh
put repos/o/r/issues/1/comments "[$REQUEST, $(comment 13 "$CODEX" 2026-01-01T10:06:00Z "<!-- codex-pull-request-review-summary -->"), $(comment 14 'github-actions[bot]' 2026-01-01T10:06:00Z '<!-- branch-preview -->'), $(comment 15 me 2026-01-01T10:06:00Z hello)]"
expect "Codex's summary board, the preview bot and your own comments are ignored" "" 3
fresh
put repos/o/r/issues/1/comments "[$REQUEST, $(comment 16 reviewer 2026-01-01T10:06:00Z 'Please rename this')]"
expect "a person's comment is a finding" "finding comment 16 reviewer" 0

# --- reviews --------------------------------------------------------------------------------------------------
fresh
put repos/o/r/pulls/1/reviews '[{"id":20,"user":{"login":"reviewer"},"state":"COMMENTED","body":"A few notes","submitted_at":"2026-01-01T10:07:00Z"},
  {"id":21,"user":{"login":"reviewer"},"state":"COMMENTED","body":"","submitted_at":"2026-01-01T10:07:00Z"},
  {"id":22,"user":{"login":"chatgpt-codex-connector[bot]"},"state":"COMMENTED","body":"### 💡 Codex Review","submitted_at":"2026-01-01T10:07:00Z"},
  {"id":23,"user":{"login":"lead"},"state":"CHANGES_REQUESTED","body":"","submitted_at":"2026-01-01T10:07:00Z"}]'
expect "reviews with a body or a change request count; empty ones and Codex's own don't" \
  "$(printf 'finding review 20 reviewer COMMENTED\nfinding review 23 lead CHANGES_REQUESTED')" 0

# --- reactions on the PR ---------------------------------------------------------------------------------------
fresh
put repos/o/r/issues/1/reactions '[{"id":30,"content":"+1","created_at":"2026-01-01T10:08:00Z","user":{"login":"chatgpt-codex-connector[bot]"}}]'
expect "Codex's 👍 on the PR after the request ends the watch" "codex-clean thumbs-up 30" 0
fresh
put repos/o/r/issues/1/reactions '[{"id":31,"content":"+1","created_at":"2026-01-01T09:30:00Z","user":{"login":"chatgpt-codex-connector[bot]"}},
  {"id":32,"content":"eyes","created_at":"2026-01-01T10:08:00Z","user":{"login":"chatgpt-codex-connector[bot]"}}]'
expect "a 👍 from before the request, or 👀, doesn't" "" 3
# (Every other case runs without a reactions fixture: unreadable PR reactions are skipped, not a read error.)

# --- no request yet -------------------------------------------------------------------------------------------
fresh
put repos/o/r/issues/1/comments '[]'
put repos/o/r/pulls/1/comments "[$(inline 40 "$CODEX" 2026-01-01T09:30:00Z)]"
expect "with no request, the PR's creation is the anchor" "finding inline 40 $CODEX a.ts:3" 0

echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
