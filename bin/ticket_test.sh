#!/usr/bin/env bash
# Tests for `ticket --yes --json`. No network: a temp git repo, a fake claude, temp skills home.
#   bash bin/ticket_test.sh
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
ticket=$here/ticket
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; fails=$((fails + 1)); }
check() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }

# A fake claude that leaves a marker if anything runs it.
marker=$tmp/claude-ran
printf '#!/usr/bin/env bash\ntouch %q\n' "$marker" > "$tmp/fake-claude"
chmod +x "$tmp/fake-claude"
export TICKET_CLAUDE=$tmp/fake-claude
# Every skill installed globally, so only the facts file decides set-up.
export TICKET_SKILLS_HOME=$tmp/skills
for s in working-on-a-ticket writing-jira-tickets watching-pr-for-codex resolving-pr-review-comments planning-an-epic running-an-epic; do
  mkdir -p "$TICKET_SKILLS_HOME/$s"; echo "# $s" > "$TICKET_SKILLS_HOME/$s/SKILL.md"
done

make_repo() {
  git init -q "$1" && git -C "$1" commit -q --allow-empty -m init
}

# A set-up repo.
repo=$tmp/repo
make_repo "$repo"
mkdir -p "$repo/docs"
cat > "$repo/docs/ticket-workflow.md" <<'EOF'
| Fact | Value |
|---|---|
| Jira site | `acme.atlassian.net` |
| Ask about a worktree first | yes |
| Checks before a PR | `npm test` |
| Previews | a preview per branch |
| Jira MCP server | `atlassian` |
| Also allowed | none |
EOF

out=$(cd "$repo" && "$ticket" --yes --json APP-5 </dev/null 2>"$tmp/err"); code=$?
check "(a) exits 0" '[ "$code" = 0 ]'
check "(a) key is APP-5" '[ "$(jq -r .key <<<"$out")" = APP-5 ]'
check "(a) url built from the facts" '[ "$(jq -r .url <<<"$out")" = https://acme.atlassian.net/browse/APP-5 ]'
check "(a) args allow tools" 'jq -e ".args | index(\"--allowed-tools\")" <<<"$out" >/dev/null'
check "(a) args allow git" 'jq -e ".args | index(\"Bash(git:*)\")" <<<"$out" >/dev/null'
check "(a) args allow the checks" 'jq -e ".args | index(\"Bash(npm test:*)\")" <<<"$out" >/dev/null'
check "(a) jiraServer" '[ "$(jq -r .jiraServer <<<"$out")" = atlassian ]'
check "(a) prompt hands off the wait" 'jq -r .prompt <<<"$out" | grep -q "An orchestrator watches the PR"'
check "(a) prompt asks for NEEDS-YOU" 'jq -r .prompt <<<"$out" | grep -q "NEEDS-YOU:"'
check "(a) prompt has no watcher" '! jq -r .prompt <<<"$out" | grep -q "watch-pr.sh"'
check "(a) prompt works in this worktree" 'jq -r .prompt <<<"$out" | grep -q "a fresh worktree made for this ticket"'
check "(a) --preview defaults to no" 'jq -r .prompt <<<"$out" | grep -q "Preview: no preview."'
check "(a) nothing on stderr asks a question" '! grep -q "?" "$tmp/err"'
check "(b) claude never ran" '[ ! -e "$marker" ]'

out=$(cd "$repo" && "$ticket" --yes --json --preview yes "https://acme.atlassian.net/browse/APP-6" </dev/null 2>/dev/null)
check "(d) --preview yes" 'jq -r .prompt <<<"$out" | grep -q "Preview: yes, build a preview."'
check "(d) key from a link" '[ "$(jq -r .key <<<"$out")" = APP-6 ]'

board=$tmp/board
make_repo "$board"
mkdir -p "$board/docs"
sed 's#`acme.atlassian.net`#`https://acme.atlassian.net/jira/software/projects/APP/boards/3/backlog`#' \
  "$repo/docs/ticket-workflow.md" > "$board/docs/ticket-workflow.md"
out=$(cd "$board" && "$ticket" --yes --json APP-10 </dev/null 2>/dev/null)
check "(h) a board URL as the site still gives the ticket link" \
  '[ "$(jq -r .url <<<"$out")" = https://acme.atlassian.net/browse/APP-10 ]'

