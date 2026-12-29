# Changelog

## pkgdossier (development version)

- The GitHub Actions workflow template no longer stops when it runs the
  dossier. It did so for every package, with an error like “holds the
  package foo, not foo”: [`read.dcf()`](https://rdrr.io/r/base/dcf.html)
  gives the package’s name a name of its own, which
  [`run_dossier()`](https://hdbt.github.io/pkgdossier/reference/run_dossier.md)
  took for a difference.
  [`dossier()`](https://hdbt.github.io/pkgdossier/reference/dossier.md)
  now drops it, so copies of the older template work too, once they
  install this version.

- A rule that
  [`accept_differences()`](https://hdbt.github.io/pkgdossier/reference/accept_differences.md)
  writes no longer accepts later changes that nobody has read. Where the
  candidate’s side does not say what changed, it accepted too much: the
  rule for a line of output that is gone accepted any later change of
  that output, the one for a changed line whatever changed below it, and
  the one for a warning that is gone, or for an error that is fixed, any
  other in the same step, so a wrong result could go unnoticed. The rule
  now holds every changed line, as a small diff, which
  [`differences()`](https://hdbt.github.io/pkgdossier/reference/differences.md)
  has as well, in the new column `lines`; every name that an object has
  gained or lost; and every text without a name that a text vector or a
  column of a table has gained or lost. Of a list or a matrix without
  names, of an array with more than two dimensions, of what was `NULL`
  or numbers before, and of an object over the size caps, it holds only
  the class and size. The rule for a changed plot still accepts every
  later drawing.

- Numbers in the rule for printed output, a numeric value or a fixed
  error are compared as
  [`compare_runs()`](https://hdbt.github.io/pkgdossier/reference/compare_runs.md)
  compares them: within `tol` they are the same, so that the rule fits
  what another computer prints. A number that differs from run to run,
  as a time does, is no part of a rule, but the others in its line are.
  Where each version ran once (`order = "ab"`), which numbers do is not
  known: put `<number>` in their place in the column `lines` of
  [`differences()`](https://hdbt.github.io/pkgdossier/reference/differences.md),
  or in `cand` where `lines` is `NA`, before
  [`accept_differences()`](https://hdbt.github.io/pkgdossier/reference/accept_differences.md)
  writes the rule. (In the file, `<number>` works behind `<diff>` as
  well; a wildcard does not: to use one, replace the whole `cand`.)
  Moved numbers are shown and accepted with more than seven digits when
  `tol` is below 1e-6, and with a decimal point whatever
  `options(OutDec = )` is.

- The rule for a slower or faster step holds by what factor its time
  changed, and accepts the step until that factor has grown by more than
  `min_ratio`. It held the time itself, which is another one in every
  run, so the step was shown again. Accept such steps once more, and
  delete their old rules.

- A warning that both runs of one version give and neither run of the
  other is reported as new or gone (`warning_new`, `warning_gone`) also
  when a number in it differs from run to run, such as a time, and also
  when another of its numbers changed:
  `3 of 100 fits failed after 0.12 s` is gone, and
  `90 of 100 fits failed after 0.11 s` is new. Both were counted in the
  `unstable` row only.

- An accepted unstable step is shown again when a run of the candidate
  starts to fail, as nothing in the step is compared then.

- Of changed output,
  [`differences()`](https://hdbt.github.io/pkgdossier/reference/differences.md)
  now names the lines that did change: `base` and `cand` are the first
  of them, and `detail` counts them. The change that matters could be
  hidden before, by a last digit that moved within `tol` in a line
  above, or by a number that differs from run to run (`[1] 0.51`) next
  to a new one that does not (`[1] 4`).

- A number with a decimal comma is a difference also where only its
  sign, its exponent or the zeros after the comma changed. Such a number
  is compared as two, the one before the comma and the one after it, so
  `p = 0,05` that is `p = 0,5` now, `-0,35` that is `0,35`, or `2,0e-08`
  that is `2,0e-03`, was none.

- The rules in an existing file are read more strictly as well: one for
  output has to match each changed line, so differences whose rule said
  too little are shown once more. So are unstable steps that were
  accepted while a run of either version failed, new errors where a rule
  by hand has a wildcard for only a part of a number that differs from
  run to run (`0.* s`: write `* s`) and, with `tol` below 1e-6, moved
  numbers. Some old rules do not say what was read, and still accept too
  much: one with an empty `cand` accepts any lines of output that are
  gone, or any text in place of one that became empty; one with an empty
  `path`, as a column without a name gave it, accepts any column; one
  for a warning that is gone or an error that is fixed holds `*` and
  accepts any; one for the changed class of a warning or an error
  accepts the same change of another; and one for a text with a `*` or
  `?` in it takes that for a wildcard. Delete them and accept their
  differences again. Files with new rules need this version wherever
  they are used, as an earlier one does not know the small diffs.

- `check_differences(no_news = TRUE)`, the check of the GitHub Actions
  workflow template, no longer passes when the candidate has no NEWS
  file that could be read. Whether a bullet names a difference is then
  unknown (`no_news` is `NA`), and `differences(no_news = TRUE)` dropped
  such rows, so the check returned `TRUE` even with new errors. It now
  keeps them, and the error says that there is no NEWS file. Packages
  without one that use the workflow may see the check fail for the first
  time.

- The workflow template’s comment no longer shows the results of an
  earlier push as if they were the last one’s. When the dossier fails,
  the comment says that there are no results for the commit and links to
  the log; it used to stay as it was. A new push stops the run of the
  one before it, which could end later and post its older results, and
  the comment’s heading names the commit the results are for.
  Repositories that copied the template should copy it again, with
  `overwrite = TRUE` in
  [`file.copy()`](https://rdrr.io/r/base/files.html), which otherwise
  keeps the old file.

- What a package prints or writes in its NEWS no longer acts in that
  comment. An `@name` in an error or a changed value, or in a NEWS
  bullet that thanks a contributor, notified that person; `#12`, or the
  address of an issue, left a reference on the issue; and HTML such as
  `<details>` could hide what followed it.
  [`write_dossier_md()`](https://hdbt.github.io/pkgdossier/reference/write_dossier_md.md)
  now writes values, paths and function names as code, and so each word
  of a NEWS bullet or a message that GitHub would act on; links in the
  bullets of a `NEWS.md` are replaced by their text. The name of an
  operator with a `|` in it, such as `%|%`, no longer breaks the table.

- A difference in very long text no longer stops
  [`run_dossier()`](https://hdbt.github.io/pkgdossier/reference/run_dossier.md)
  and [`print()`](https://rdrr.io/r/base/print.html) with “variable
  names are limited to 10000 bytes”. A progress bar that only one of the
  versions shows could be enough, as all its states are one line.

- Differences in progress bars and in very long text can now be
  accepted. The rule that
  [`accept_differences()`](https://hdbt.github.io/pkgdossier/reference/accept_differences.md)
  wrote for text with a carriage return never matched, because
  [`read.csv()`](https://rdrr.io/r/utils/read.table.html) reads that
  character as a newline; it is now written as `<U+000D>`. If such a
  difference is still shown, accept it once more and delete its old
  rule. A rule for text of more than some 2,500 characters, such as a
  long error message, stopped the next comparison with “invalid regular
  expression”. A `?` in a rule stands for one character on Windows too,
  where an emoji took two.

- The file of rules that
  [`accept_differences()`](https://hdbt.github.io/pkgdossier/reference/accept_differences.md)
  writes is UTF-8 in every session. A session in another encoding, such
  as R 4.1 on Windows, wrote another letter for one it lacks (`limit 8`
  for `limit ∞`), so the rule accepted the wrong text, and other
  computers could not read the file. Delete such a rule and accept its
  difference once more.

- A slip in the file of rules no longer accepts every difference, as a
  row of empty cells did, which spreadsheet programs can leave behind,
  or a comma too many. Empty rows are left out now. A rule with too many
  fields, a quote that is not closed, or a file in UTF-16 is an error
  that names the file, before anything is installed or run. An emptied
  file holds no rules; it used to be an error. Columns that you have
  added to the file are kept when
  [`accept_differences()`](https://hdbt.github.io/pkgdossier/reference/accept_differences.md)
  adds rules to it.

- Text of any encoding in a step’s result no longer stops
  [`compare_runs()`](https://hdbt.github.io/pkgdossier/reference/compare_runs.md),
  [`print()`](https://rdrr.io/r/base/print.html) and the reports, once
  [`run_scenarios()`](https://hdbt.github.io/pkgdossier/reference/run_scenarios.md)
  has made the runs anew. It could be a warning or an error whose
  message R marks as “bytes”, or a name of an element, a column or a
  row, or a class, that is not valid UTF-8. Nor does a data frame with a
  column named `NA`, as a cross table that counts missing values has
  one. Of two columns of a data frame with the same name, each is
  compared; the first was read twice. A text column that has no name
  names the rows, which were all called `NA`, like any other, and one
  with the name `sep` no longer fails the step.

- A step that assigns a name anew is no longer matched to the NEWS
  bullets of the functions that made the name’s old value: after
  `x <- f()`, the step `x <- g()` was said to use `f()` as well, so a
  bullet about `f()` cleared `no_news` for a new error in `g()`, and the
  check above passed. Assignments inside a call, as in
  `suppressWarnings(x <- g())`, are followed too, and so are those to a
  part of an object: after `x$fit <- f()`, a step that uses `x` uses
  `f()`.

- Steps that collect values now find changes they used to miss unless
  the value was also printed. `value_moved` reports an object whose
  class, size or names changed (a vector that got shorter, a table with
  fewer rows, a number that became a vector or `NULL`), and changed
  text, factors, dates and times in vectors and data-frame columns; only
  single strings were compared before. A changed class or size is found
  for objects over the size caps and of the classes in `skip_classes`
  too. The text of a vector or table that got longer or shorter is
  matched in order, so an element put in at the start is one difference,
  not one for every element after it. The first number of a vector is
  compared also when it is the only one in one version. S7 properties
  are reported as `field_removed` and `field_added`, as S4 slots are.
  [`?compare_runs`](https://hdbt.github.io/pkgdossier/reference/compare_runs.md)
  says how values are compared, under “Values”. A rule that names a
  value does not accept the differences newly found, so
  `check_differences(max_severity = 2)` may report them. Look through
  the rules with `*` or nothing in their `path` or `cand`, which can
  accept them unread. The runner changed, so the first
  [`run_scenarios()`](https://hdbt.github.io/pkgdossier/reference/run_scenarios.md)
  after upgrading makes every run again.

- The columns of a table that have several values in a row are compared
  value by value. Of a matrix, as
  [`aggregate()`](https://rdrr.io/r/stats/aggregate.html) can make one,
  or a survival object only the first column was, and of a list (nested
  tables, the geometry of sf), a data frame or a date-time of the class
  `POSIXlt` nothing was, and nothing said so. Of a column of an S4
  class, such as a period of lubridate, each slot is compared; before,
  only the numbers it can be converted to were (the seconds of a
  period), and nothing of one that is no vector. Values in a matrix
  column and in an S4 column are called `x$m[a,1]` and `x$p@day[a]` now,
  no longer `x$m[a]` and `x$p[a]`, and a column without a name is
  `x$(no name)`: accept differences in them again.

- Some values that no difference was reported for are compared now, in
  tables and elsewhere: package versions, records of vctrs and wk,
  vectors of vctrs that have no conversion to text, what an S7 object
  that extends a vector, a list or a table has beside its properties,
  the properties of one that extends a function, and a property that is
  `NULL` in one version. Months and quarters of zoo, clock times of
  data.table and matrices of dates are compared as text, as dates are.
  Months, quarters and dates in a matrix were not compared, and a clock
  time was the same as one a second later within `tol`.

- An S4 object that extends a data frame, a list or a vector is compared
  by the names of its rows and elements (`x@.Data$n[b]`). They were
  matched by their places, so that another order was a difference, and
  another name was none. What an object holds that extends another class
  of S3, as a date, is compared as well, and so are the slots of one
  that extends a function.

- The rows of a table, the elements of a vector and the rows and columns
  of a matrix are compared also where their names have changed, as those
  of a term with a new label (`(Intercept)` that is `Intercept`), or
  where only one version has names. The changed names were reported, but
  not that a number in such a row had moved with them. They are called
  by their names in the baseline (`x$est[(Intercept)]`). What has
  another name and mostly other values, too, is still not compared: it
  is another row.

- The rows of a table that takes several columns of text to tell its
  rows apart are matched where one of these columns has changed or is
  new, such as one of stars or of intervals. None of the rows, or only
  those with the same stars, were compared then. They are called by the
  columns that both versions have (`x$est[a|v]`), without the changed
  one: accept differences in them again.

- A method that a scenario defines, as `print.myclass()`, is found when
  a step shows an object of the class and when a package’s function
  calls the generic, as `lapply(shapes, area)` does. It was not, so that
  steps printed something else than in the vignette, or failed. (Such
  methods are in the global environment while a step runs now.) Objects
  that one scenario put there itself, with `<<-`,
  [`source()`](https://rdrr.io/r/base/source.html) or
  [`data()`](https://rdrr.io/r/utils/data.html), were seen by the next:
  they are removed.

- What a [`print()`](https://rdrr.io/r/base/print.html) method shows
  that returns its value visibly is recorded once, not twice.

- The rows of a table are matched by their text also where one text is
  missing, as in a count of a column that has missing values. They were
  matched by their places, so that another order of the rows was a
  difference in each of them.

- A step that assigns a part of an object, as `d$fit <- fit` and
  `names(d) <- new` do, has the object compared, as one that assigns the
  whole of it has.

- What has the path of a file for its name, as
  [`sapply()`](https://rdrr.io/r/base/lapply.html) calls what it has
  read from files, is compared also where the file is in the package’s
  library or in a temporary folder, which have other paths under the
  other version. It was said to be removed and added, or was not
  compared. So is a path of more than 120 characters that has fewer
  without the folder. The second temporary file that gives an object its
  names is `<tempfile>#2` in them. A day in such a file’s name
  (`report_20240101_1a2b3c4d.csv`) no longer makes the step unstable.

- Thousands of differences, as nested tables can have, are compared,
  printed and checked against accepted ones several times as fast.

- A column that a table gained or lost is reported for every table that
  is compared: also for one in a list whose elements have no names, or
  further down than three levels, and also when another column has the
  same name, or none has one.
  [`print()`](https://rdrr.io/r/base/print.html) and the summaries name
  the columns that a table a step shows has lost or gained, or in which
  the same number changed, where they gave `*` for several. The NEWS
  bullets that name such a column come first among those of the
  difference, as they do for an object that the step assigns.

- The values that a step shows are compared by the expressions that show
  them. They were compared by their order, so that those after a `NULL`,
  or after a value that a function now returns invisibly, were compared
  with the wrong ones, and all their elements were said to be removed
  and added. So were those of a value that equals an object which the
  step assigns, in one version only. A rule for such a value (`#2`, say,
  in `path`) can fit another one now: accept its difference again.

- A step whose value is an argument without a default, such as
  `quote(expr = )` or `formals(f)$x`, is recorded like any other. So is
  one whose value is the definition of an S4 class (`getClass()`), or an
  S4 object from a file whose class has got more slots since, and one
  that stops in a function that calls itself without end. They were
  reported as steps that pkgdossier could not capture, and the last not
  at all with an evaluate older than 1.0.0, which
  [`deps_snapshot()`](https://hdbt.github.io/pkgdossier/reference/deps.md)
  can install.

- What is nested deeper than values are compared (six levels in a value
  that is shown, three in one that is only assigned) is counted where
  the report names the values that were not compared, as those over a
  size cap are.

- An object that is of a class in `skip_classes`, or an environment, in
  one version only, such as a data frame that became a data.table, is
  reported with its class. Its elements, which are not read, were said
  to be removed or added.

- The fields of the package’s own DESCRIPTION are left out
  (`keep_metadata = FALSE`) also where
  [`packageDescription()`](https://rdrr.io/r/utils/packageDescription.html)
  is the only value that a step shows. (The lines that it prints are
  changed output all the same.) An element or a column that is gone or
  new and has no more than the name of such a field, as `Date`, is no
  longer left out with them.

- The report counts for each step and scenario what the table of
  differences has. It counted moved numbers, removed elements and
  changed output also in steps that fail or whose runs do not end alike,
  which are not compared, and no text, class, size or name that changed,
  which have counts of their own now. A step that shows the package’s
  own DESCRIPTION fields, which are not counted, says so. Two numbers
  that differ are shown with as many digits as it takes to tell them
  apart, and whole numbers with all their digits (123456 was 123460).

- Files of a package that are not UTF-8 are read in the encoding that
  its DESCRIPTION declares, or else as Windows-1252. A NEWS file in
  Latin-1 stopped
  [`compare_runs()`](https://hdbt.github.io/pkgdossier/reference/compare_runs.md),
  R code in Latin-1 stopped
  [`prepare_versions()`](https://hdbt.github.io/pkgdossier/reference/prepare_versions.md)
  when `base_tag` was given, and the examples of a help page in Latin-1
  were left out. A line in another encoding that a step prints past R,
  as a program that it calls can, no longer gives a warning each time
  the run’s log is read. A scenario file is read as UTF-8 in every
  session, too, or else in the session’s encoding, and is named when it
  cannot be read; a warning says so if it has letters that the session’s
  encoding lacks. The user’s `options(encoding = )` no longer changes
  what is read from help pages and scenario files, or what the reports
  hold.

- The examples of a help page are cut into steps at the right places
  also where a line has letters that are not ASCII before a comment or a
  second expression. The steps could lack characters, or stop the run.

- [`prepare_versions()`](https://hdbt.github.io/pkgdossier/reference/prepare_versions.md)
  with a `base_tag` no longer stops for a package with a folder `R/unix`
  or `R/windows`.

- The package’s own version, as
  [`packageVersion()`](https://rdrr.io/r/utils/packageDescription.html)
  gives it, is left out and counted like the other fields of its
  DESCRIPTION (see `keep_metadata` in
  [`?compare_runs`](https://hdbt.github.io/pkgdossier/reference/compare_runs.md)).

- The library folder a version is installed in, as
  [`system.file()`](https://rdrr.io/r/base/system.file.html) shows it,
  is written `<library>` in what a step prints or returns. Each version
  has its own, so a step that showed the path had a difference that was
  pkgdossier’s, not the package’s.

- The report lists the size caps that applied under the candidate, not
  only those under the baseline.
  [`write_dossier_json()`](https://hdbt.github.io/pkgdossier/reference/write_dossier_json.md)
  writes the objects whose class, size or names changed (`shape_changed`
  in a step’s `values`, `shapes` in its `noise`), and its
  `schema_version` is now `"0.3.0"`.

## pkgdossier 0.2.0

- The runner sets the random-number state only with
  [`set.seed()`](https://rdrr.io/r/base/Random.html) and no longer
  assigns `.Random.seed`. With `reseed = "step"` (the default) nothing
  changes: timed repeats start from the seed their step’s captured run
  started from. With `reseed = "scenario"` timed steps are no longer
  repeated, since nothing could put the stream back where the captured
  run left it; their times come from the captured runs and are shown
  without a `slower` or `faster` label, and `not_repeated` says why.

- New
  [`example_comparison()`](https://hdbt.github.io/pkgdossier/reference/example_comparison.md)
  returns a stored comparison of the bundled example package, so that
  the help pages’ examples and the vignette show results without
  installing anything. The examples that install packages
  ([`prepare_versions()`](https://hdbt.github.io/pkgdossier/reference/prepare_versions.md),
  [`run_scenarios()`](https://hdbt.github.io/pkgdossier/reference/run_scenarios.md),
  [`run_dossier()`](https://hdbt.github.io/pkgdossier/reference/run_dossier.md))
  are no longer run by `R CMD check`, and the tests that build or
  install packages are skipped on CRAN.

- The packages that come with R and the versions of the dependencies a
  run uses are read from the packages’ own DESCRIPTION files instead of
  [`installed.packages()`](https://rdrr.io/r/utils/installed.packages.html),
  which reads every installed package and is slow with large libraries.

- The GitHub Actions workflow template no longer overwrites comments
  that other workflows post as `github-actions[bot]`, such as coverage
  reports. It used to edit the bot’s last comment on the pull request,
  whichever workflow had posted it; it now edits its own, found by the
  `<!-- pkgdossier -->` marker that
  [`write_dossier_md()`](https://hdbt.github.io/pkgdossier/reference/write_dossier_md.md)
  puts on the summary’s first line, and posts one when there is none.
  Repositories that copied the template should copy it again.

- The two runs of a version are compared with each other by the rules
  used between versions, and only what differs between them is left out
  of the comparison: the lines of output, numbers, element names,
  warnings and condition classes that differ, and the images whose
  drawing differs. A step used to be set aside whole as `unstable` when
  anything differed, even the last bit of one number (floating-point
  noise from a multithreaded BLAS, say), which hid its other
  differences: a new error, a removed element, a new warning. Such a
  step now keeps its `unstable` row, whose `detail` says what was left
  out, next to what the rest of it shows. A step whose only difference
  is `unstable` still has status `"unstable"`, and a step whose runs
  disagree on whether it errors, runs or runs to its end is still not
  compared at all. A number now counts as moved only when it moved
  between every run of the baseline and every run of the candidate, and
  output counts as changed only when the second runs, where there are
  any, show the change too. Accepted `unstable` rules still match, but
  the differences these steps newly show are not accepted yet, so
  [`check_differences()`](https://hdbt.github.io/pkgdossier/reference/check_differences.md)
  may report them.

- Timed repeats no longer change what later steps see, where the runner
  can see the change. A repeat runs in a child of the scenario’s
  environment, which keeps its assignments but not changes made in
  place: a step that added to an R6 object, an environment or a
  closure’s state, or assigned to a data.table with `:=`, did so again
  in every repeat, and later steps saw other values than the vignette’s
  readers. Such a step is no longer repeated, nor one that assigns with
  `<<-` or [`assign()`](https://rdrr.io/r/base/assign.html) into another
  environment, also through a function it calls (a helper from an
  earlier step). Once a repeat fails or changes what later steps use,
  the repeats stop, none is kept, and what that repeat changed is put
  back (a failed repeat used to be timed as well). The step is then
  timed by the captured runs of both versions, too few timings to be
  labelled `slower` or `faster`, and its `not_repeated` says why.
  Calling methods that only read an object, or filtering a data.table,
  is still repeated. A change the runner cannot see is repeated, as
  before: in a data frame changed by
  [`data.table::set()`](https://rdrr.io/pkg/data.table/man/assign.html),
  in an object nested more than three levels down or behind an external
  pointer, or outside R;
  [`?run_scenarios`](https://hdbt.github.io/pkgdossier/reference/run_scenarios.md)
  lists the limits. The runner changed, so the first
  [`run_scenarios()`](https://hdbt.github.io/pkgdossier/reference/run_scenarios.md)
  after upgrading makes every run again, and
  [`compare_runs()`](https://hdbt.github.io/pkgdossier/reference/compare_runs.md)
  warns about runs that another version of pkgdossier made.

- A package’s load-time options no longer disappear after the first
  scenario that loads it. The options a scenario added were removed
  after it, including those a package sets as it loads (data.table’s
  `datatable.verbose`), while the package stayed loaded, so in later
  scenarios data.table’s queries failed with “verbose must be TRUE or
  FALSE” under both versions, and were left out of the comparison. The
  packages the scenarios’ code names are now loaded before the first
  scenario, and their options are part of the state each scenario starts
  from. A timed step whose repeat leaves a
  [`sink()`](https://rdrr.io/r/base/sink.html) open no longer makes the
  runner fail.

- Comparing long output is much faster. The line diff fills its table
  one anti-diagonal at a time, and takes runs of changed lines whole: an
  output of 2,000 lines changed at both ends took 5 to 20 seconds to
  diff, and a wholly replaced one of 16,000 lines several seconds. Its
  rows are the same as before, so accepted rules that match the first
  changed line of an `output_changed` difference still apply.

- `value_moved` also reports an infinite number that became finite or
  changed sign, and printed numbers no further apart than 1e-10
  (floating-point noise around zero, `0` and `2.220446e-16`) are no
  longer `output_changed`, as collected numbers already were not.
  [`write_dossier_json()`](https://hdbt.github.io/pkgdossier/reference/write_dossier_json.md)
  writes infinite numbers in a step’s `values` as the strings `"Inf"`
  and `"-Inf"`; they were `null`. The JSON’s `schema_version` is now
  `"0.2.0"`, and its schema describes the new fields (`noise`,
  `not_repeated` and the counts that go with them). In
  `differences(group = TRUE)`, a `detail` that differs between the steps
  of a group is left empty.

- In the report, a plot card’s Flip and Differences views show the first
  image whose drawing changed, not always the step’s first image.

## pkgdossier 0.1.0

First release.

- [`dossier()`](https://hdbt.github.io/pkgdossier/reference/dossier.md)
  describes a comparison of two versions of a package: the baseline from
  CRAN (current or archived), the version installed in your library
  ([`installed_version()`](https://hdbt.github.io/pkgdossier/reference/sources.md),
  fetched from CRAN as source), a tarball, a git ref or a folder, and
  the candidate likewise. Scenarios come from the baseline’s vignettes
  ([`from_vignettes()`](https://hdbt.github.io/pkgdossier/reference/from_vignettes.md)),
  its help-page examples
  ([`from_examples()`](https://hdbt.github.io/pkgdossier/reference/from_vignettes.md))
  and scenario files written with
  [`scenario()`](https://hdbt.github.io/pkgdossier/reference/step.md)
  and [`step()`](https://hdbt.github.io/pkgdossier/reference/step.md).
- [`prepare_versions()`](https://hdbt.github.io/pkgdossier/reference/prepare_versions.md)
  builds both versions from source and installs each into its own
  library, recording their provenance; dependencies come from the
  current library
  ([`deps_shared()`](https://hdbt.github.io/pkgdossier/reference/deps.md)),
  at their current CRAN versions
  ([`deps_cran()`](https://hdbt.github.io/pkgdossier/reference/deps.md)),
  or as CRAN had them on the baseline’s release date
  ([`deps_snapshot()`](https://hdbt.github.io/pkgdossier/reference/deps.md)).
  [`run_scenarios()`](https://hdbt.github.io/pkgdossier/reference/run_scenarios.md)
  runs the scenarios under each version in its own R process, twice per
  version in ABBA order, with run and per-step time limits (300 s for
  one execution of a step by default); a step that runs past its limit
  or crashes R is recorded as an error and the run goes on without it.
  Runs are cached and reused while nothing that shapes them changes.
  [`run_dossier()`](https://hdbt.github.io/pkgdossier/reference/run_dossier.md)
  runs every stage; from a package’s folder,
  [`run_dossier()`](https://hdbt.github.io/pkgdossier/reference/run_dossier.md)
  with no arguments makes the dossier of that folder against its CRAN
  release, opens the report and prints a verdict, and says what to write
  instead when it cannot start.
- [`compare_runs()`](https://hdbt.github.io/pkgdossier/reference/compare_runs.md)
  labels each difference with one of twenty kinds: new and fixed errors
  and warnings, changed condition classes, moved numbers, removed and
  added elements, changed output and plots (with the share of changed
  pixels), slower and faster steps, unstable steps, and changes to
  exported functions’ signatures. It attaches the candidate’s NEWS
  bullets that name a function each step uses, and records which
  exported functions and NEWS bullets the scenarios do not exercise.
- [`print()`](https://rdrr.io/r/base/print.html),
  [`summary()`](https://rdrr.io/r/base/summary.html) and
  [`differences()`](https://hdbt.github.io/pkgdossier/reference/differences.md)
  give the results as text and data;
  [`write_dossier_html()`](https://hdbt.github.io/pkgdossier/reference/write_dossier_html.md)
  writes a standalone HTML report,
  [`write_dossier_json()`](https://hdbt.github.io/pkgdossier/reference/write_dossier_json.md)
  JSON with a published schema, and
  [`write_dossier_md()`](https://hdbt.github.io/pkgdossier/reference/write_dossier_md.md)
  a summary for a pull-request comment. A GitHub Actions workflow
  template posts it.
- [`accept_differences()`](https://hdbt.github.io/pkgdossier/reference/accept_differences.md)
  records differences already read and found intended, and
  [`check_differences()`](https://hdbt.github.io/pkgdossier/reference/check_differences.md)
  fails a CI job when others remain.
- [`example_dossier()`](https://hdbt.github.io/pkgdossier/reference/example_dossier.md)
  runs all of this on a small bundled package.
