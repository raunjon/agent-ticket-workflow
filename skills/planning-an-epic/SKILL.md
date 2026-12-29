---
name: planning-an-epic
description: Use when the user asks to plan, write, scope or create the next epic or phase in any project (e.g. "plan Phase 6", "create an epic for the next phase", "what should the next epic be?", "write the tickets for X") rather than to build one.
---

# Planning an epic

## Overview

Planning turns "what's next?" into a Jira epic whose children another session can run ticket by ticket with
`running-an-epic`, without coming back to ask what a ticket means. It ends when the epic and its tickets are in
Jira, the roadmap says so, and the decisions behind it are saved. **It never starts building.**

This skill holds nothing about any one project. Ids, issue types, the assignee and where the roadmap lives come
from the **Epic facts** section of the repo's `docs/ticket-workflow.md` (the section `running-an-epic` reads), including its
**Planning** entry (below).

**Core principle: ground every line in the code, not in memory.** "Where it stands" and each ticket's Scope come
from what you read in the repo this session (routes, models, settings, docs), never from what you recall of the
project. A ticket that asks for something that already exists, or names a file that isn't there, sends the
running session in the wrong direction.

## The Planning entry

Add one line to the Epic facts, next to the others:

```markdown
- **Planning:** issue types <Epic> and <Task>; assignee <accountId>; new tickets go to <transition id> <status>;
  roadmap: <file and section, e.g. README "Coming next">; designs: <folder, or "none">
```

Missing: work it out once (`getJiraProjectIssueTypesMetadata` gives the parent type, hierarchy level 1, which may be
called something other than Epic; an existing epic's children show the child type and assignee; the transitions are
in the **Jira** entry; look for a roadmap in the README and `docs/`, and write `none` if there isn't one), ask
the user only what you can't find, and add it in the roadmap PR (step 8).

## When the user says "don't ask" or "you decide"

Take your recommended option for each decision in steps 3–4, say in one line what you chose, and record it in the
plan memory (step 9) as "chosen by Claude because …", so the session that runs the epic doesn't ask again. A
question the code can't answer and that changes what the user gets (for example, who the first customer is) is
still asked, once.

## Steps

1. **Read where the project is going.** The roadmap section, the design doc if any, the last epic and its
   children (`parent = <last epic> ORDER BY key`; read one child's description for the house ticket format), and
   any memory about the project's next steps. Say in one line what the roadmap says comes next.
2. **Take stock in the code.** Read freshly fetched `origin/<base>` (`git fetch`, then `git show` or
   `git grep origin/<base>`), not whatever branch is checked out. For the area the next phase touches, list what
   exists and what is missing: grep routes, models, settings, CLI commands, docs. Also list open PRs
   (`gh pr list`) and open Jira tickets in the area, and leave out or link anything already in flight. Compare like with like (for an API phase, every
   dashboard action against every API route; for a UI phase, every API capability against the screens). Keep the
   file and line evidence for the tickets.
3. **Discuss before writing anything.** Show the user, briefly: what is done, what is missing, the candidate
   epics (the roadmap's next one, and anything the stock-take or the user raised), and your recommendation with
   the reason. When the user asks to "discuss first", stop here and wait.
4. **Ask the decisions that size the epic** in one `AskUserQuestion` (up to 4 questions): ones whose answer adds
   or removes tickets (e.g. one instance per customer or multi-tenant; what a usage record holds; what is in
   scope now or later). Recommend an option for each. Don't ask what the code or roadmap already settles.
5. **Write the epic**, in this shape:
   - **Goal:** one paragraph: what is true when it's done, and who uses it first.
   - **Where it stands:** what already exists and what is missing (from step 2).
   - **Tickets, in order:** numbered, one line each. `running-an-epic` takes the build order from this list.
   - **Rules for every child:** the cross-cutting rules every ticket must follow (from the Epic facts' Extra
     checks and Standing rules that apply, plus the epic's own, e.g. "same records as the UI path").
   - **Out of scope:** what was decided against or deferred, and where it goes instead.
6. **Write each child** with the last epic's section headings if it has them; else Goal, Scope, Done when,
   Depends on, Out of scope. Keep **Done when** and **Depends on** either way:
   - **One PR each.** A ticket a reviewer can read in one sitting. Split by area, not by layer.
   - **Order:** a ticket that others build on comes first (e.g. keys before usage by key); a closing ticket
     (parity check, docs, marking the roadmap done) comes last.
   - **Scope:** the exact routes, fields, files or screens, with the rules that bite (status codes, what is
     refused, what event is sent), grounded in step 2. Name existing functions to reuse.
   - **Done when:** the tests, as a list, including the project's Extra checks that apply (e.g. a two-thread
     test for a race). Each line is something a test can prove.
   - **Docs** are in scope of the ticket that changes them, not a later one.
7. **Create it in Jira:** the epic, then each child with `parent` set and the assignee from Planning; move every
   one to the status in Planning; add `Blocks` links for real dependencies only (`inwardIssue` blocks
   `outwardIssue`). Read one back to check it rendered.
8. **Update the roadmap** in a small docs PR: the new phase in its place, later phases renumbered, the status
   line if it names a count. The Epic facts' base branch and **Merge** rule win over `working-on-a-ticket` for this PR. Request review and start the watcher as `running-an-epic` does, and
   carry it to merge (or to "ready" when the user merges). Roadmap `none`: skip this step. If the PR can't be
   opened, say in the report that the roadmap still owes the change.
9. **Save the decisions** as a project memory named `<epic-key>-plan` (e.g. `app-83-plan`): the choices from
   step 4 with **Why** and **How to apply**, so the session that runs the epic doesn't re-open them. Add it to the
   memory index if you keep one.
10. **Report:** the epic link, the tickets in order with one line each, the dependencies, what was left out and
    why, and the roadmap PR. Then stop, unless the user's request also said to start or run the epic: then go
    straight on with `running-an-epic`, keeping the roadmap PR's watcher going alongside.

## Common mistakes

| Mistake | Instead |
|---|---|
| Writing "Where it stands" from memory | Read the code this session; cite what you found |
| Creating the epic before the user picked a direction | Discuss and ask first (steps 3–4) |
| Asking decisions one message at a time | One `AskUserQuestion` with every sizing decision |
| A ticket per layer (models, then API, then UI) | A ticket per area, each one PR end to end |
| "Docs" as a final ticket for everything | Each ticket documents what it changes; the last ticket checks and closes out |
| Hard-coding a project's issue types or assignee here | They go in that project's Planning entry |
| Starting the first ticket unasked | Stop and report, unless the request also said to start it |
| Taking stock from the checked-out branch | Read `origin/<base>`, plus open PRs and tickets |
| Leaving the decisions only in chat | Save them as the `<epic-key>-plan` memory |