# A worktree of a repo whose setup is uncommitted in the main checkout.
main=$tmp/main
make_repo "$main"
mkdir -p "$main/docs" "$main/.claude/skills/working-on-a-ticket"
cp "$repo/docs/ticket-workflow.md" "$main/docs/"
echo "# project copy" > "$main/.claude/skills/working-on-a-ticket/SKILL.md"
echo '| Local files | `config/local.yml` `../outside.yml` `/etc/hosts` |' >> "$main/docs/ticket-workflow.md"
mkdir -p "$main/config"; echo "secret: dev" > "$main/config/local.yml"; echo x > "$tmp/outside.yml"
git -C "$main" worktree add -q "$tmp/wt" -b APP-11 >/dev/null 2>&1
out=$(cd "$tmp/wt" && TICKET_SKILLS_HOME=$tmp/none2 "$ticket" --yes --json APP-11 </dev/null 2>/dev/null); code=$?
check "(i) worktree borrows the facts file" '[ -f "$tmp/wt/docs/ticket-workflow.md" ]'
check "(i) worktree borrows the project skill" 'grep -q "project copy" "$tmp/wt/.claude/skills/working-on-a-ticket/SKILL.md"'
check "(i) skills still missing elsewhere exit 3" '[ "$code" = 3 ]'
mkdir -p "$tmp/none2"; for s in writing-jira-tickets watching-pr-for-codex resolving-pr-review-comments planning-an-epic running-an-epic; do
  mkdir -p "$tmp/none2/$s"; echo x > "$tmp/none2/$s/SKILL.md"; done
out=$(cd "$tmp/wt" && TICKET_SKILLS_HOME=$tmp/none2 "$ticket" --yes --json APP-11 </dev/null 2>/dev/null); code=$?
check "(i) then it runs" '[ "$code" = 0 ] && [ "$(jq -r .key <<<"$out")" = APP-11 ]'
check "(i) borrowed files stay out of commits" '[ -z "$(git -C "$tmp/wt" status --porcelain)" ]'
check "(j) local files listed in the facts are copied in" 'grep -q "secret: dev" "$tmp/wt/config/local.yml"'
check "(j) paths leaving the repo are not copied" '[ ! -e "$tmp/wt/../outside.yml.copied" ] && ! grep -rq "copied ../outside" "$tmp/wt" && [ ! -e "$tmp/wt/etc/hosts" ]'
check "(j) the prompt asks for one plain command per call" 'jq -r .prompt <<<"$out" | grep -q "one plain command per shell call"'

# A worktree of a submodule: git lists the submodule's git dir as its main worktree, not its checkout.
umbrella=$tmp/umbrella
make_repo "$umbrella"
git -C "$umbrella" -c protocol.file.allow=always submodule add -q "$main" sub >/dev/null 2>&1
git -C "$umbrella" commit -qm sub >/dev/null 2>&1
mkdir -p "$umbrella/sub/docs" "$umbrella/sub/.claude/skills"
cp "$main/docs/ticket-workflow.md" "$umbrella/sub/docs/"
cp -R "$main/.claude/skills/working-on-a-ticket" "$umbrella/sub/.claude/skills/"
git -C "$umbrella/sub" worktree add -q "$tmp/subwt" -b APP-12 >/dev/null 2>&1
out=$(cd "$tmp/subwt" && TICKET_SKILLS_HOME=$tmp/none2 "$ticket" --yes --json APP-12 </dev/null 2>/dev/null); code=$?
check "(k) a submodule's worktree borrows the facts file from its checkout" '[ -f "$tmp/subwt/docs/ticket-workflow.md" ]'
check "(k) then it runs" '[ "$code" = 0 ] && [ "$(jq -r .key <<<"$out")" = APP-12 ]'

bare=$tmp/bare
make_repo "$bare"
out=$(cd "$bare" && "$ticket" --yes --json APP-7 </dev/null 2>/dev/null); code=$?
check "(c) unset-up repo exits 3" '[ "$code" = 3 ]'
check "(c) error names the facts file" 'jq -r .error <<<"$out" | grep -q "ticket-workflow.md"'
check "(c) no facts file written" '[ ! -e "$bare/docs/ticket-workflow.md" ]'

TICKET_SKILLS_HOME=$tmp/none out=$(cd "$repo" && TICKET_SKILLS_HOME=$tmp/none "$ticket" --yes --json APP-8 </dev/null 2>/dev/null); code=$?
check "(e) missing skills exit 3" '[ "$code" = 3 ]'
check "(e) error names a skill" 'jq -r .error <<<"$out" | grep -q "working-on-a-ticket"'

out=$(cd "$repo" && "$ticket" --yes --json --preview maybe APP-9 </dev/null 2>&1); code=$?
check "(f) bad --preview value exits 2" '[ "$code" = 2 ]'

check "(g) syntax" 'bash -n "$ticket"'
[ ! -e "$marker" ] || fail "claude ran at some point"

echo "$fails failure(s)"
[ "$fails" = 0 ]
