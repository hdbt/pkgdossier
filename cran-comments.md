## R CMD check results

0 errors | 0 warnings | 1 note

* This is a new submission.

## Test environments

* local Windows 11, R 4.5.1

## Comments

* There are no published references describing the methods of this package yet,
  so the Description field cites none.
* Every exported function and method that has its own help page documents its
  return value with `\value`. The print and format methods are registered S3
  methods without help pages of their own.
* No example uses `\dontrun{}`. Examples that only describe objects run
  unwrapped. Examples that build, install and run packages are in `\donttest{}`:
  they use two small source tarballs bundled in `inst/extdata` (about 1.5 KB each),
  install them into `tempdir()` and use no network. Later examples reuse the
  installations and runs of earlier ones, so the whole set takes about a minute
  under `R CMD check --as-cran` with `--run-donttest` on a local Windows machine.
* The vignette runs a dossier on the same bundled tarballs, installing them into
  `tempdir()` without network access; it builds in about 20 seconds on a local
  Windows machine.
* The tests use no network. They build and install two versions of a tiny fixture
  package shipped in `tests/testthat/fixtures/` from source into `tempdir()` and run
  them in sequential child R processes (one at a time, no parallelism). Timing
  expectations are asserted only when `NOT_CRAN` is set, because elapsed-time
  comparisons depend on machine load. The tests that use data.table and R6, both
  in Suggests, are skipped when those packages are not installed.
* The package writes only to the work folder the user names, which defaults to a
  folder in `tempdir()`. Downloads happen only in `prepare_versions()`, which states
  what it fetches and asks first in interactive sessions.
