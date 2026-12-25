# Accept known differences

Once a difference has been read and found intended (a fixed bug, a new
default that NEWS announces), it can be accepted, so that later
comparisons, the pull-request summary and
[`check_differences()`](https://hdbt.github.io/pkgdossier/reference/check_differences.md)
report only differences nobody has looked at yet. `accept_differences()`
appends rows of
[`differences()`](https://hdbt.github.io/pkgdossier/reference/differences.md)
to a CSV file of rules; pass that file to
[`compare_runs()`](https://hdbt.github.io/pkgdossier/reference/compare_runs.md)
(or
[`run_dossier()`](https://hdbt.github.io/pkgdossier/reference/run_dossier.md))
as `accept`.

## Usage

``` r
accept_differences(x, path, reason = NA_character_)
```

## Arguments

- x:

  A data frame of differences to accept, from
  [`differences()`](https://hdbt.github.io/pkgdossier/reference/differences.md).

- path:

  The CSV file of rules; created if needed, appended to otherwise.

- reason:

  Why these differences are accepted, kept with the rules.

## Value

`path`, invisibly.

## Details

A rule has the columns `kind`, `scenario`, `step`, `path`, `cand` and
`reason`. A difference is accepted when it matches every one of the
first five; an empty field or `*` matches anything, and `*` and `?` work
as wildcards inside a field (`step = "fit_*"`), also when they come from
the accepted text. The candidate's side (`cand`) is part of the rule, so
a number accepted at its new value shows up again if it moves further;
set it to `*` to accept any value. In the file, a carriage return
(progress bars print it) is written as `<U+000D>`, because
[`read.csv()`](https://rdrr.io/r/utils/read.table.html) reads it as a
newline.

## Examples

``` r
cmp <- example_comparison()
rules <- file.path(tempdir(), "accepted.csv")
accept_differences(differences(cmp, kind = "plot_changed"), rules,
                   reason = "points are red now, as NEWS says")
read.csv(rules)
#>           kind scenario step path       cand                           reason
#> 1 plot_changed    intro draw plot 1 image(s) points are red now, as NEWS says
if (FALSE) { # \dontrun{
# comparing again marks them; the runs it reads are made by prepare_versions()
# and run_scenarios(), which install both versions of udfixture into tempdir()
d <- cmp$dossier
prepare_versions(d)
run_scenarios(d)
cmp <- compare_runs(d, accept = rules)
differences(cmp, accepted = TRUE)
} # }
unlink(rules)
```
