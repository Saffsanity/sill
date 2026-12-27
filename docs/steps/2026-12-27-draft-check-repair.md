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
- **A second fault, found on this branch's own draft (#756).** A check started by the label or by hand is a
  `workflow_dispatch` run, and GitHub leaves it out of the pull request's own list: with #748's words ("Asked for", green)
  `gh pr checks` said passed while "Build and check" was still in line. So the status now waits until that check ends and
  carries its result ("Passed", "FAILED", or "NOT CHECKED: … stopped"): `ci.yml`'s jobs `asked` and `answered`.
- **Safety.** A job whose token may write still fetches and runs nothing of the pull request's (`repo-rules`). What
  changed: with `pull_request` the workflow FILE is the pull request's, merged with its base. Someone who can push a branch here
  could always write such a file; a fork cannot get a token that writes, whatever its file asks for.
- **The other way, not taken** (Noah's to choose): a policy under Settings › Actions › Policies that allows
  `pull_request_target` for `draft.yml` alone. It would reach forks and conflicts, and loosens GitHub's guard against a workflow
  that holds a writing token, and may use the repository's secrets, on a stranger's pull request.
- **With #737** (every push to main keeps its check): it merges after this without a conflict, and `repo-rules` passes
  on the result: `draft.yml`'s `concurrency` is untouched and never cancels, as #737's rule asks.
- **Seen on GitHub, on #756 while a draft.** Opened: "NOT CHECKED" on the commit after 10 seconds, no Mac taken. The label:
  `ci.yml` started on that commit 8 seconds later. The next push: "NOT CHECKED" again, the label still on. The label off
  and on: a new check, the older one cancelled, the status "Asked for: waiting…", pending. Before the merge main's old file
  also starts, and fails, at every push; that ends with the merge.
- **Checked here.** `repo-rules` 21 of 21; 25 of 25 faults put in by hand on a copy are caught; the answering script run with a
  stand-in for `gh` on each result; `actionlint` finds nothing new.
- **Not checked.** Marking a draft ready with this file (#748's own marking did start its check, 2026-12-27 07:45 UTC); a
  draft from a fork (from GitHub's documentation); a check that ends, passed or failed, writing its result.
- **GitHub's pages:** https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target ,
  https://docs.github.com/en/actions/how-tos/administer/control-workflow-execution ,
  https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows ,
  https://docs.github.com/en/actions/concepts/security/github_token ,
  https://github.blog/changelog/2026-11-02-pull_request_target-blocked-by-default-december-2
