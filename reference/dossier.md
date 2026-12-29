# Describe an upgrade dossier

A dossier runs the code users learned from a released version (the
baseline) unchanged under that version and under a candidate, each
installed in its own library, and compares everything the code produces.
`dossier()` only describes the comparison; the stages do the work, each
usable alone and each caching its results in the work folder:

## Usage

``` r
dossier(
  pkg,
  base = cran_release(),
  candidate = local_path("."),
  scenarios = list(from_vignettes(), from_examples()),
  work = file.path(tempdir(), paste0("pkgdossier-", pkg)),
  reps = 3L,
  order = c("abba", "ab"),
  seed = 20261027L,
  reseed = c("step", "scenario"),
  language = "en",
  width = 80L,
  dpi = 100,
  caps = list(),
  skip_classes = default_skip_classes(),
  deps = deps_shared(),
  base_tag = NULL,
  repo = NULL
)
```

## Arguments

- pkg:

  Package name.

- base, candidate:

  Sources, see
  [sources](https://hdbt.github.io/pkgdossier/reference/sources.md): the
  release users have (baseline) and the version they would upgrade to
  (candidate). The candidate defaults to the package folder this is
  called from, `local_path(".")`; a folder's path is made absolute here,
  so a later [`setwd()`](https://rdrr.io/r/base/getwd.html) does not
  change which folder is meant.

- scenarios:

  A scenario source or a list of them:
  [`from_vignettes()`](https://hdbt.github.io/pkgdossier/reference/from_vignettes.md)
  (the baseline's vignettes),
  [`from_examples()`](https://hdbt.github.io/pkgdossier/reference/from_vignettes.md)
  (its help-page examples), both by default, and
  [`scenario_file()`](https://hdbt.github.io/pkgdossier/reference/from_vignettes.md).

- work:

  Work folder holding downloads, builds, libraries, runs and results.
  Defaults to a folder in
  [`tempdir()`](https://rdrr.io/r/base/tempfile.html). A work folder
  inside a
  [`local_path()`](https://hdbt.github.io/pkgdossier/reference/sources.md)
  candidate must be listed in its `.Rbuildignore`, or `R CMD build`
  would copy it into the build.

- reps:

  Timed repeats per timed step in each run. `0` times nothing beyond the
  captured run (a quick smoke run).

- order:

  `"abba"` runs base, candidate, candidate, base, so that drift in
  machine load hits both versions alike and each version runs twice
  (which is how unseeded steps are found). `"ab"` runs each version
  once.

- seed:

  Seed set at the start of every scenario and, with `reseed = "step"`,
  before every step.

- reseed:

  `"step"` sets the seed before every step, so a change in how many
  random numbers one step draws does not move the numbers of later
  steps: each difference stays where it arises. `"scenario"` sets it
  once per scenario, so a vignette that calls
  [`set.seed()`](https://rdrr.io/r/base/Random.html) in one chunk and
  draws in the next gives the numbers its readers saw. With `"step"`,
  timed repeats start from the seed the step's captured run started
  from. With `"scenario"`, timed steps are not repeated: the seed is
  only ever set with [`set.seed()`](https://rdrr.io/r/base/Random.html),
  so nothing could put the stream back where the captured run left it,
  and a repeat would move the numbers later steps draw. Their times come
  from the captured runs alone and are shown without a `slower` or
  `faster` label.

- language:

  Value of the `LANGUAGE` environment variable in the child processes,
  so that messages and warnings compare across locales. `NULL` leaves it
  alone.

- width:

  Console width (`options(width)`) in the child processes.

- dpi:

  Resolution of the PNG plots.

- caps:

  Caps for collecting values, any of `max_depth` (nesting depth for
  visible values, default 6), `assign_depth` (for objects that a step
  assigns and does not show, 3), `max_rows` (data-frame rows, 200),
  `max_length` (vector length, 200) and `max_cells` (cells of a matrix
  that is no column of a table, 400). The report says what a cap leaves
  out. The class and size of an object over one of the last three, and
  the columns that a table has, are compared all the same; what is
  nested deeper than the first two allow is not compared.

- skip_classes:

  Classes whose objects are not walked when collecting numbers and
  element names (heavy model fits, plots, environments); only their
  class, and the number of rows of a table, are compared. See
  [`default_skip_classes()`](https://hdbt.github.io/pkgdossier/reference/default_skip_classes.md).

- deps:

  Where the dependencies come from:
  [`deps_shared()`](https://hdbt.github.io/pkgdossier/reference/deps.md)
  (the current library paths, the default),
  [`deps_cran()`](https://hdbt.github.io/pkgdossier/reference/deps.md)
  (current CRAN versions, in the work folder) or
  [`deps_snapshot()`](https://hdbt.github.io/pkgdossier/reference/deps.md)
  (CRAN as on the baseline's release date). See
  [deps](https://hdbt.github.io/pkgdossier/reference/deps.md).

- base_tag:

  Optional: a git tag to check the baseline's `R/` folder against (line
  endings ignored), and to count the candidate's commits since.

- repo:

  The git repository holding `base_tag`. Defaults to the candidate's: a
  [`git_ref()`](https://hdbt.github.io/pkgdossier/reference/sources.md)'s
  repository, or the git work tree around a
  [`local_path()`](https://hdbt.github.io/pkgdossier/reference/sources.md)
  (for a package in a subfolder of its repository, that subfolder is
  compared). Set it for a tarball or CRAN candidate.

## Value

An object of class `pkgdossier_dossier`.

## Details

1.  [`prepare_versions()`](https://hdbt.github.io/pkgdossier/reference/prepare_versions.md)
    fetches, builds and installs both versions;

2.  [`run_scenarios()`](https://hdbt.github.io/pkgdossier/reference/run_scenarios.md)
    runs the scenarios under each version;

3.  [`compare_runs()`](https://hdbt.github.io/pkgdossier/reference/compare_runs.md)
    compares the runs and labels every difference;

4.  [`write_dossier_html()`](https://hdbt.github.io/pkgdossier/reference/write_dossier_html.md),
    [`write_dossier_json()`](https://hdbt.github.io/pkgdossier/reference/write_dossier_json.md)
    and
    [`write_dossier_md()`](https://hdbt.github.io/pkgdossier/reference/write_dossier_md.md)
    write the results.

[`run_dossier()`](https://hdbt.github.io/pkgdossier/reference/run_dossier.md)
calls them all. Everything that shapes the runs is set here, so
`print(d)` shows all of it and the stages take only how they run (time
limits, workers, whether to ask); the comparison's tolerances belong to
[`compare_runs()`](https://hdbt.github.io/pkgdossier/reference/compare_runs.md),
which is cheap to call again on stored runs.

## Examples

``` r
# describing a dossier reads and downloads nothing
dossier("MAIHDA",
  base = cran_version("0.2.1"),
  candidate = git_ref("path/to/MAIHDA", "main"),
  work = file.path(tempdir(), "dossier-0.3.0")
)
#> <pkgdossier dossier> MAIHDA
#>   base:      CRAN version 0.2.1
#>   candidate: git path/to/MAIHDA @ main
#>   scenarios: baseline vignettes; baseline help-page examples
#>   runs:      abba, 3 timed repeats per timed step, seed 20261027 set per step
#>   capture:   width 80, 100 dpi, LANGUAGE en
#>   collect:   default caps; default skipped classes
#>   deps:      shared, from the current library paths
#>   work:      /tmp/RtmpBRd7UV/dossier-0.3.0

# the whole pipeline, on the small package bundled for examples
if (FALSE) { # \dontrun{
# installs both versions of udfixture into tempdir() and runs them
d <- example_dossier()
prepare_versions(d)
run_scenarios(d)
cmp <- compare_runs(d)
cmp
write_dossier_html(cmp, dir = file.path(tempdir(), "dossier-page"))
} # }
```
