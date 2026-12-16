# Ticket workflow

Copy this file to `docs/ticket-workflow.md` in your repo and fill in the values. The skills read it for every
project fact, so nothing about your setup has to live in the skills themselves.

| Fact | Value |
|---|---|
| Jira site | `yourteam.atlassian.net` |
| Project key | `APP` |
| New tickets are | Task, parented to epic `APP-1`, assigned to me |
| Base branch | `main` |
| Branch format | `<prefix>/APP-<number>-<short-kebab-summary>`, prefixes `feature/ fix/ chore/ refactor/ test/` |
| Ask about a worktree first | yes |
| Checks before a PR | `npm test`, `npm run typecheck`, `npm run lint`, `npm run build`; `npm run e2e` when routes or pages changed |
| "PR open" status | Testing |
| Done means | merged and deployed |
| Reviewer | Codex (`@codex review` comment), then me |
| Previews | `preview` label on the PR builds `https://app-<number>.example.com`; see the PR comment for the URL |

## Steps

Follow the `working-on-a-ticket` skill. Notes specific to this repo go here, for example how to set up a new
worktree (`npm install`, copy the git-ignored env file) or which account `gh` must run as.
