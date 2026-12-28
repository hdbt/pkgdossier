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
  Columns of your own in it are kept.

- reason:

  Why these differences are accepted, kept with the rules.

## Value

`path`, invisibly.

## Details

A rule has the columns `kind`, `scenario`, `step`, `path`, `cand` and
`reason`, and a difference is accepted when it matches each of the first
five. `cand` is the candidate's side, so a number accepted at its new
value shows up again if it moves further. Where that side does not say
what changed, as for printed output or a warning that is gone, `cand` is
`<diff>` and the changed lines (the column `lines` of
[`differences()`](https://hdbt.github.io/pkgdossier/reference/differences.md),
which `x` should keep), and the difference shows up again when any of
them is another. In printed output, numeric values and fixed errors,
numbers within the `tol` of
[`compare_runs()`](https://hdbt.github.io/pkgdossier/reference/compare_runs.md)
are the same here too. A number that differs from run to run, as a time
does, is `<number>`, which stands for any (also where the package itself
prints `<number>`); so it is in the message of a new error or of a
warning. The order of lines that come in another one in each run, as
those of parallel workers do, is no part of a rule either.

The rule for a slower or faster step holds its time under both versions,
and accepts the step while the ratio of the two is about the same or
nearer to 1. The step is shown again once the ratio is further from 1 by
more than the factor `min_ratio` of
[`compare_runs()`](https://hdbt.github.io/pkgdossier/reference/compare_runs.md).
(Times below 10 ms, less than the timer on Windows can tell from 0,
count as 10 ms.)

What is random can also be the same in both runs of a version by chance,
as short times or the order of a few lines. It then counts as part of
the change, when the rule is written as well as later, and the
difference can show up again although nothing else has changed. Accept
it again then, or widen the rule by hand. (A time with its unit, as
`0.01 s`, counts as random all the same if it differs in another line
like it, unless it is far longer than there or each version shows
another one.)

Some rules say less than they could. One for printed output does not say
where in it the lines are, one for something new in a result, as a
field, a row or a number, not what its value is, and one for an object
over the size caps, for a list or a matrix without names, for an array
with more than two dimensions, or for one that was `NULL` or had numbers
before, only its class and size. One for a changed plot accepts every
later drawing, as only the number of images is part of it, one for an
unstable step whatever differs between its runs, one for a new error
whatever the step prints before it, and one for a fixed error what the
step then draws, or assigns and does not print.

Rules can also be written or widened by hand. An empty field or `*`
matches anything, and `*` and `?` work as wildcards inside a field
(`step = "fit_*"`), unless a difference has that very name, as one of
`%*%` does (delete the rule for such a name once its difference is gone,
as it then stands for others). They do not work behind `<diff>`: to
widen such a rule, replace the whole `cand`. For changed output, a
`cand` without `<diff>` has to match each of the changed lines, and an
empty one stands for lines that are gone. A row whose first five fields
are all empty is no rule.

Where a number differs from run to run, `<number>` or a wildcard has to
stand for the whole of it: `took * s`, not `took 0.* s`. Which numbers
do is not known where each version ran once (`order = "ab"` in
[`dossier()`](https://hdbt.github.io/pkgdossier/reference/dossier.md)):
put `<number>` in their place in the column `lines` of `x`, or in `cand`
where `lines` is `NA`, before the rule is written. One `<number>` is a
number with its sign, or a time of day with its seconds or its date:
`0,12` is `<number>,<number>`, and `00:12` is `<number>:<number>`. In a
rule written here, a hyphen or a point before the number and a point
behind it are part of it too, as in `job<number>` for `job-4821`; by
hand they can stay (`job-<number>`). Or put a text with `*` in the place
of each such number into `cand`.

The file is UTF-8 whatever the session's encoding, so that a rule
written on one computer accepts the same text on another. A carriage
return (progress bars print it) is written as `<U+000D>`, because
[`read.csv()`](https://rdrr.io/r/utils/read.table.html) reads it as a
newline. Pass the path to
[`compare_runs()`](https://hdbt.github.io/pkgdossier/reference/compare_runs.md),
not a table read from it:
[`read.csv()`](https://rdrr.io/r/utils/read.table.html) takes `NA` for a
missing value and `1.50` for a number, unless told otherwise.

## Examples

``` r
cmp <- example_comparison()
rules <- file.path(tempdir(), "accepted.csv")
accept_differences(differences(cmp, kind = "plot_changed"), rules,
                   reason = "points are red now, as NEWS says")
read.csv(rules, encoding = "UTF-8")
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
