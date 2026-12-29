# Compare the runs and label every difference

Compares the baseline's and the candidate's runs step by step and gives
each difference one mechanical kind. The labels say what differs, not
whether it is intended: that judgement is left to the reader.

## Usage

``` r
compare_runs(
  d,
  tol = 1e-04,
  min_time = 0.03,
  min_ratio = 1.2,
  min_timings = 5L,
  plot_tol = 0,
  api = TRUE,
  accept = NULL,
  keep_metadata = FALSE
)
```

## Arguments

- d:

  A
  [`dossier()`](https://hdbt.github.io/pkgdossier/reference/dossier.md).

- tol:

  Relative tolerance for numbers. Numbers no more than 1e-10 apart count
  as equal whatever their relative change (floating-point noise around
  zero), as values and in printed lines, also with `tol = 0`.

- min_time, min_ratio:

  Timing rule: only steps whose median takes at least `min_time` seconds
  in one version are labelled, and only when the median ratio is at
  least `min_ratio` (or at most `1 / min_ratio`). The default floor of
  30 ms reflects the 10 ms resolution of the process timer on Windows.

- min_timings:

  Fewest timings per version for a `slower` or `faster` label. The rule
  asks that all of one version's timings lie beyond the other's; with
  two timings a side that happens by chance one time in three, with five
  a side one time in 126, with six (the default `reps = 3` in both runs
  of a version) one time in 462. Steps with fewer timings show their
  times without a label.

- plot_tol:

  Largest share of differing pixels (0 to 1) at which two images of the
  same size still count as the same plot, for anti-aliasing or font
  noise. Needs the png package; without it plots are compared by
  checksum only.

- api:

  Compare the exports and function signatures of the two versions.

- accept:

  Rules for differences already read and accepted: a CSV file written by
  [`accept_differences()`](https://hdbt.github.io/pkgdossier/reference/accept_differences.md)
  or a data frame with its columns. Accepted differences keep their
  rows, marked `accepted`, and are left out of the counts of
  [`print()`](https://rdrr.io/r/base/print.html),
  [`write_dossier_md()`](https://hdbt.github.io/pkgdossier/reference/write_dossier_md.md)
  and
  [`check_differences()`](https://hdbt.github.io/pkgdossier/reference/check_differences.md).

- keep_metadata:

  Keep differences in the package's own DESCRIPTION fields. By default,
  a value or element difference whose path ends in a field of the
  package's installed DESCRIPTION (`Version`, `Packaged`, `Built`, ...)
  and whose two sides are that field in the two versions is left out and
  counted: an example that prints
  [`sessionInfo()`](https://rdrr.io/r/utils/sessionInfo.html) or
  [`packageDescription()`](https://rdrr.io/r/utils/packageDescription.html)
  shows them, and they differ between any two versions. So is the
  package's own version as
  [`packageVersion()`](https://rdrr.io/r/utils/packageDescription.html)
  gives it, whatever its path. (Where a step prints them, the printed
  lines are changed output all the same.)

## Value

An object of class `pkgdossier_comparison`, with methods for
[`print()`](https://rdrr.io/r/base/print.html),
[`summary()`](https://rdrr.io/r/base/summary.html),
[`differences()`](https://hdbt.github.io/pkgdossier/reference/differences.md),
[`write_dossier_html()`](https://hdbt.github.io/pkgdossier/reference/write_dossier_html.md)
and
[`write_dossier_json()`](https://hdbt.github.io/pkgdossier/reference/write_dossier_json.md).
Its `$dossier` is `d`, so the stages can be called again from the
result: `compare_runs(cmp$dossier, tol = 1e-3)`.

## Details

|  |  |  |
|----|----|----|
| Kind | Rule | Severity |
| `unstable` | the two runs of one version disagree beyond `tol` (see "Determinism"); what disagrees is not compared | 0 |
| `error_new` | the step errors only under the candidate | 1 |
| `field_removed` | an element path (`x$a$b`, `x@slot` for an S4 slot or S7 property, a data-frame column) only in the baseline | 1 |
| `condition_class_changed` | an error or warning with the same message but a different class | 2 |
| `value_moved` | a number whose relative change exceeds `tol` and that moved by more than 1e-10, a number that became or stopped being `NA`, an infinite number that became finite or changed sign, a short string, date or time that changed, or an object whose class, size or names changed (see "Values") | 2 |
| `warning_new` | a warning message only the candidate gives | 2 |
| `output_changed` | the console transcript or the printed value differs (one row per stream), unless every changed line differs only in printed numbers within `tol` or no more than 1e-10 apart | 3 |
| `plot_changed` | the PNG files differ (checksum) or their number differs; with the png package, the share of differing pixels is reported, and images whose share is at most `plot_tol` are not labelled | 3 |
| `slower`, `faster` | for timed steps of `min_time` seconds or more with at least `min_timings` timings per version: the candidate's timings all lie above (below) the baseline's by more than 5 ms (half the Windows timer tick) and the median ratio is beyond `min_ratio` | 3 |
| `warning_gone` | a warning message only the baseline gives | 4 |
| `field_added` | an element path only in the candidate | 4 |
| `error_fixed` | the step errors only under the baseline | 4 |

With `api = TRUE`, the exports and function signatures of the two
versions are compared too, without running anything; these differences
are listed under the scenario `(namespace)`, with the function as the
step and the argument as the path:

|  |  |  |
|----|----|----|
| Kind | Rule | Severity |
| `export_removed` | an export of the baseline is gone (or is no longer a function) | 1 |
| `argument_removed` | an argument of an exported function is gone | 1 |
| `argument_new_required` | a new argument without a default, or an argument that lost its default | 1 |
| `arguments_reordered` | the arguments both versions have come in a different order | 2 |
| `default_changed` | an argument's default differs | 2 |
| `argument_added` | a new argument with a default | 4 |
| `export_added` | a new export | 4 |

**Coverage.** The comparison also records which exported functions the
scenarios use (directly or through the objects they produce), which they
do not, and which candidate NEWS bullets no step or API difference was
matched to: changes the dossier did not exercise.
[`print()`](https://rdrr.io/r/base/print.html), the report and the
Markdown summary show it.

A step that errors under both versions is a scenario problem rather than
a finding: it is reported with status `error_both` and compared no
further (apart from a change of the error's class), unless under only
one version R stopped in it, it timed out or pkgdossier could not
capture it, which is `error_new` (or `error_fixed`). A vignette chunk
run with `error = TRUE` runs on after an error, as knitr runs it, and
the errors it shows its readers are part of its console output
(`Error: ...`), compared with the rest; an error from a package that is
not installed stays an error. A step that errors under one version is
compared no further. Numbers that differ by less than `tol` are counted,
not listed: such differences come from optimisers and floating point,
not from a change in method.

**Values.** In steps that collect values (see
[`step()`](https://hdbt.github.io/pkgdossier/reference/step.md)),
numbers are compared as numbers, and strings of up to 120 characters,
factors, dates, months, times and package versions as text. Each object
is compared by its class, its size (the length of a vector or list, the
rows of a table, the dimensions of a matrix) and its names too, and
`detail` says which changed: a result that got shorter is one
`value_moved`, `length 5` to `length 3`, not one for each element it
lost. A column of a table that has several values in each row is
compared value by value as well: `x$m[b,sd]` is what the matrix `m` has
in the row `b` and its own column `sd`, `x$d$v[b]` is in the column `v`
of the table `d`, `x$l[[b]]` is an element of the list `l`, and
`x$p@day[b]` is in the slot `day` of `p`, a column of an S4 class. What
an S7 object that extends a vector, a list or a table has beside its
properties is `x@.data`, and what such an S4 object has beside its slots
is `x@.Data`.

The values that a step shows are compared by the expressions that show
them, so that one which only one version shows does not move the others.
Where a step shows several, they are called `#1`, `#2` and so on
(`#2$est[b]`). A single one is `(value)`, and what is in it is named
without that (`est[b]`), unless the step assigns an object that has the
name of one of its elements: then it is `#1` as well (`#1$est[b]`).

Elements and rows are matched by name where they have names, so their
order is not compared, and else by their place. The name of a row is its
text in the first column of text or factors in which no text comes twice
(`<NA>` for one that is missing), or in all such columns together; the
row names count, and are compared, only where a table has none of these.
Where the two versions' rows would get names of different columns, they
get those of the columns that both have by which more rows have the same
name and more of the other values are the same.

Names that changed are a difference of their own (`names`), and what has
them is compared all the same, under its name in the baseline, where as
many rows or elements are left without their name in one version as in
the other: those are taken for the same ones, in their order, if at
least half of what they hold is (what every row has, as a number of
cases, does not count). A term with a new label is found so, and another
term in its place is not compared with it. Where only one version has
names, rows and elements are matched by their places; names that are
numbers, as years, are names too. This holds for the rows of a table,
the elements of a vector and the rows and columns of a matrix, not for
the elements of a list or the columns of a table, which are
`field_removed` and `field_added`.

The text of a vector or table that got longer or shorter is matched in
order instead, so that an element put in at the start does not count as
a change of every other: only text that was replaced is reported beside
the new size, by its place in the baseline, and the report lists the
elements only one version has.

Whole numbers stored as integers or as doubles are the same, and so are
strings of more than 120 characters. Time differences, most of which say
how long something took, and complex and raw vectors are compared by
class and size only. Of an object of the `skip_classes` of
[`dossier()`](https://hdbt.github.io/pkgdossier/reference/dossier.md)
only the class is compared, and the number of rows if it is a table.
Attributes other than class, size and names are not compared. The report
says what the `caps` of
[`dossier()`](https://hdbt.github.io/pkgdossier/reference/dossier.md)
left out. The time or date of the run itself
([`Sys.time()`](https://rdrr.io/r/base/Sys.time.html),
[`Sys.Date()`](https://rdrr.io/r/base/Sys.time.html)) is no difference.

**Determinism.** With `order = "abba"` each version ran twice, and its
two runs of a step are first compared with each other, by the same
rules. What differs between them comes from the step (unseeded
randomness, a clock), not from the version, and is left out of the
comparison of the versions: the numbers and short strings, the objects
whose class, size or names differ, the element names, the warnings (also
when only their numbers differ, as in a convergence warning that names
its gradient), the condition classes, the images whose drawing differs
(when both versions draw as many images), the number of images, and the
lines of the console output and of the printed value that differ. The
step gets an `unstable` difference that says what was left out
(`detail`), and the rest of the step is compared as usual; a step whose
only difference is `unstable` has status `"unstable"`. A warning whose
numbers differ is still new, or gone, when both runs of one version give
it and neither run of the other does. When one run errors and the other
does not, one run does not run the step, or both error but in one R
stopped in it, it timed out or pkgdossier could not capture it, nothing
in the step is compared. With two runs per version, a number or short
string counts as moved only when it moved between every run of the
baseline and every run of the candidate, as `slower` and `faster` need
every timing beyond the other version's; in the same way, the console
output or the printed value has changed only when it changed both
between the first runs and between the second runs, beyond numbers
within `tol` (a changed line that each version prints alike in both of
its runs has changed between the second runs too, wherever their line
diff puts it).

Lines are left out by where they are and by how many lines of each form
(the line with its numbers masked) the runs print, not by their text.
Two lines of the same form that the comparison of the versions puts side
by side are left out when either sits where its version's two runs
differ. Of the other changed lines, a line comes and goes, and is left
out, when the line diff of its version's two runs finds no line of its
form for it in the other run. A line of the baseline and a line of the
candidate of the same form are left out together when one of them sits
where its version's runs differ (the line was printed elsewhere, or its
numbers moved), each line in one such pair at most. A line still left is
left out when the other version has a changed line of its form that
comes and goes, each such line taken once. Of the lines still left, as
many of each form are left out as the other version's other run prints
beyond the run they are compared with. The other lines are compared as
usual, each beside a line of the other version that is compared too, not
beside one left out, so a version that prints fewer lines of a form
whose numbers move (a timing line per chain, and fewer chains) has
`output_changed`.

Which lines of a changed output are named (`base`, `cand` and `lines` of
[`differences()`](https://hdbt.github.io/pkgdossier/reference/differences.md))
goes by what they say: two lines are the same when they differ only in
the width of blanks, in numbers within `tol`, or in a number that
differs from run to run, as a time does. Where the two runs of a version
print other lines, or print them in another order, a line is named only
as often as both of them print it beyond either run of the other
version. Where that leaves none, as when only the order has changed, the
changed lines not left out above are named.

**NEWS candidates.** The candidate's NEWS (`NEWS.md` or a plain-text
`NEWS`, at the top level or in `inst/`, or else `inst/NEWS.Rd` through
the news database R builds when installing it) is read from the sections
written after the baseline's version. For each step, the bullets that
name a function of the package the step uses are attached to the step
and to each of its differences (column `news`). A function is "used"
when its name appears in the step's code, when it is a method for the
class of the last value other than `NULL` that the step shows (so
`print.myclass()` for a printed `myclass` object), or when it produced
an object the step uses: `fit <- fit_model(d)` in one step makes
`summary(fit)` in a later step use `fit_model()` too, following
assignments through the scenario. An object assigned anew no longer
counts as made by what made its old value; one of which a part is
assigned (`fit$note <- f()`) does, and by what made the part. A bullet
"names" a function as `fn()`, `pkg::fn()`, `` `fn` ``, or, for names
with a dot or an underscore, the bare name. A difference whose step has
no such bullet gets `no_news = TRUE`, or `NA` when the candidate has no
NEWS file that could be read. A large release can have dozens of bullets
for a step, so each difference keeps at most three, those naming an
element of its path first (`converged` for `fit$diagnostics$converged`),
then those using a word that fits its kind (`plot` for `plot_changed`).
This finds candidates only; whether a bullet covers the change is for
the reader.

The comparison reads the stored runs and takes their order and repeats
from them. It stops when a version was prepared again after its runs
were made (its NEWS and provenance would no longer describe them), and
warns when the dossier's run settings differ from those the runs were
made with, or when another version of pkgdossier made them;
[`run_scenarios()`](https://hdbt.github.io/pkgdossier/reference/run_scenarios.md)
makes them again. Comparing is cheap: call it again with other
tolerances, without running anything. Timings are shown but no step is
labelled `slower` or `faster` when runs went at the same time, or when
some runs were reused from an earlier call while others were made anew
(after a fix, the baseline's runs are reused): ABBA's balance against
drift in machine load holds only within one call.
`run_scenarios(d, force = TRUE)` makes all runs together. A timed step
that was not repeated in some run (it changes in place an object later
steps use or assigns outside its own environment, what it changes could
not be checked, or a repeat failed or changed such an object; see
[`run_scenarios()`](https://hdbt.github.io/pkgdossier/reference/run_scenarios.md);
with the dossier's `reseed = "scenario"` no timed step is repeated, see
[`dossier()`](https://hdbt.github.io/pkgdossier/reference/dossier.md))
is timed by its captured runs under both versions, and is not labelled
either.

## Examples

``` r
if (FALSE) { # \dontrun{
# installs both versions of udfixture into tempdir() and runs them
d <- example_dossier()
prepare_versions(d, quiet = TRUE)
run_scenarios(d, quiet = TRUE)
cmp <- compare_runs(d)
} # }
# the comparison those calls make, stored in the package
cmp <- example_comparison()
cmp
#> <pkgdossier comparison> udfixture 1.0.0 -> 1.1.0
#> 3 scenario(s), 28 step(s) compared, 2 not run; abba runs, 3 timed repeats per timed step
#> Verdict: 4 severe changes (field_removed, error_new, argument_new_required, argument_removed); 19 other differences; 1 unstable step; 1 scenario problem.
#> 
#> Differences by kind (severity):
#>   unstable                  0     1 in 1 step(s)
#>   error_new                 1     1 in 1 step(s)
#>   field_removed             1     1 in 1 step(s)
#>   argument_removed          1     1 in 1 step(s)
#>   argument_new_required     1     1 in 1 step(s)
#>   condition_class_changed   2     2 in 2 step(s)
#>   value_moved               2     4 in 4 step(s), 3 distinct
#>   warning_new               2     1 in 1 step(s)
#>   default_changed           2     1 in 1 step(s)
#>   output_changed            3     3 in 3 step(s)
#>   plot_changed              3     1 in 1 step(s)
#>   slower                    3     1 in 1 step(s)
#>   faster                    3     1 in 1 step(s)
#>   warning_gone              4     1 in 1 step(s)
#>   field_added               4     1 in 1 step(s)
#>   error_fixed               4     1 in 1 step(s)
#>   argument_added            4     1 in 1 step(s)
#>   export_added              4     1 in 1 step(s)
#> 
#> NEWS candidates (3 bullet(s) in NEWS.md after 1.0.0): 18 of 24 difference(s) in steps no NEWS bullet names.
#> 
#> 2 difference(s) in udfixture's own DESCRIPTION fields (Version, Packaged, ...), as an example printing sessionInfo() shows them, are not listed.
#> 
#> Coverage: the scenarios use 17 of 18 exported functions. Not used: new_helper.
#> 
#> Scenario problems (error under both versions): api/err_class
#> 
#> Most severe (severity 0-2), identical changes once:
#>   unstable                 api/noisy : differs between runs -> differs between runs  [no NEWS]
#>   field_removed            api/result res$b  [no NEWS]
#>   error_new                api/check error: - -> `x` must be character
#>   argument_new_required    (namespace)/extend_result keep: - -> (required)  [no NEWS]
#>   argument_removed         (namespace)/warn_gone verbose: TRUE -> -  [no NEWS]
#>   value_moved              est$main (2 steps): 0.5 -> 0.6
#>   value_moved              ex_estimate/ex-02 (value): 0.5 -> 0.6
#>   warning_new              api/warn_new warning: - -> results may be unstable  [no NEWS]
#>   condition_class_changed  api/warn_class warning: simpleWarning/warning/condition -> slowWarning/warning/condition  [no NEWS]
#>   condition_class_changed  api/err_class error: simpleError/error/condition -> inputError/error/condition  [no NEWS]
#>   value_moved              api/label lab: alpha -> beta  [no NEWS]
#>   default_changed          (namespace)/report digits: 2 -> 3  [no NEWS]
summary(cmp)
#>       scenario        step             label      status
#> 1        intro       setup             setup        same
#> 2        intro    chunk-02           chunk 2        same
#> 3        intro    estimate          estimate     changed
#> 4        intro      report            report     changed
#> 5        intro        draw              draw     changed
#> 6        intro        data              data        same
#> 7        intro    expected          expected        same
#> 8  ex_estimate       ex-01 est <- estimate()     changed
#> 9  ex_estimate       ex-02          est$main     changed
#> 10 ex_estimate       ex-03  round(est$small)        same
#> 11         api      result            result     changed
#> 12         api    extended          extended     changed
#> 13         api       check             check   error_new
#> 14         api       fixed             fixed error_fixed
#> 15         api    warn_new          warn_new     changed
#> 16         api   warn_gone         warn_gone     changed
#> 17         api  warn_class        warn_class     changed
#> 18         api        slow              slow     changed
#> 19         api       quick             quick     changed
#> 20         api       noisy             noisy    unstable
#> 21         api   unchanged         unchanged        same
#> 22         api    progress          progress     changed
#> 23         api      digits            digits        same
#> 24         api   err_class         err_class  error_both
#> 25         api       label             label     changed
#> 26         api         tmp               tmp        same
#> 27         api     formula           formula        same
#> 28         api        meta              meta        same
#> 29       intro       later             later     not_run
#> 30       intro conditional       conditional     not_run
#>                          kinds n news base_s cand_s
#> 1                              0    0  0.000  0.000
#> 2                              0    0  0.000  0.000
#> 3                  value_moved 1    1  0.000  0.000
#> 4               output_changed 1    1  0.000  0.000
#> 5                 plot_changed 1    0  0.000  0.000
#> 6                              0    0  0.000  0.000
#> 7                              0    1  0.000  0.005
#> 8                  value_moved 1    1  0.010  0.000
#> 9  output_changed, value_moved 2    1  0.015  0.020
#> 10                             0    1  0.000  0.010
#> 11               field_removed 1    0  0.005  0.010
#> 12                 field_added 1    0  0.000  0.005
#> 13                   error_new 1    1  0.020  0.010
#> 14                 error_fixed 1    0  0.000  0.010
#> 15                 warning_new 1    0  0.010  0.000
#> 16                warning_gone 1    0  0.000  0.000
#> 17     condition_class_changed 1    0  0.005  0.000
#> 18                      slower 1    0  0.000  0.255
#> 19                      faster 1    0  0.260  0.000
#> 20                    unstable 1    0  0.005  0.005
#> 21                             0    0  0.010  0.010
#> 22              output_changed 1    0  0.000  0.010
#> 23                             0    0  0.005  0.010
#> 24     condition_class_changed 1    0  0.000  0.000
#> 25                 value_moved 1    0  0.000  0.005
#> 26                             0    0  0.000  0.005
#> 27                             0    1  0.010  0.005
#> 28                             0    0  0.010  0.010
#> 29                             0    0     NA     NA
#> 30                             0    0     NA     NA
differences(cmp, kind = "value_moved")
#>      scenario     step             label        kind severity     path  base
#> 1       intro estimate          estimate value_moved        2 est$main   0.5
#> 2 ex_estimate    ex-01 est <- estimate() value_moved        2 est$main   0.5
#> 3 ex_estimate    ex-02          est$main value_moved        2  (value)   0.5
#> 4         api    label             label value_moved        2      lab alpha
#>   cand rel_change detail lines
#> 1  0.6        0.2   <NA>    NA
#> 2  0.6        0.2   <NA>    NA
#> 3  0.6        0.2   <NA>    NA
#> 4 beta         NA   text    NA
#>                                                     news no_news accepted
#> 1 `estimate()` returns a main estimate of 0.6 (was 0.5).   FALSE    FALSE
#> 2 `estimate()` returns a main estimate of 0.6 (was 0.5).   FALSE    FALSE
#> 3 `estimate()` returns a main estimate of 0.6 (was 0.5).   FALSE    FALSE
#> 4                                                   <NA>    TRUE    FALSE
#>   accepted_reason
#> 1            <NA>
#> 2            <NA>
#> 3            <NA>
#> 4            <NA>
```
