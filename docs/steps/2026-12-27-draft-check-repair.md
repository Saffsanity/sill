**The "NOT CHECKED" line and the label run-checks work: draft.yml on a trigger GitHub starts (2026-12-27, branch `draft-check-repair` from main at 6c51dacea).**
Mends #748 (docs/steps/2026-12-26-ci-on-request.md), merged the same night. No setting is changed or needed.

- **What was wrong, from GitHub itself.** `draft.yml`'s one run (52077151843) ended in `startup_failure`, with GitHub's words
  on its page: "GitHub restricts `pull_request_target` on public repositories by default. To allow the event trigger,
  configure an Actions policy." In force since 2026-12-02. The repository has no such policy (`gh api …/actions/policies`: 0).
- **Now.** `on: pull_request`, the same jobs, each with the same permissions (`statuses: write`; the asking one also
  `actions: write`). Both jobs run only for a branch of this repository.
- **A fork's pull request gets no line** and the label does nothing there: GitHub gives its runs a token that only reads.
  Its page shows the skipped jobs, counted as passed. Nor does a draft in conflict with its base get one: GitHub
  starts no `pull_request` run for it, `ci.yml`'s neither.
- **Safety.** A job whose token may write still fetches and runs nothing of the pull request's (`repo-rules`). What
  changed: with `pull_request` the workflow FILE is the pull request's, merged with its base. Someone who can push a branch here
  could always write such a file; a fork cannot get a token that writes, whatever its file asks for.
- **The other way, not taken** (Noah's to choose): a policy under Settings › Actions › Policies that allows
  `pull_request_target` for `draft.yml` alone. It would reach forks and conflicts, and loosens GitHub's guard against a workflow
  that holds a writing token, and may use the repository's secrets, on a stranger's pull request.
- **With #737** (every push to main keeps its check): it merges after this without a conflict, and `repo-rules` passes
  on the result: `draft.yml`'s `concurrency` is untouched and never cancels, as #737's rule asks.
- **GitHub's pages:** https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target ,
  https://docs.github.com/en/actions/how-tos/administer/control-workflow-execution ,
  https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows ,
  https://docs.github.com/en/actions/concepts/security/github_token ,
  https://github.blog/changelog/2026-11-02-pull_request_target-blocked-by-default-december-2
