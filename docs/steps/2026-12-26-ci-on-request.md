**A draft pull request gets its check only when somebody asks (2026-12-26, branch `ci-on-request` from main at 8ac07f8).**
Asked of Noah and built as a draft for his yes; a no closes it and nothing else changes. Why: about ninety drafts
pushed to all day, 1 h 47 a run, five Macs at a time, so the checks were twelve hours behind.

- **What it does.** `ci.yml`'s build is skipped on a draft. It runs when the draft is marked ready, when the label
  `run-checks` is put on it, or by hand on the branch. How to ask: docs/release-checklist.md, "A draft is checked only when asked".
- **Not green for nothing.** GitHub has no trigger that leaves drafts out, and it counts a skipped job as a success
  (its documentation says so). So `draft.yml` puts a commit status that waits, "Check asked for: NOT CHECKED", and asking
  ends it. A red job was the other way: it would read as a fault and mail a failure at every push.
- **Why a file of its own.** The label in `ci.yml`'s own trigger would let ANY label cancel a check that is going (one
  `concurrency` group a pull request), and mending that needs the lines `ci-newest-only` (#737) changes and
  holds. So the label starts `ci.yml` by hand from `draft.yml`, and `ci.yml`'s `concurrency` is untouched.
- **pull_request_target**, for a token that may write on forks' drafts as well. Safe while it runs nothing of theirs:
  no action, no checkout, event values as environment variables only; `repo-rules` holds it.
- **main's ruleset**, read with `gh api`: a pull request, 0 approvals, NO required check; force-push and deletion refused.
  So a merge never waited for the check and does not now.
- **With #737 and #738**: the lines each changes are apart; what was tried is under "Checked".
- **Checked.** `actionlint` (with shellcheck): nothing but the runner's name `xcode-27`, which it does not know, on main too.
  `repo-rules` 18 of 18, and its five new rules catch 15 of 15 faults put in by hand on a copy; `release-parts` passes.
  Test merges of the three branches in all six orders: no conflict, and `repo-rules` passes on the result.
- **Seen on GitHub**, on this branch's own draft (#748): its push skipped every job of `ci.yml` and took no Mac.
- **Not checked: the rest on GitHub.** `draft.yml` runs only from main, so not before the merge. To look at after it: a push
  to a draft shows the waiting status and takes no Mac; `gh workflow run` ends the wait; another label starts nothing.
- **Known.** A ready pull request gets skipped rows more (draft.yml's two jobs, ci.yml's `asked`). A label on a fork's draft
  cannot start the check. A stacked draft whose base lacks this is checked at every push, its status waiting all the same.
  Marked ready while an asked check still goes, the same commit is checked twice.
