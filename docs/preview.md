# Branch previews

Tests and a model's review don't tell you whether a screen feels right. A preview does: every ticket's branch can
be opened at its own URL and tried by hand before the PR is merged.

This repo doesn't ship the preview scripts (they are tied to one server's Docker and proxy setup), but the design
is small enough to rebuild on any always-on machine.

## How it works

1. **A label asks for it.** Adding a `preview` label to a PR triggers a GitHub Actions workflow. Pushes rebuild the
   preview while the label is on; removing the label, or closing or merging the PR, takes it down.
2. **A self-hosted runner builds it.** The runner lives on the staging machine (an always-on machine at home is
   enough). It builds the branch into a container.
3. **The ticket key is the address.** The branch name carries the ticket key (`feature/APP-20-events`), so the
   preview is served at `https://app-20.example.com`. One ticket, one URL, no bookkeeping.
4. **A tunnel makes it reachable.** A reverse proxy on the machine routes each hostname to its container, and a
   Cloudflare Tunnel with a wildcard hostname exposes the proxy, so no ports are opened at home.
5. **The workflow comments the URL on the PR.** The agent reads that comment and puts the URL in the PR
   description. The agent never guesses the URL or claims a preview that hasn't been built.
6. **Old previews are pruned.** A nightly run removes previews whose PR is closed or that haven't been rebuilt in
   seven days, and there is a cap on how many run at once.

## Rules worth copying

- **The agent asks before building one.** Previews use shared staging data and your attention.
- **Previews talk to staging, never production.**
- **One build at a time.** Preview builds and staging deploys share a lock.
- **Push access is server access.** A self-hosted runner executes the workflow file from the PR's own branch, so
  anyone who can push a branch can run code on that machine. Keep the repo private or fork PR workflows disabled,
  and treat write access accordingly.
