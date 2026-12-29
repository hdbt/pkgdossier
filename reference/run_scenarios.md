# Run the scenarios under both versions

Each run is a fresh R process (via callr) whose library path starts with
that version's library; the run checks that the package was loaded from
there. With `order = "abba"` the runs go base, candidate, candidate,
base, so drift in machine load hits both versions alike, and each
version runs twice so that steps whose results differ between two runs
of the same version (unseeded randomness) are found.

## Usage

``` r
run_scenarios(
  d,
  force = FALSE,
  timeout = Inf,
  step_timeout = 300,
  workers = 1L,
  quiet = FALSE
)
```

## Arguments

- d:

  A
  [`dossier()`](https://hdbt.github.io/pkgdossier/reference/dossier.md);
  its settings say how the runs are made.

- force:

  Repeat runs even when their results are up to date.

- timeout:

  Seconds one run (one version, all scenarios) may take before it is
  stopped, which stops `run_scenarios()` with the end of the run's log.
  (A step that crashes R is recorded and skipped; see below.)

- step_timeout:

  Seconds one execution of a step may take: its captured run, or one of
  its timed repeats. A step that takes longer is stopped and recorded as
  an error, "timed out after N s", and the run goes on with the next
  step: the run's process is stopped and started again from a fresh run
  folder, skipping that step, so every step before it runs again and the
  steps after it in its scenario run without what it would have created.
  The version's other run does not start the step again once this run
  has finished. A notice comes at half the limit. The default of 300 s
  is far beyond what a vignette chunk or an example normally takes, so
  it catches only steps that hang; `Inf` sets no limit. A step during
  which the run's R process dies (a segfault in compiled code, a call to
  [`quit()`](https://rdrr.io/r/base/quit.html)) is recorded as an error,
  "R stopped in this step", with the reason R gave, and the run goes on
  the same way: the process is started again and the step skipped. A
  step whose output pkgdossier itself fails to capture is recorded the
  same way, with R's message. A process that dies outside any step stops
  the run with the end of its log. The run plan lists, per run, the
  steps that timed out or crashed, and how many runs went at once while
  it ran.

- workers:

  How many runs may go at once (a whole number). Runs that went at the
  same time competed for the machine, so their timings are shown but no
  step is labelled `slower` or `faster`; use it when the timings do not
  matter (a quick check in CI, `reps = 0`). ABBA order is kept: base and
  candidate run together, then candidate and base.

- quiet:

  Suppress progress messages: a plan line, each run's end (and, after
  the first, an estimate of the time left), notices about slow steps,
  and outside an interactive session a line every minute.

## Value

The run plan (a data frame with one row per run), invisibly.

## Details

Per step the run keeps the console transcript (output and messages, in
order), the printed form of visible values, warnings and errors with
their classes, the numbers and element names of the values (for steps
with `values = TRUE`), plots as PNG files at the step's figure size, the
elapsed and CPU time of the captured run and, for timed steps, `reps`
more timings. The seed is set as the dossier's `reseed` says, only ever
with [`set.seed()`](https://rdrr.io/r/base/Random.html); timed repeats
start from the seed the step's captured run started from, and with
`reseed = "scenario"` timed steps are not repeated (see
[`dossier()`](https://hdbt.github.io/pkgdossier/reference/dossier.md)).

A timed repeat runs in a throwaway child of the scenario's environment,
so a step that assigns (`x <- x + 1`) is repeated without changing what
later steps see. A step is not repeated when each repeat would change
again what later steps see: when its captured run changed in place an
object later steps use (an environment, an R6 or Reference Class object,
the state a closure keeps, a data.table), when it assigns outside its
own environment (`<<-`, or
[`assign()`](https://rdrr.io/r/base/assign.html) into another one, also
in a function it passes on, to
[`lapply()`](https://rdrr.io/r/base/lapply.html) or as a condition
handler), or when a function it calls bound one of the scenario's names
to another object (a helper from an earlier step that uses `<<-`).
Calling methods that only read an object, or filtering a data.table
(which adds an index to it), is not a change; reading that records
something in the object is (a memoised function's cache notes when it
was read). Once a repeat fails, or changes such an object, the
scenario's bindings, an option, an environment variable, the working
directory or the colour palette, the repeats stop, none is kept, and
what that repeat changed is put back. Such a step is timed by its
captured runs under both versions, too few timings to be labelled
`slower` or `faster`, and the comparison says why (`not_repeated`).

The check looks at the scenario's objects and at what they hold, in
lists, S4 slots, attributes and environments, three levels down. It does
not look into objects of the dossier's `skip_classes` (data.tables
apart), data frames, the global environment or packages (their
namespaces and attached environments), and it does not compare
functions. A step whose change it cannot see is repeated, and makes the
change again: in such an object, in one nested deeper, in a data frame
changed in place by
[`data.table::set()`](https://rdrr.io/pkg/data.table/man/assign.html),
behind an external pointer (an xml2 document), or outside R (rows
written to a database). A data.table changed in place by a repeat cannot
be put back: that step's `not_repeated` says later steps see the change.
A data.table larger than 64 MB is not checked: a timed step that names
it, or names one of the scenario's own functions, environments or lists
of functions (which can reach it), is not repeated. While the scenario
holds more than 100,000 objects and bindings to look at, no timed step
is repeated, as what it changes is not checked. The check reads every
binding, so an argument that a function factory has not used yet, or a
binding made with
[`delayedAssign()`](https://rdrr.io/r/base/delayedAssign.html), is
evaluated at the next timed step rather than when it is first used: with
the values of that time, and with what it prints going to the run's log.

A scenario runs in an environment of its own. The S3 methods that it
defines there, such as `print.myclass()`, are also in the global
environment while a step runs, as those of help pages and vignettes are
when R checks them. So they are found when the step shows an object of
the class, and when a function of a package calls the generic in a later
expression.

Scenarios run one after another in the same process, but each starts
from the same session state: the objects that one leaves in the global
environment, with [`source()`](https://rdrr.io/r/base/source.html) or
[`data()`](https://rdrr.io/r/utils/data.html), say, are removed (but for
the classes and methods of S4), and options, attached packages,
environment variables, the colour palette, the random-number kind and
the working directory that one scenario sets are put back before the
next. Graphics parameters cannot leak (each step draws on its own
device); namespaces a scenario loads stay loaded. The packages that the
scenarios' code names (in
[`library()`](https://rdrr.io/r/base/library.html),
[`require()`](https://rdrr.io/r/base/library.html),
[`requireNamespace()`](https://rdrr.io/r/base/ns-load.html),
[`loadNamespace()`](https://rdrr.io/r/base/ns-load.html) or `pkg::f`, in
steps that run or in the `eval` conditions of chunks) are loaded before
the first scenario, so the options they set as they load (data.table's
`datatable.verbose`) are part of that state; an option a scenario sets
for a package before loading it (`java.parameters` for rJava) then comes
too late. Each such load is watched like a step: when a package hangs
(past `step_timeout`) or crashes R as it loads, the run starts again
without loading it beforehand. A package that only a function the code
calls loads stays loaded after its scenario without those options, and
can fail in later scenarios.

Paths and memory addresses change from run to run: in what a step
prints, warns or returns as text, the session's temporary folder is
written `<tempdir>`, the run's folder `<run>`, the library the version
is installed in (its own, as
[`system.file()`](https://rdrr.io/r/base/system.file.html) shows it)
`<library>`, a temporary file name (as
[`tempfile()`](https://rdrr.io/r/base/tempfile.html) makes, also bare,
as `dir(tempdir())` lists it) `<tempfile>`, and an address (a formula's
`<environment: 0x55e7ad2f3268>`, or `0x` and 8 to 16 hex digits as
[`tracemem()`](https://rdrr.io/r/base/tracemem.html) and data.table's
`address()` show them) `0x<address>`, so a step that shows one still
compares. A [`system.time()`](https://rdrr.io/r/base/system.time.html)
or [`proc.time()`](https://rdrr.io/r/base/proc.time.html) result a step
shows as its value, or keeps in a variable, is left out of its printed
output and numbers: it differs in every run, and the runner times each
step itself. One printed inside another object or with an explicit
[`print()`](https://rdrr.io/r/base/print.html), and output a package
prints about its own timings, still differ between runs: those lines are
left out of the comparison of the versions, and the step is reported as
unstable (see
[`compare_runs()`](https://hdbt.github.io/pkgdossier/reference/compare_runs.md)).

Vignette scenarios run from a fresh copy of the baseline's `vignettes/`
folder, so code that reads a file shipped next to the vignette finds it;
scenario-file scenarios run from the run's own folder.

The scenarios are resolved once (from the baseline's vignettes, help
pages and the scenario files) and saved in the work folder, so every run
sees identical code. A run whose results already exist is reused unless
`force = TRUE`, as long as nothing that shapes its results has changed:
the installed version, the scenarios' code, the dossier's run settings
(`reps`, `seed`, `reseed`, `language`, `width`, `dpi`, `caps`,
`skip_classes`, `deps`), R, the versions of the packages that version
and its scenarios load (and of evaluate, which captures them), and
pkgdossier's runner. The installs must match the dossier: after changing
its dependencies, or R, call
[`prepare_versions()`](https://hdbt.github.io/pkgdossier/reference/prepare_versions.md)
first. After fixing the candidate and calling
[`prepare_versions()`](https://hdbt.github.io/pkgdossier/reference/prepare_versions.md)
again, only the candidate's runs are repeated. A run is also reused
under a new `step_timeout` when its own limit was the same, or lower
with no step stopped by it.

## Examples

``` r
if (FALSE) { # \dontrun{
# installs both versions of udfixture into tempdir() and runs them
d <- example_dossier()
prepare_versions(d, quiet = TRUE)
run_scenarios(d)
} # }
```
