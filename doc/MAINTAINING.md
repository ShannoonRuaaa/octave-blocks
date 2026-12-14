# Maintaining

How the maintainer handles the issues and pull requests that
[CONTRIBUTING.md](../CONTRIBUTING.md) invites, with the least effort. The
technical review checklist is in [REVIEW_GUIDE.md](REVIEW_GUIDE.md), and
the release steps are in [RELEASING.md](RELEASING.md).

## Triage

Once a week:

1. Label new issues `bug`, `enhancement`, `documentation`, `question` or
   `platform-report`, and add `needs-info` when a reproduction is missing.
   Close duplicates, and close out-of-scope requests with a link to "Out of
   scope" in [ROADMAP.md](ROADMAP.md).
2. For a feature you accept, write the acceptance criteria in the issue:
   the references (recorded traces, a closed form or an independent
   computation), the backends that must support it or reject it with an
   identified error, and the tests. Label small, well-specified items
   `good first issue` or `help wanted`.
3. Review ready pull requests oldest first
   (`is:pr is:open draft:false sort:created-asc`). Label items that have
   waited 30 days for their author `stale`, and close them 30 days later;
   they can be reopened.

## Labels

GitHub's default `bug`, `enhancement`, `documentation`, `question`,
`good first issue` and `help wanted` labels cover most items; the issue
templates apply `bug` and `enhancement`. Create the rest once with the
GitHub CLI (`--force` updates an existing label):

```sh
gh label create platform-report --color c5def5 --description "Results on an OS or Octave version" --force
gh label create needs-info --color fef2c0 --description "Waiting for the author" --force
gh label create needs-maintainer-gate --color 5319e7 --description "Needs the Windows gate or the Qt editor stage" --force
gh label create needs-simulink-trace --color 5319e7 --description "Needs a trace recorded in licensed MATLAB" --force
gh label create breaking --color b60205 --description "Cannot keep a 1.x promise; waits for the next major release" --force
gh label create stale --color cfd3d7 --description "No author activity for 30 days" --force
```

## Review a pull request

Work from cheap to expensive checks, and stop at the first blocking
problem.

1. **Scope.** Check for one logical change, formatting kept separate, and
   an agreed issue for larger work. Ask for a split before reading the
   code.
2. **CI.** Before approving a workflow run for a first-time contributor,
   check that the pull request does not change `.github/workflows/`. Read
   the summary of the `pull-request-notes` job.
3. **Contracts.** List the changed files (`gh pr diff N --name-only`) and
   look for `doc/API.md`, `INDEX`, `inst/Contents.m`, `DESCRIPTION`,
   `tests/fixtures/models/` and `tests/reference/`. Read those changes
   line by line against the 1.x promises in
   [RELEASING.md](RELEASING.md#stable-results). Reject hand-edited
   reference JSON and modified fixtures.
4. **Semantics.** Follow [REVIEW_GUIDE.md](REVIEW_GUIDE.md), and check the
   evidence stated in the pull request.
5. **Gates.** Run the stages that the pull request lists as not run, in a
   separate clone:

   ```powershell
   gh pr checkout N
   ./tests/Run-Tests.ps1 -Stages c-codegen,accelerator,editor
   ```

   The gate runs Octave code and compiles C from the pull request. Before
   running it, read the diff for file, process or network operations
   outside the package, such as `system`, `delete`, `unlink`, `rmdir`,
   `urlread`, `webread`, `pkg install` and `setenv`. Report the stage list,
   the commit and the result in a pull request comment. Record a gate in
   [VALIDATION.md](VALIDATION.md) only when it is evidence for a release.
6. **Traces.** For `needs-simulink-trace`, run the producer in licensed
   MATLAB, then commit the producer change and its JSON together, naming
   the MATLAB release.

## Merge

- Use a merge commit, as the history does, when every commit subject is an
  imperative sentence. Otherwise, squash and edit the subject into one.
  Never squash or rebase a release branch ([RELEASING.md](RELEASING.md)).
- When "Allow edits by maintainers" is enabled, push small fixes (a `NEWS`
  entry, catalog entries, wording) to the contributor's branch instead of
  asking for another round.
- Run the full gate before the next release, as described in
  [RELEASING.md](RELEASING.md).

## Replies

Save these as GitHub saved replies.

- **Needs information:** "Thanks. Could you add a script that reproduces
  this in a fresh Octave session, with the solver settings and the full
  error message, including its identifier?"
- **Issue first:** "Thanks for the work. A change of this size needs an
  agreed issue first (see 'Develop a change' in CONTRIBUTING.md). Could you
  open one that describes the behavior and how we would check it?"
- **Split:** "Could you move the formatting and renames into a separate
  pull request, so that the behavior change can be reviewed on its own?"
- **Breaking:** "This would change a 1.x promise, so it is labelled
  `breaking` and kept for the next major release. An opt-in option could
  land in 1.x."
- **Stale:** "Closing for inactivity. Feel free to reopen it when you
  return to it."
