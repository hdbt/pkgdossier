# A dossier over a small bundled package

Describes a dossier over `udfixture`, a tiny package shipped with
pkgdossier as two source tarballs (versions 1.0.0 and 1.1.0) with one
planted difference of each kind: a moved number, changed printed output,
a changed plot, a removed and an added element, a new and a fixed error,
a new and a gone warning, a changed warning class, a slower and a faster
step, and an unseeded step. Its scenarios are the baseline's vignette,
its help-page examples and a scenario file. Use it to try the stages and
the report without network access; like
[`dossier()`](https://hdbt.github.io/pkgdossier/reference/dossier.md),
it only describes, and nothing is installed until
[`prepare_versions()`](https://hdbt.github.io/pkgdossier/reference/prepare_versions.md).
[`example_comparison()`](https://hdbt.github.io/pkgdossier/reference/example_comparison.md)
is the comparison these stages make, stored, to read without installing
anything.

## Usage

``` r
example_dossier(work = file.path(tempdir(), "pkgdossier-example"), ...)
```

## Arguments

- work:

  Work folder; defaults to a folder in
  [`tempdir()`](https://rdrr.io/r/base/tempfile.html).

- ...:

  Further arguments to
  [`dossier()`](https://hdbt.github.io/pkgdossier/reference/dossier.md),
  such as `reps = 0` for a quick run.

## Value

An object of class `pkgdossier_dossier`.

## Examples

``` r
d <- example_dossier()
d
#> <pkgdossier dossier> udfixture
#>   base:      tarball /home/runner/work/_temp/Library/pkgdossier/extdata/udfixture_1.0.0.tar.gz
#>   candidate: tarball /home/runner/work/_temp/Library/pkgdossier/extdata/udfixture_1.1.0.tar.gz
#>   scenarios: baseline vignettes; baseline help-page examples; scenario file /home/runner/work/_temp/Library/pkgdossier/extdata/udfixture-scenarios.R
#>   runs:      abba, 3 timed repeats per timed step, seed 20261027 set per step
#>   capture:   width 80, 100 dpi, LANGUAGE en
#>   collect:   default caps; default skipped classes
#>   deps:      shared, from the current library paths
#>   work:      /tmp/RtmpejjBHM/pkgdossier-example
if (FALSE) { # \dontrun{
# installs both versions of udfixture into tempdir() and runs them
prepare_versions(d)
run_scenarios(d)
compare_runs(d)
} # }
```
