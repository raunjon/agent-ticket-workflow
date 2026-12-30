# Agent ticket workflow

Six Claude Code skills that take a piece of work from "ticket this" (or "plan the next phase") to reviewed pull
requests, with a person deciding what gets built and what gets merged.

I work alone with AI coding agents, often several at once. Jira is how I see what each one is doing, and small
tickets are how I keep each change small enough to read. These are the skills I use every day, with the details of
my own projects removed.

## The loop

```
 "ticket this"                  a ticket link                       you
      │                              │                               │
      ▼                              ▼                               ▼
 writing-jira-tickets ──▶ working-on-a-ticket ──▶ PR ──▶ review loop ──▶ read, try the preview, merge
 reads the code first,     dependency check,            watching-pr-for-codex
 one ticket per repo,      branch, build to scope,      resolving-pr-review-comments
 states scope and          checks, preview question,    (repeat until clean)
 out of scope, links       PR, ticket status
 blockers
```

| Skill | When it runs | What it's for |
|---|---|---|
| [`writing-jira-tickets`](skills/writing-jira-tickets/SKILL.md) | "create a ticket for…" | Tickets written from what the code does today, split by repo, with exact scope, out of scope and blocking links |
| [`working-on-a-ticket`](skills/working-on-a-ticket/SKILL.md) | you paste a ticket link | One ticket, one branch, one PR; stops if a dependency isn't merged; keeps the ticket status current |
| [`watching-pr-for-codex`](skills/watching-pr-for-codex/SKILL.md) | a PR is open | Listens for the review instead of polling by hand, and knows a clean review from a receipt |
| [`resolving-pr-review-comments`](skills/resolving-pr-review-comments/SKILL.md) | the review has findings | Judges each comment (fix, push back or defer), fixes with a test, replies per thread, asks for a fresh review |

## Epics

Two more skills work a level up, on a whole epic instead of one ticket.

| Skill | When it runs | What it's for |
|---|---|---|
| [`planning-an-epic`](skills/planning-an-epic/SKILL.md) | "plan the next phase" | Takes stock in the code, discusses the options, asks the decisions that size the epic in one go, then writes the epic and its one-PR tickets in Jira and updates the roadmap. Never starts building |
| [`running-an-epic`](skills/running-an-epic/SKILL.md) | "run APP-90" | Works the epic's tickets in order as a chain: build, self-review checklist, PR, wait on Codex with a watcher, fix every finding, then on to the next ticket. Asks once per epic, not per ticket |

Both read an **Epic facts** section in `docs/ticket-workflow.md` (base branch, Jira ids, verify commands, who merges,
and a growing list of extra checks), so nothing about one project lives in the skills.

## What the person still does

- Decides what gets ticketed, and answers when two readings of a request would produce different tickets.
- Says where to work and whether to build a preview.
- Tries the preview by hand for UI work. See [docs/preview.md](docs/preview.md).
- Reads every PR and merges it. No skill here merges anything, unless you tell `running-an-epic` it may (the
  **Merge** line in the Epic facts): then it merges only when Codex is clean on the head commit and CI is green.

## Why it's built this way

- **The ticket is the brief.** An agent given a ticket with scope and out of scope stays inside it; an agent given
  a sentence invents the rest.
- **Small tickets make small PRs,** and a small PR is one a person will really read.
- **A second model reviews first.** The author model's blind spots are not the reviewer's. The loop runs until the
  reviewer finds nothing in the PR's current commit, which often takes several rounds.
- **The reviewer can be wrong.** Each comment is checked against the code; mistaken ones get a reply with
  evidence, not a code change.
- **Status is a by-product.** The ticket moves to In Progress when the branch exists and to Testing when the PR
  opens, so the board is accurate without anyone updating it.

## Quick start: the `ticket` command

Put the command on your PATH once:

```bash
ln -s "$PWD/bin/ticket" ~/.local/bin/ticket   # run from this clone; any directory on your PATH works
```

Then, from anywhere inside a project:

```bash
ticket https://yourteam.atlassian.net/browse/APP-12   # or just: ticket APP-12, or: ticket (it asks for the link)
```

The first time in a project it installs the skills (for that project, or for every project) and writes
`docs/ticket-workflow.md` from a few questions, guessing the base branch and the checks from the repo. Then it
asks the ticket's own questions (same checkout or worktree, build a preview?) and starts Claude Code **in the
background** with the ticket, where `working-on-a-ticket` takes over: branch, build, PR, review loop. It prints a
log path to `tail -f` and shows a notification when Claude finishes.

In the background Claude can't ask for permission, so `ticket` allows only what the workflow needs: file edits,
`git`, `gh`, the PR watcher, your Jira MCP server, and the checks and extra commands listed in
`docs/ticket-workflow.md`. Anything else is refused, and Claude says so in the log. Sign in to your Jira MCP server
once in that project first (`claude`, then `/mcp`): a background run can't sign in.

- `ticket --here APP-12` runs Claude in your terminal instead, with the same allowed tools, so it can ask you.
- `ticket --setup-only` sets a project up without starting a ticket.
- `ticket --print APP-12` shows the command it would run.

## Install by hand

1. Copy the folders under `skills/` into your repo's `.claude/skills/` (or `~/.claude/skills/` to use them
   everywhere).
2. Copy [`templates/ticket-workflow.md`](templates/ticket-workflow.md) to `docs/ticket-workflow.md` in your repo
   and fill in your Jira site, project key, base branch, branch format and checks.
3. Optionally copy [`templates/pull_request_template.md`](templates/pull_request_template.md) to `.github/`.

You need:

- Claude Code with an Atlassian (Jira) connector.
- The `gh` CLI signed in, plus `jq`.
- The Codex GitHub connector (code review) enabled on the repo, if you want
  the second-model review. Without it, the first two skills still work and you review the PR yourself.

`running-an-epic` uses its own small watcher, `scripts/watch-codex.sh`, which waits for Codex's review of the head
commit and then for CI. `watch-pr.sh` has its own tests: `bash skills/watching-pr-for-codex/watch-pr_test.sh` (fixtures and a fake `gh`,
no network).

## Adapting it

The skills name Jira and Codex because that is what I use. The shape carries over to Linear or GitHub Issues, and
to any reviewer that comments on PRs: keep the ticket shape, the dependency check, the per-thread replies and the
"not done until the review is clean" rule, and swap the tool calls.

## Licence

[MIT](LICENSE)
