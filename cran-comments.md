## Resubmission

This is a resubmission. In response to the review of 0.1.0:

* **Examples for unexported function `run_scenarios()` in `estimate.Rd`.**
  pkgdossier has no `estimate.Rd`, and `run_scenarios()` is exported. The file came
  from the sources of `udfixture`, a tiny test package that the tests compare in two
  versions, which were shipped under `tests/testthat/fixtures/` with their own
  `NAMESPACE` and help page. Those sources are no longer in the built package: the
  tests unpack the same package from the two small tarballs in `inst/extdata`, so
  the only help pages in the tarball are pkgdossier's own. The examples of
  `run_scenarios()` and the other functions that install packages are now in
  `\dontrun{}` (see the last point).

* **Modifying the global environment.** The code that runs the compared package's
  scenarios (`inst/runner/runner.R`, run in a separate R process started with
  callr, never in the user's session) used to save and restore `.Random.seed`. It
  now sets the random-number state only with `set.seed()`, from the `seed` argument
  of `dossier()`, and never assigns, removes or restores `.Random.seed`. No
  function writes to the global environment.

* **`installed.packages()`.** All three calls are gone. The packages that come with
  R and the versions of a run's dependencies are read with `packageDescription()`
  from the DESCRIPTION files of the packages concerned only.

* **Installing packages in functions, examples, vignette.**
  - Functions: installing is what the package is for. It compares two versions of a
    package by installing each into its own library inside the work folder the user
    names (by default in `tempdir()`) and running code under each, so only
    `prepare_versions()` and `run_dossier()`, which calls it, install. Their help
    pages say so, they never install into the user's library or home filespace, and
    in interactive sessions `prepare_versions()` asks before downloading.
  - Examples: no example that is run installs anything. The examples that read a
    comparison use `example_comparison()`, a comparison of the bundled example
    package stored in `inst/extdata` (12 KB). The examples of
    `prepare_versions()`, `run_scenarios()`, `run_dossier()` and `compare_runs()`
    (which needs their results) are in `\dontrun{}`, because running them installs
    packages; `\donttest{}` is not used.
  - Vignette: it installs and runs nothing; it shows the `run_dossier()` call with
    `eval = FALSE` and reads `example_comparison()`.
  - Tests: every test that builds or installs a package is skipped on CRAN with
    `skip_on_cran()`; the tests that run on CRAN install nothing. So are the three
    tests that check how the runner treats code writing to the global environment,
    which they do in the test session (removing what they write); no test that runs
    on CRAN writes to the global environment.

## R CMD check results

0 errors | 0 warnings | 1 note

* This is a new submission.

## Test environments

* win-builder: R-release (4.6.2 ucrt) and R-devel (2026-12-12 r91071 ucrt),
  1 NOTE each (New submission)
* GitHub Actions (R CMD check --as-cran, Status: OK on all):
  - Ubuntu 26.04: R-devel (2026-12-12 r91071), R-release (4.6.2),
    R-oldrel-1 (4.5.3) and R 4.1.3
  - macOS (aarch64): R-release (4.6.2)
  - Windows: R-release (4.6.2 ucrt)
* local Windows 11, R 4.5.1

## Comments

* There are no published references describing the methods of this package yet,
  so the Description field cites none.
* Every exported function and method that has its own help page documents its
  return value with `\value`. The print and format methods are registered S3
  methods without help pages of their own.
* The package writes only to the work folder the user names, which defaults to a
  folder in `tempdir()`. Downloads happen only in `prepare_versions()`, which states
  what it fetches and asks first in interactive sessions.
