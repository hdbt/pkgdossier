# See what your users meet after an upgrade

Upgrade checks for R packages

pkgdossier runs the code users learned from your package’s release, its
vignettes and help-page examples, unchanged under that release and under
the new version, each in its own library and R process. It reports what
users meet after upgrading: new errors and warnings, changed output,
moved numbers, removed fields, changed plots and slower steps, each with
a mechanical label.

[Get started](https://hdbt.github.io/pkgdossier/articles/pkgdossier.md)
[See the gallery](#gallery)

`pak::pak("hdbt/pkgdossier")`

[![The Differences section of a pkgdossier report: counts of each kind
of difference, then a table listing each difference with its step, where
it is, and the values under version 1.0.0 and
1.1.0.](gallery/report-differences.png)](https://hdbt.github.io/pkgdossier/gallery/report-differences.png)

The report for
[`example_dossier()`](https://hdbt.github.io/pkgdossier/reference/example_dossier.md),
a tiny package bundled with pkgdossier in two versions with one planted
difference of each kind.

## One call

In your package’s folder,
[`run_dossier()`](https://hdbt.github.io/pkgdossier/reference/run_dossier.md)
compares the folder with the package’s CRAN release. It installs both
versions, runs the release’s vignettes and help-page examples under
each, opens the HTML report and prints a summary that starts with a
verdict:

``` r

pkgdossier::run_dossier()
```

To try it without network access, run the bundled example:

``` r

library(pkgdossier)
cmp <- run_dossier(example_dossier())
# what breaks code or moves results
differences(cmp, max_severity = 2)
```

## Gallery

What the report shows for
[`example_dossier()`](https://hdbt.github.io/pkgdossier/reference/example_dossier.md),
drawn from the same comparison. Select a figure to open it at full size.

[![Bar chart of the example's differences by kind, from unstable and
error new to export added, coloured by
severity.](gallery/differences-by-kind.svg)**Every difference,
labelled**The differences by kind, coloured by the severity the report
sorts them
by.](https://hdbt.github.io/pkgdossier/gallery/differences-by-kind.svg)

[![The same scatter plot drawn under version 1.0.0 in black and under
1.1.0 in red, and a third panel marking the pixels that
differ.](gallery/plot-pair.svg)**Plots, before and after**The same
plotting code under each version, and the pixels that
differ.](https://hdbt.github.io/pkgdossier/gallery/plot-pair.svg)

[![A table of changed printed output, console messages, errors and
warnings, with the text under 1.0.0 beside the text under
1.1.0.](gallery/printed-output.svg)**What users read**Printed output,
console messages, errors and warnings that
changed.](https://hdbt.github.io/pkgdossier/gallery/printed-output.svg)

[![One tile per step of the three scenarios, coloured by the most severe
difference in the step, grey where nothing
changed.](gallery/steps-map.svg)**Every step at a glance**Each step of
the three scenarios, coloured by its most severe
difference.](https://hdbt.github.io/pkgdossier/gallery/steps-map.svg)

[![Stacked bars by severity: differences in steps that a NEWS bullet
names, and differences in steps that no NEWS bullet
names.](gallery/news-coverage.svg)**Checked against NEWS**Which
differences a NEWS bullet names, and which no bullet
mentions.](https://hdbt.github.io/pkgdossier/gallery/news-coverage.svg)

[![Median and range of the timings of each step under both versions; one
step became slower and one faster.](gallery/timings.svg)**Run time per
step**Each version’s timings per step; only consistent changes are
labelled.](https://hdbt.github.io/pkgdossier/gallery/timings.svg)

## Guides

| Guide | What it covers |
|:---|:---|
| [Getting started](https://hdbt.github.io/pkgdossier/articles/pkgdossier.md) | A first dossier on the bundled example: run it, read the differences, check them against NEWS. |
| [Before a release](https://hdbt.github.io/pkgdossier/articles/before-a-release.md) | Run the dossier on your package, read the verdict, decide about each difference and record the decisions. |
| [On pull requests](https://hdbt.github.io/pkgdossier/articles/on-pull-requests.md) | The GitHub Actions workflow that comments on each pull request and fails when a severe change is neither in NEWS nor accepted. |
| [Writing scenarios](https://hdbt.github.io/pkgdossier/articles/writing-scenarios.md) | Code your users run that neither the vignettes nor the examples show: the README, answers to issues, analyses in papers. |
| [Baselines and dependencies](https://hdbt.github.io/pkgdossier/articles/baselines-and-dependencies.md) | Other baselines than the CRAN release, packages not on CRAN, and the dependency versions both versions run against. |

## How it differs

A package’s tests check that each version is consistent with itself, so
a change in a default, an estimate or a printed summary passes them as
long as the new code agrees with itself. Snapshot tests catch only what
a maintainer chose to pin. `R CMD check` and reverse-dependency checks
report whether code runs, not what it now returns.

Other tools compare other things. packageDiff, pkgdiff and diffify
compare functions, arguments, dependencies and NEWS between two versions
without running any code; revdepcheck runs `R CMD check` on reverse
dependencies and reports whether each passes; waldo compares two R
objects. pkgdossier runs the released version’s user-facing code under
both versions and reports, step by step, what changed:

- Both versions are built from source, installed in their own libraries
  and run in fresh R processes, twice each in the order baseline,
  candidate, candidate, baseline. What differs between two runs of the
  same version is set aside as unstable rather than reported as a
  change, and the rest of the step is compared. When one run errors and
  the other does not (or one does not run the step, or does not run it
  to its end), nothing in the step is compared.
- Values that change from run to run for reasons unrelated to the
  package, such as temporary paths and memory addresses, are masked.
  Numbers are compared with a relative tolerance, and printed output
  whose only change is digits within it is not labelled.
- Each difference gets one of twenty kinds and a severity. Whether it is
  intended is left to you: for each one you get the evidence and the
  NEWS bullets that name a function the step uses.
- Exports and function signatures are compared as well, and the summary
  lists the exported functions and NEWS bullets that no scenario
  exercises.
- Results come back as data, as JSON with a published schema and as a
  standalone HTML report. A Markdown summary and a GitHub Actions
  workflow bring them to pull requests.

## Citation

Bulut H (2026). *pkgdossier: Compare What Users Meet Before and After a
Package Upgrade*. R package version 0.2.0,
<https://github.com/hdbt/pkgdossier>.

`citation("pkgdossier")` gives the same entry, with a BibTeX version.
