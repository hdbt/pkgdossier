#' Compare the runs and label every difference
#'
#' Compares the baseline's and the candidate's runs step by step and gives each
#' difference one mechanical kind. The labels say what differs, not whether it is
#' intended: that judgement is left to the reader.
#'
#' | Kind | Rule | Severity |
#' |---|---|---|
#' | `unstable` | the two runs of one version disagree beyond `tol` (see "Determinism"); what disagrees is not compared | 0 |
#' | `error_new` | the step errors only under the candidate | 1 |
#' | `field_removed` | an element path (`x$a$b`, `x@slot` for an S4 slot or S7 property, a data-frame column) only in the baseline | 1 |
#' | `condition_class_changed` | an error or warning with the same message but a different class | 2 |
#' | `value_moved` | a number whose relative change exceeds `tol` and that moved by more than 1e-10, a number that became or stopped being `NA`, an infinite number that became finite or changed sign, a short string, date or time that changed, or an object whose class, size or names changed (see "Values") | 2 |
#' | `warning_new` | a warning message only the candidate gives | 2 |
#' | `output_changed` | the console transcript or the printed value differs (one row per stream), unless every changed line differs only in printed numbers within `tol` or no more than 1e-10 apart | 3 |
#' | `plot_changed` | the PNG files differ (checksum) or their number differs; with the png package, the share of differing pixels is reported, and images whose share is at most `plot_tol` are not labelled | 3 |
#' | `slower`, `faster` | for timed steps of `min_time` seconds or more with at least `min_timings` timings per version: the candidate's timings all lie above (below) the baseline's by more than 5 ms (half the Windows timer tick) and the median ratio is beyond `min_ratio` | 3 |
#' | `warning_gone` | a warning message only the baseline gives | 4 |
#' | `field_added` | an element path only in the candidate | 4 |
#' | `error_fixed` | the step errors only under the baseline | 4 |
#'
#' With `api = TRUE`, the exports and function signatures of the two versions are
#' compared too, without running anything; these differences are listed under the
#' scenario `(namespace)`, with the function as the step and the argument as the
#' path:
#'
#' | Kind | Rule | Severity |
#' |---|---|---|
#' | `export_removed` | an export of the baseline is gone (or is no longer a function) | 1 |
#' | `argument_removed` | an argument of an exported function is gone | 1 |
#' | `argument_new_required` | a new argument without a default, or an argument that lost its default | 1 |
#' | `arguments_reordered` | the arguments both versions have come in a different order | 2 |
#' | `default_changed` | an argument's default differs | 2 |
#' | `argument_added` | a new argument with a default | 4 |
#' | `export_added` | a new export | 4 |
#'
#' **Coverage.** The comparison also records which exported functions the scenarios
#' use (directly or through the objects they produce), which they do not, and which
#' candidate NEWS bullets no step or API difference was matched to: changes the
#' dossier did not exercise. `print()`, the report and the Markdown summary show it.
#'
#' A step that errors under both versions is a scenario problem rather than a
#' finding: it is reported with status `error_both` and compared no further (apart
#' from a change of the error's class), unless under only one version R stopped in
#' it, it timed out or pkgdossier could not capture it, which is `error_new` (or
#' `error_fixed`). A vignette chunk run with `error = TRUE` runs on after an error,
#' as knitr runs it, and the errors it shows its readers are part of its console
#' output (`Error: ...`), compared with the rest; an error from a package that is not
#' installed stays an error. A step that errors under one version is compared no
#' further. Numbers that differ by less than `tol` are counted,
#' not listed: such differences come from optimisers and floating point, not from a
#' change in method.
#'
#' **Values.** In steps that collect values (see [step()]), numbers are compared as
#' numbers, and strings of up to 120 characters, factors, dates, months, times and package
#' versions as text. Each object is compared by its class, its size (the length of a
#' vector or list, the rows of a table, the dimensions of a matrix) and its names too,
#' and `detail` says which changed: a result that got shorter is one `value_moved`,
#' `length 5` to `length 3`, not one for each element it lost. A column of a table that
#' has several values in each row is compared value by value as well: `x$m[b,sd]` is what
#' the matrix `m` has in the row `b` and its own column `sd`, `x$d$v[b]` is in the column
#' `v` of the table `d`, `x$l[[b]]` is an element of the list `l`, and `x$p@day[b]` is in
#' the slot `day` of `p`, a column of an S4 class. What an S7 object that extends a vector,
#' a list or a table has beside its properties is `x@.data`, and what such an S4 object has
#' beside its slots is `x@.Data`.
#'
#' The values that a step shows are compared by the expressions that show them, so that
#' one which only one version shows does not move the others. Where a step shows several,
#' they are called `#1`, `#2` and so on (`#2$est[b]`). A single one is `(value)`, and what
#' is in it is named without that (`est[b]`), unless the step assigns an object that has the
#' name of one of its elements: then it is `#1` as well (`#1$est[b]`).
#'
#' Elements and rows are matched by name where they have names, so their order is not
#' compared, and else by their place. The name of a row is its text in the first column of
#' text or factors in which no text comes twice (`<NA>` for one that is missing), or in all
#' such columns together; the row names count, and are compared, only where a table has none
#' of these. Where the two versions' rows would get names of different columns, they get those
#' of the columns that both have by which more rows have the same name and more of the other
#' values are the same.
#'
#' Names that changed are a difference of their own (`names`), and what has them is compared
#' all the same, under its name in the baseline, where as many rows or elements are left
#' without their name in one version as in the other: those are taken for the same ones, in
#' their order, if at least half of what they hold is (what every row has, as a number of
#' cases, does not count). A term with a new label is found so, and another term in its place
#' is not compared with it. Where only one version has names, rows and elements are matched by
#' their places; names that are numbers, as years, are names too. This holds for the rows of
#' a table, the elements of a vector and the rows and columns of a matrix, not for the
#' elements of a list or the columns of a table, which are `field_removed` and `field_added`.
#'
#' The text of a vector or table that got longer or shorter is matched in order
#' instead, so that an element put in at the start does not count as a change of every other:
#' only text that was replaced is reported beside the new size, by its place in the baseline,
#' and the report lists the elements only one version has.
#'
#' Whole numbers stored as integers or as doubles are the same, and so are strings of more
#' than 120 characters. Time differences, most of which say how long something took, and
#' complex and raw vectors are compared by class and size only. Of an object of the
#' `skip_classes` of [dossier()] only the class is compared, and the number of rows if it
#' is a table. Attributes other than class, size and names are not compared. The report
#' says what the `caps` of [dossier()] left out. The time or date of the run itself
#' (`Sys.time()`, `Sys.Date()`) is no difference.
#'
#' **Determinism.** With `order = "abba"` each version ran twice, and its two runs of
#' a step are first compared with each other, by the same rules. What differs between
#' them comes from the step (unseeded randomness, a clock), not from the version, and is
#' left out of the comparison of the versions: the numbers and short strings, the
#' objects whose class, size or names differ, the element names, the warnings (also when
#' only their numbers differ, as in a convergence warning that names its gradient), the
#' condition classes, the images whose drawing differs (when both versions draw as many
#' images), the number of images, and the lines of the console output and of the printed
#' value that differ. The step gets an `unstable` difference that says what was left out
#' (`detail`), and the rest of the step is compared as usual; a step whose only
#' difference is `unstable` has status `"unstable"`. A warning whose numbers differ is
#' still new, or gone, when both runs of one version give it and neither run of the other
#' does. When one run errors and the other does not, one run does not run the
#' step, or both error but in one R stopped in it, it timed out or pkgdossier could not
#' capture it, nothing in the step is compared. With two runs per version, a number or
#' short string counts as moved only when it moved between every run of the baseline
#' and every run of the candidate, as `slower` and `faster` need every timing beyond
#' the other version's; in the same way, the console output or the printed value has
#' changed only when it changed both between the first runs and between the second
#' runs, beyond numbers within `tol` (a changed line that each version prints alike in
#' both of its runs has changed between the second runs too, wherever their line diff
#' puts it).
#'
#' Lines are left out by where they are and by how many lines of each form (the line
#' with its numbers masked) the runs print, not by their text. Two lines of the same
#' form that the comparison of the versions puts side by side are left out when either
#' sits where its version's two runs differ. Of the other changed lines, a line comes
#' and goes, and is left out, when the line diff of its version's two runs finds no line
#' of its form for it in the other run. A line of the baseline and a line of the
#' candidate of the same form are left out together when one of them sits where its
#' version's runs differ (the line was printed elsewhere, or its numbers moved), each
#' line in one such pair at most. A line still left is left out when the other version
#' has a changed line of its form that comes and goes, each such line taken once. Of the
#' lines still left, as many of each form are left out as the other version's other run
#' prints beyond the run they are compared with. The other lines are compared as usual,
#' each beside a line of the other version that is compared too, not beside one left
#' out, so a version that prints fewer lines of a form whose numbers move (a timing line
#' per chain, and fewer chains) has `output_changed`.
#'
#' Which lines of a changed output are named (`base`, `cand` and `lines` of
#' [differences()]) goes by what they say: two lines are the same when they differ only in
#' the width of blanks, in numbers within `tol`, or in a number that differs from run to
#' run, as a time does. Where the two runs of a version print other lines, or print them in
#' another order, a line is named only as often as both of them print it beyond either run
#' of the other version. Where that leaves none, as when only the order has changed, the
#' changed lines not left out above are named.
#'
#' **NEWS candidates.** The candidate's NEWS (`NEWS.md` or a plain-text `NEWS`, at
#' the top level or in `inst/`, or else `inst/NEWS.Rd` through the news database R
#' builds when installing it) is read from the sections written after the baseline's
#' version. For each step, the bullets that name a function of the
#' package the step uses are attached to the step and to each of its differences
#' (column `news`). A function is "used" when its name appears in the step's code,
#' when it is a method for the class of the last value other than `NULL` that the step
#' shows (so `print.myclass()` for a printed `myclass` object), or when it produced an object
#' the step uses: `fit <- fit_model(d)` in one step makes `summary(fit)` in a later
#' step use `fit_model()` too, following assignments through the scenario. An object
#' assigned anew no longer counts as made by what made its old value; one of which a part
#' is assigned (`fit$note <- f()`) does, and by what made the part. A bullet
#' "names" a function as
#' `fn()`, `pkg::fn()`, `` `fn` ``, or, for names with a dot or an underscore, the
#' bare name. A difference whose step has no such bullet gets `no_news = TRUE`, or
#' `NA` when the candidate has no NEWS file that could be read. A
#' large release can have dozens of bullets for a step, so each difference keeps at
#' most three, those naming an element of its path first (`converged` for
#' `fit$diagnostics$converged`), then those using a word that fits its kind
#' (`plot` for `plot_changed`).
#' This finds candidates only; whether a bullet covers the change is for the reader.
#'
#' The comparison reads the stored runs and takes their order and repeats from them.
#' It stops when a version was prepared again after its runs were made (its NEWS and
#' provenance would no longer describe them), and warns when the dossier's run
#' settings differ from those the runs were made with, or when another version of
#' pkgdossier made them; [run_scenarios()] makes them again. Comparing is cheap: call
#' it again with other tolerances, without running anything. Timings are shown but no
#' step is labelled `slower` or `faster` when runs went at the same time, or when some
#' runs were reused from an earlier call while others were made anew (after a fix,
#' the baseline's runs are reused): ABBA's balance against drift in machine load holds
#' only within one call. `run_scenarios(d, force = TRUE)` makes all runs together. A
#' timed step that was not repeated in some run (it changes in place an object later
#' steps use or assigns outside its own environment, what it changes could not be
#' checked, or a repeat failed or changed such an object; see [run_scenarios()]; with
#' the dossier's `reseed = "scenario"` no timed step is repeated, see [dossier()]) is
#' timed by its captured runs under both versions, and is not labelled either.
#'
#' @param d A [dossier()].
#' @param tol Relative tolerance for numbers. Numbers no more than 1e-10 apart count as
#'   equal whatever their relative change (floating-point noise around zero), as values
#'   and in printed lines, also with `tol = 0`.
#' @param min_time,min_ratio Timing rule: only steps whose median takes at least
#'   `min_time` seconds in one version are labelled, and only when the median ratio
#'   is at least `min_ratio` (or at most `1 / min_ratio`). The default floor of 30 ms
#'   reflects the 10 ms resolution of the process timer on Windows.
#' @param min_timings Fewest timings per version for a `slower` or `faster` label.
#'   The rule asks that all of one version's timings lie beyond the other's; with two
#'   timings a side that happens by chance one time in three, with five a side one
#'   time in 126, with six (the default `reps = 3` in both runs of a version) one time
#'   in 462. Steps with fewer timings show their times without a label.
#' @param api Compare the exports and function signatures of the two versions.
#' @param keep_metadata Keep differences in the package's own DESCRIPTION fields.
#'   By default, a value or element difference whose path ends in a field of the
#'   package's installed DESCRIPTION (`Version`, `Packaged`, `Built`, ...) and whose two
#'   sides are that field in the two versions is left out and counted: an example
#'   that prints [sessionInfo()] or [packageDescription()] shows them, and they
#'   differ between any two versions. So is the package's own version as
#'   [packageVersion()] gives it, whatever its path. (Where a step prints them, the
#'   printed lines are changed output all the same.)
#' @param accept Rules for differences already read and accepted: a CSV file written
#'   by [accept_differences()] or a data frame with its columns. Accepted
#'   differences keep their rows, marked `accepted`, and are left out of the counts
#'   of `print()`, [write_dossier_md()] and [check_differences()].
#' @param plot_tol Largest share of differing pixels (0 to 1) at which two images of
#'   the same size still count as the same plot, for anti-aliasing or font noise.
#'   Needs the png package; without it plots are compared by checksum only.
#' @return An object of class `pkgdossier_comparison`, with methods for [print()],
#'   [summary()], [differences()], [write_dossier_html()] and [write_dossier_json()].
#'   Its `$dossier` is `d`, so the stages can be called again from the result:
#'   `compare_runs(cmp$dossier, tol = 1e-3)`.
#' @examples
#' \dontrun{
#' # installs both versions of udfixture into tempdir() and runs them
#' d <- example_dossier()
#' prepare_versions(d, quiet = TRUE)
#' run_scenarios(d, quiet = TRUE)
#' cmp <- compare_runs(d)
#' }
#' # the comparison those calls make, stored in the package
#' cmp <- example_comparison()
#' cmp
#' summary(cmp)
#' differences(cmp, kind = "value_moved")
#' @export
compare_runs <- function(d, tol = 1e-4, min_time = 0.03, min_ratio = 1.2, min_timings = 5L, plot_tol = 0,
                         api = TRUE, accept = NULL, keep_metadata = FALSE) {
  stopifnot(inherits(d, "pkgdossier_dossier"), is.numeric(plot_tol), plot_tol >= 0, plot_tol <= 1)
  has_png <- requireNamespace("png", quietly = TRUE)
  if (plot_tol > 0 && !has_png) {
    warning("plot_tol needs the png package; plots are compared by checksum only.", call. = FALSE)
  }
  vers <- read_versions(d)
  runs_file <- work_path(d, "runs", "runs.rds")
  if (!file.exists(runs_file)) stop("No runs in ", d$work, "; run run_scenarios() first.", call. = FALSE)
  runs <- readRDS(runs_file)
  rd <- function(run) {
    f <- work_path(d, "runs", run, "results.rds")
    if (file.exists(f)) readRDS(f) else NULL
  }
  ra <- rd("base_a")
  da <- rd("cand_a")
  if (is.null(ra) || is.null(da)) stop("Run results are missing; run run_scenarios() again.", call. = FALSE)
  two <- all(c("base_b", "cand_b") %in% runs$plan$run)
  rb <- if (two) rd("base_b") else NULL
  db <- if (two) rd("cand_b") else NULL
  # the NEWS, provenance and labels come from versions.rds: they must describe the
  # installs the runs were made with
  for (r in list(list(ra, "base"), list(rb, "base"), list(da, "cand"), list(db, "cand"))) {
    m <- r[[1]]$meta
    v <- vers[[r[[2]]]]
    if (!is.null(m) && (!identical(m$identity, v$identity) || (!is.null(m$setup) && !identical(m$setup, v$setup)))) {
      stop("The ", if (r[[2]] == "base") "baseline" else "candidate", " was prepared again after run ",
           m$label, " was made (prepare_versions() after run_scenarios()); run run_scenarios(d) ",
           "before comparing.", call. = FALSE)
    }
  }
  # the runs say how they were made; a dossier described differently since is noted
  if (!is.null(runs$recipe)) {
    now <- run_recipe(d)
    drift <- names(now)[!mapply(identical, now, runs$recipe[names(now)])]
    if (length(drift)) {
      warning("The stored runs were made with other ", paste(drift, collapse = ", "),
              " than the dossier has now; the comparison describes the stored runs. ",
              if (any(startsWith(drift, "deps"))) "Run prepare_versions(d) and run_scenarios(d)"
              else "Run run_scenarios(d)", " to make them again.", call. = FALSE)
    }
  }
  # the runs were captured and timed by this pkgdossier's runner, as described here
  runner <- system.file("runner", "runner.R", package = "pkgdossier", mustWork = TRUE)
  if (!identical(runs$runner, unname(tools::md5sum(runner)))) {
    warning("The stored runs were made by another version of pkgdossier, whose runner may capture steps ",
            "and time their repeats differently; the comparison describes the stored runs. Run ",
            "run_scenarios(d) to make them again.", call. = FALSE)
  }
  plotdir <- function(run) work_path(d, "runs", run, "plots")

  labels <- version_labels(vers)
  news <- read_news(vers$cand$unpacked, vers$base$version, pkg = d$pkg, lib = vers$cand$lib)
  installed_desc <- function(v) {
    f <- file.path(v$lib, d$pkg, "DESCRIPTION")
    if (file.exists(f)) read_desc(f) else list()
  }
  desc_base <- installed_desc(vers$base)
  desc_cand <- installed_desc(vers$cand)
  n_metadata <- 0L
  ns_functions <- union(ra$meta$functions, da$meta$functions)
  parallel_runs <- if (!is.null(runs$plan$overlapped)) any(runs$plan$overlapped %in% TRUE) else isTRUE(runs$workers > 1L)
  # runs reused from an earlier call were made at another time, under another load:
  # ABBA's balance is lost, so their timings are not labelled either
  mixed_calls <- !is.null(runs$plan$batch) && length(unique(runs$plan$batch)) > 1L
  unlabelled <- parallel_runs || mixed_calls
  # runs that competed for the machine have timings, but not ones to label
  opts <- list(tol = tol, min_time = min_time, min_ratio = min_ratio,
               min_timings = if (unlabelled) Inf else min_timings,
               plot_tol = plot_tol, png = has_png,
               plots_base = plotdir("base_a"), plots_cand = plotdir("cand_a"))
  # each version's two runs are compared with each other, with their own plots and no
  # timing labels
  opts$self <- lapply(c(base = "base", cand = "cand"), function(v) {
    utils::modifyList(opts, list(plots_base = plotdir(paste0(v, "_a")), plots_cand = plotdir(paste0(v, "_b")),
                                 min_timings = Inf))
  })
  scen_out <- list()
  rows <- list()
  determinism <- character()
  for (sid in names(ra$scenarios)) {
    sa <- ra$scenarios[[sid]]
    sb <- rb$scenarios[[sid]]
    ta <- da$scenarios[[sid]]
    tb <- db$scenarios[[sid]]
    steps <- list()
    not_run <- list()
    creators <- list()  # object name -> package functions that produced it
    for (st in names(sa$steps)) {
      x <- sa$steps[[st]]
      y <- ta$steps[[st]]
      if (isTRUE(x$not_run) || isTRUE(y$not_run)) {
        not_run[[length(not_run) + 1L]] <- list(
          id = st, label = x$label, code = x$code,
          reason = if (!is.null(x$note)) x$note else if (!is.null(x$eval_expr)) {
            paste0("eval = ", x$eval_expr, " was false", if (!isTRUE(x$not_run) || !isTRUE(y$not_run)) " under one version" else "")
          } else "eval = FALSE"
        )
        next
      }
      rec <- compare_step(x, sb$steps[[st]], y, tb$steps[[st]], opts)
      records <- attr(rec, "runs")
      attr(rec, "runs") <- NULL
      if (!keep_metadata && nrow(rec$diffs)) {
        own <- own_metadata(rec$diffs, desc_base, desc_cand, records)
        if (any(own)) {
          n_metadata <- n_metadata + sum(own)
          rec$own_metadata <- sum(own)
          rec$diffs <- rec$diffs[!own, , drop = FALSE]
          rec$kinds <- unique(rec$diffs$kind)
          if (identical(rec$status, "changed")) rec$status <- step_status(rec$diffs$kind)
        }
      }
      traced <- trace_step(x$code, unique(c(x$class, y$class)), ns_functions, creators)
      creators <- traced$creators
      rec$news_functions <- traced$functions
      rec$news <- news_for_step(news$bullets, rec$news_functions)
      if (nrow(rec$diffs)) {
        # (what is assigned; that of a value the step shows starts with the number of its expression)
        objects <- grep("^#[0-9]", c(x$shapes$path, y$shapes$path), value = TRUE, invert = TRUE)
        rec$diffs$news <- vapply(seq_len(nrow(rec$diffs)), function(k) {
          b <- rank_news(rec$news, rec$diffs$kind[k], rec$diffs$path[k], objects)
          if (length(b)) paste(b, collapse = "\n") else NA_character_
        }, "")
        rec$diffs$no_news <- if (is.null(news$bullets)) NA else !length(rec$news)
      }
      if (isTRUE(rec$unstable$base)) determinism <- c(determinism, paste0(labels$base, " ", sid, "/", st))
      if (isTRUE(rec$unstable$cand)) determinism <- c(determinism, paste0(labels$cand, " ", sid, "/", st))
      if (nrow(rec$diffs)) rows[[length(rows) + 1L]] <- cbind(scenario = sid, step = st, label = x$label, rec$diffs,
                                                               stringsAsFactors = FALSE)
      rec$diffs <- NULL
      steps[[length(steps) + 1L]] <- rec
    }
    steps <- attribute_problems(steps)
    scen_out[[length(scen_out) + 1L]] <- list(id = sid, title = sa$title, source = sa$source,
                                              notes = sa$notes, steps = steps, not_run = not_run)
  }
  if (api) {
    ad <- api_diff(ra$meta$api, da$meta$api)
    if (!is.null(ad)) {
      ad$news <- vapply(ad$step, function(fn) {
        b <- news_for_step(news$bullets, fn)
        if (length(b)) paste(b, collapse = "\n") else NA_character_
      }, "", USE.NAMES = FALSE)
      ad$no_news <- if (is.null(news$bullets)) NA else is.na(ad$news)
      rows[[length(rows) + 1L]] <- ad
    }
  }
  diffs <- if (length(rows)) do.call(rbind, rows) else empty_diffs()
  diffs <- diffs[order(diffs$severity, match(diffs$scenario, names(ra$scenarios))), , drop = FALSE]
  rownames(diffs) <- NULL
  accepted <- apply_accept(diffs, accept, tol, min_ratio)
  diffs <- accepted$diffs

  structure(list(
    meta = list(
      pkg = d$pkg, labels = labels, base = ra$meta, cand = da$meta,
      provenance = vers, order = runs$order %||% d$order, reps = runs$reps, runs = runs$plan,
      runs_base = c(ra$meta$started, rb$meta$started),
      runs_cand = c(da$meta$started, db$meta$started),
      load_before = runs$load_before, load_after = runs$load_after,
      missing_packages = runs$missing, own_metadata = n_metadata, workers = runs$workers %||% 1L,
      parallel_runs = parallel_runs, mixed_calls = mixed_calls,
      determinism_checked = two, determinism_failures = determinism,
      news = list(file = news$file, note = news$note,
                  bullets = if (is.null(news$bullets)) NULL else news$bullets),
      coverage = coverage(scen_out, ra$meta$api, da$meta$api, news$bullets, diffs),
      api_checked = api && !is.null(ra$meta$api) && !is.null(da$meta$api),
      accept = accepted$info,
      tol = tol, min_time = min_time, min_ratio = min_ratio, min_timings = min_timings, plot_tol = plot_tol,
      timing_unlabelled = if (unlabelled) 0L else sum(unlist(lapply(scen_out, function(s) vapply(s$steps, function(r) {
        !isTRUE(r$time$base$single) && !isTRUE(r$time$cand$single) &&
          min(r$time$base$n, r$time$cand$n) < min_timings
      }, logical(1))))),
      timing_not_repeated = sum(unlist(lapply(scen_out, function(s) {
        vapply(s$steps, function(r) !is.null(r$not_repeated), logical(1))
      }))),
      plot_pixels = has_png,
      compared = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"),
      pkgdossier_version = as.character(utils::packageVersion("pkgdossier"))
    ),
    scenarios = scen_out,
    differences = diffs,
    work = d$work,
    dossier = d
  ), class = "pkgdossier_comparison")
}

difference_kinds <- function() {
  k <- c(unstable = 0L, error_new = 1L, field_removed = 1L, condition_class_changed = 2L,
         value_moved = 2L, warning_new = 2L, output_changed = 3L, plot_changed = 3L,
         slower = 3L, faster = 3L, warning_gone = 4L, field_added = 4L, error_fixed = 4L,
         api_kinds())
  k[order(k)]
}

empty_diffs <- function() {
  data.frame(scenario = character(), step = character(), label = character(),
             kind = character(), severity = integer(), path = character(),
             base = character(), cand = character(), rel_change = numeric(),
             detail = character(), lines = character(), news = character(), no_news = logical(),
             accepted = logical(), accepted_reason = character(), stringsAsFactors = FALSE)
}

version_labels <- function(vers) {
  b <- vers$base$version
  c <- vers$cand$version
  if (identical(b, c)) list(base = paste(b, "(baseline)"), cand = paste(c, "(candidate)")) else list(base = b, cand = c)
}

# One step: the record the report shows, plus its labelled differences.
compare_step <- function(x, x2, y, y2, opts) {
  # (a run of an earlier version can hold an error's message of several strings, or of none, as it was)
  one_text <- function(r) {
    if (!is.null(r$error) && length(r$error) != 1L) r$error <- paste(r$error, collapse = "\n")
    r
  }
  runs <- same_names(name_shown(list(one_text(x), one_text(x2), one_text(y), one_text(y2))), opts$tol)
  x <- runs[[1L]]
  x2 <- runs[[2L]]
  y <- runs[[3L]]
  y2 <- runs[[4L]]
  rows <- list()
  # `lines` is the change as a small diff, where `cand` does not say what changed
  add <- function(kind, path = NA_character_, base = NA_character_, cand = NA_character_,
                  rel = NA_real_, detail = NA_character_, lines = text_lines(base, cand)) {
    rows[[length(rows) + 1L]] <<- list(kind = kind, path = path, base = base, cand = cand, rel_change = rel,
                                       detail = detail, lines = lines)
  }
  # (one table made at the end: a step can have thousands of differences)
  as_table <- function(rows) {
    text <- function(field) vapply(rows, function(r) as.character(r[[field]]), "")
    data.frame(kind = text("kind"), severity = unname(difference_kinds()[text("kind")]), path = text("path"),
               base = text("base"), cand = text("cand"),
               rel_change = vapply(rows, function(r) as.numeric(r$rel_change), 0),
               detail = text("detail"), lines = text("lines"), stringsAsFactors = FALSE)
  }
  noise <- list(base = run_noise(x, x2, self_opts(opts, "base")), cand = run_noise(y, y2, self_opts(opts, "cand")))
  # what differs between the two runs of either version
  quiet <- function(part) unique(unlist(lapply(noise, `[[`, part)))
  rec <- list(
    id = x$id, kind = x$kind, label = x$label, code = x$code, note = x$note,
    error = list(base = x$error, cand = y$error),
    error_class = list(base = x$error_class, cand = y$error_class),
    warnings = list(base = x$warnings, cand = y$warnings),
    transcript = list(base = x$transcript, cand = y$transcript),
    time = list(base = pool_times(x, x2), cand = pool_times(y, y2)),
    unstable = list(base = is_noisy(noise$base), cand = is_noisy(noise$cand)),
    capped = list(base = x$capped, cand = y$capped)
  )
  if (rec$unstable$base || rec$unstable$cand) {
    # without where the differing lines are (`lines`), which only this function reads
    rec$noise <- lapply(noise, function(z) if (is_noisy(z)) z[names(z) != "lines"])
  }
  # why a timed step was not repeated; then both versions are timed by their captured
  # runs, so that neither is timed by repeats the other lacks
  not_repeated <- list(base = x$not_repeated %||% x2$not_repeated, cand = y$not_repeated %||% y2$not_repeated)
  if (!is.null(not_repeated$base) || !is.null(not_repeated$cand)) {
    rec$not_repeated <- not_repeated
    captured <- function(r) if (is.null(r)) r else utils::modifyList(r, list(reps = NULL))
    rec$time <- list(base = pool_times(captured(x), captured(x2)), cand = pool_times(captured(y), captured(y2)))
  }
  rec$time$ratio <- rec$time$cand$elapsed / rec$time$base$elapsed
  rec$time$cpu_ratio <- rec$time$cand$cpu / rec$time$base$cpu
  if (!identical(x$transcript, y$transcript)) rec$transcript_diff <- line_diff(x$transcript, y$transcript)
  if (length(x$printed) || length(y$printed)) {
    rec$printed_diff <- line_diff(x$printed, y$printed)
    rec$printed_same <- identical(x$printed, y$printed)
  }
  if (!is.null(x$values) && !is.null(y$values)) {
    # (runs made before shapes were recorded have none)
    has_shapes <- !is.null(x$shapes) && !is.null(y$shapes)
    shape_changed <- if (has_shapes) shape_diff(x$shapes, y$shapes, quiet("shapes"),
                                                c(setdiff(x$struct, y$struct), setdiff(y$struct, x$struct)))
    rec$values <- moved_values(list(x$values, x2$values), list(y$values, y2$values), lapply(noise, `[[`, "values"),
                               opts$tol, resized_objects(shape_changed, x$shapes, y$shapes))
    # (what only a rule needs is for the table of differences)
    texts <- rec$values$texts
    rec$values$texts <- NULL
    if (has_shapes) rec$values$shape_changed <- lapply(shape_changed, utils::head, 4L)
  }
  if (!is.null(x$struct) && !is.null(y$struct)) {
    only_in <- function(r, s) {
      lost <- c(setdiff(r$struct, s$struct), lost_columns(r$shapes, s$shapes))
      setdiff(lost, c(quiet("elements"), in_skipped(lost, r$shapes, s$shapes)))
    }
    rec$struct <- list(only_base = only_in(x, y), only_cand = only_in(y, x))
  }
  nb <- length(x$files)
  nc <- length(y$files)
  # when both versions draw as many images, those whose drawing differs between the two
  # runs of either version are left out (`skip`), and the others are compared
  skip <- if (nb == nc) sort(unique(unlist(lapply(noise, `[[`, "plot_images")))) else integer()
  keep <- setdiff(seq_len(nb), skip)
  if (nb || nc) {
    same_images <- if (length(skip)) identical(x$plot_md5[keep], y$plot_md5[keep]) else
      identical(x$plot_md5, y$plot_md5)
    rec$plot <- list(
      changed = !same_images,
      files_base = file.path(opts$plots_base, x$files),
      files_cand = file.path(opts$plots_cand, y$files),
      w = x$w, h = x$h
    )
    if (any(unlist(lapply(noise, `[`, c("plot", "plot_count"))))) rec$plot$unstable <- TRUE
    # (the share of each image compared, in order)
    if (rec$plot$changed && opts$png && nb == nc) {
      rec$plot$pixel_share <- mapply(pixel_share, rec$plot$files_base[keep], rec$plot$files_cand[keep],
                                     USE.NAMES = FALSE)
      if (all(!is.na(rec$plot$pixel_share)) && max(rec$plot$pixel_share) <= opts$plot_tol) {
        rec$plot$changed <- FALSE
        rec$plot$below_tol <- TRUE
      }
    }
  }

  finish <- function(status) {
    rec$status <- status
    rec$diffs <- if (length(rows)) as_table(rows) else
      empty_diffs()[, setdiff(names(empty_diffs()), c("scenario", "step", "label", "accepted", "accepted_reason"))]
    rec$kinds <- unique(rec$diffs$kind)
    # (for own_metadata(): the records with the paths of the differences)
    attr(rec, "runs") <- list(x, y)
    rec
  }

  if (rec$unstable$base || rec$unstable$cand) {
    # when one run errors, does not run the step or does not run it to its end, and the
    # other does, nothing in the step can be compared. `cand` says so, and how the
    # candidate's runs ended: who accepts a step because its numbers are random, or because
    # the baseline fails now and then, has not accepted that the candidate fails
    whole <- isFALSE(noise$base$outcome) || isFALSE(noise$cand$outcome)
    state <- function(z, unstable, error) {
      one <- c(errors = "fails in one of its runs", runs = "not run in one of its runs",
               ends = "cut short in one of its runs")
      if (isFALSE(z$outcome)) one[[z$outcome_why]] else if (whole && !is.null(error)) "fails in each run" else
        if (unstable) "differs between runs" else "stable"
    }
    add("unstable", base = state(noise$base, rec$unstable$base, x$error),
        cand = paste0(state(noise$cand, rec$unstable$cand, y$error), if (whole) ", not compared"),
        detail = noise_detail(noise$base, noise$cand))
    if (whole) return(finish("unstable"))
  }
  wb <- x$warnings %||% character()
  wc <- y$warnings %||% character()
  warned <- list(wb, (x2 %||% x)$warnings, wc, (y2 %||% y)$warnings)
  new_warnings <- lone_warnings(warned, 3L, quiet("warnings"))
  gone_warnings <- lone_warnings(warned, 1L, quiet("warnings"))
  # a new text says it all, but for a number in it that differs from run to run
  new_text <- function(text, held) if (identical(text, held)) text_lines(NA, text) else small_diff(NA, held)
  # a condition whose class differs between the two runs of a version
  class_noise <- quiet("classes")
  streams <- list(c("console", "transcript"), c("printed", "printed"))
  # the lines of a stream that only one version prints
  told_in <- function(s) told_rows(lapply(list(x, x2 %||% x, y, y2 %||% y), `[[`, s[2]), opts$tol)
  # a changed class says nothing without the condition's message
  class_change <- function(path, message, b, c) {
    b <- class_str(b)
    c <- class_str(c)
    add("condition_class_changed", path = path, base = b, cand = c, detail = message,
        lines = small_diff(paste0(b, ": ", message), paste0(c, ": ", message)))
  }

  eb <- x$error
  ec <- y$error
  if (!is.null(eb) || !is.null(ec)) {
    if (!is.null(eb) && !is.null(ec)) {
      if (identical(eb, ec) && !identical(x$error_class, y$error_class) && !eb %in% class_noise) {
        class_change("error", eb, x$error_class, y$error_class)
      }
      # R stopping, a time limit or pkgdossier failing to capture under one version
      # only is a change, even where the other version errors too
      broke <- function(cls) any(startsWith(cls %||% character(), "pkgdossier_"))
      if (broke(y$error_class) && !broke(x$error_class)) {
        add("error_new", path = "error", base = eb, cand = ec,
            detail = "errors under both versions, but under the candidate the step did not run to its error")
        return(finish("error_new"))
      }
      if (broke(x$error_class) && !broke(y$error_class)) {
        add("error_fixed", path = "error", base = eb, cand = ec,
            detail = "errors under both versions, but under the baseline the step did not run to its error")
        return(finish("error_fixed"))
      }
      return(finish("error_both"))
    }
    if (!is.null(ec)) {
      message <- line_keys(list(NULL, NULL, ec, y2$error %||% ec), NULL)[[3L]]$held
      add("error_new", path = "error", cand = ec, detail = class_str(y$error_class), lines = new_text(ec, message))
      return(finish("error_new"))
    }
    # what the step gives now is compared with nothing, so `lines` shows it beside the error:
    # what it prints and warns, and how many images it draws
    message <- line_keys(list(eb, x2$error %||% eb, NULL, NULL), opts$tol)[[1L]]$held
    add("error_fixed", path = "error", base = eb, detail = class_str(x$error_class),
        lines = paste(c(small_diff(message, NA), changed_text(unlist(lapply(streams, told_in), recursive = FALSE)),
                        if (length(gone_warnings$held)) small_diff(gone_warnings$held, NA),
                        if (length(new_warnings$held)) small_diff(NA, new_warnings$held),
                        if (nb != nc && !any(quiet("plot_count"))) small_diff(NA, paste(nc, "image(s)"))),
                      collapse = "\n"))
    return(finish("error_fixed"))
  }

  # errors a chunk with error = TRUE shows are in its console output, and compared
  # there; a changed class is noted here
  if (length(x$shown_errors) || length(y$shown_errors)) rec$expected_error <- TRUE
  for (k in seq_along(x$shown_errors)) {
    j <- match(x$shown_errors[k], y$shown_errors)
    if (!is.na(j) && !identical(x$shown_error_classes[[k]], y$shown_error_classes[[j]]) &&
        !x$shown_errors[k] %in% class_noise) {
      class_change("error", x$shown_errors[k], x$shown_error_classes[[k]], y$shown_error_classes[[j]])
    }
  }

  for (k in seq_along(new_warnings$text)) {
    add("warning_new", path = "warning", cand = new_warnings$text[k],
        lines = new_text(new_warnings$text[k], new_warnings$held[k]))
  }
  for (k in seq_along(gone_warnings$text)) {
    add("warning_gone", path = "warning", base = gone_warnings$text[k], lines = small_diff(gone_warnings$held[k], NA))
  }
  for (w in intersect(wb, wc)) {
    cb <- x$warning_classes[[match(w, wb)]]
    cc <- y$warning_classes[[match(w, wc)]]
    if (!identical(cb, cc) && !w %in% class_noise) class_change("warning", w, cb, cc)
  }

  # output whose only change is printed numbers within tol is counted, not labelled:
  # optimiser noise shows in the last printed digit while the values are unchanged.
  # Lines that differ between the two runs of a version are left out (real_changes()),
  # and with two runs per version a change must also show between the second runs, as
  # a number must move between every pair of runs: what the second runs do not show
  # (numbers that straddle tol, lines the diff of the first runs could not tell from
  # noise) is counted as digits or as noise. A changed line that each version prints
  # alike in both its runs is kept all the same (steady_change()): the diff of the
  # second runs can put it beside a noisy line of its form and so miss it.
  for (s in streams) {
    if (is.null(rec[[paste0(s[2], "_diff")]]) || (s[1] == "printed" && !isFALSE(rec$printed_same))) next
    all_changed <- real_changes(rec[[paste0(s[2], "_diff")]], line_view(noise$base, s[1], "a"),
                                line_view(noise$cand, s[1], "a"))
    changed <- beyond_tol(all_changed, opts$tol)
    found <- if (length(changed)) "changed" else if (length(all_changed)) "digits_only" else "noise_only"
    if (found == "changed" && !is.null(x2) && !is.null(y2) &&
        !(identical(x2[[s[2]]], x[[s[2]]]) && identical(y2[[s[2]]], y[[s[2]]]))) {
      again <- real_changes(line_diff(x2[[s[2]]], y2[[s[2]]]), line_view(noise$base, s[1], "b"),
                            line_view(noise$cand, s[1], "b"))
      if (!length(beyond_tol(again, opts$tol))) {
        steady <- Filter(function(r) steady_change(r, x[[s[2]]], x2[[s[2]]], y[[s[2]]], y2[[s[2]]]), changed)
        if (length(steady)) {
          changed <- steady
        } else {
          found <- if (length(beyond_tol(changed, Inf))) "noise_only" else "digits_only"
        }
      }
    }
    if (found == "changed") {
      # (none where the same lines come in another order, or a time counts as changed by chance)
      told <- told_in(s)
      if (!length(told)) told <- changed
      add("output_changed", path = s[1], detail = diff_detail(told),
          base = first_change(told, 2L), cand = first_change(told, 3L), lines = changed_text(told))
    } else {
      rec[[paste0(s[2], "_", found)]] <- TRUE
    }
  }

  v <- rec$values
  if (!is.null(v)) {
    for (r in v$changed) add("value_moved", path = r[[1]], base = fmt_num(r[[2]], opts$tol),
                             cand = fmt_num(r[[3]], opts$tol), rel = rel_change(r[[2]], r[[3]]))
    # (a string that became or stopped being NA is shown as a number is)
    for (r in v$text_changed) add("value_moved", path = r[[1]], base = r[[2]] %|NA% "NA", cand = r[[3]] %|NA% "NA",
                                  detail = if (is_version(r[[1]], x$shapes)) "version" else "text")
    for (r in shape_changed) {
      add("value_moved", path = r[[1]], base = r[[2]], cand = r[[3]], detail = r[[4]],
          lines = paste(c(r[[5]], texts[[r[[1]]]]), collapse = "\n"))
    }
  }
  if (!is.null(rec$struct)) {
    for (p in rec$struct$only_base) add("field_removed", path = p)
    for (p in rec$struct$only_cand) add("field_added", path = p)
  }
  if (isTRUE(rec$plot$changed)) {
    # a different number of images is compared when each version's runs agree on it;
    # with as many images, those whose drawing differs between runs were left out above
    if (nb != nc && !any(unlist(lapply(noise, `[[`, "plot_count")))) {
      add("plot_changed", path = "plot", base = paste(nb, "image(s)"), cand = paste(nc, "image(s)"),
          detail = "different number of images")
    } else if (nb == nc) {
      add("plot_changed", path = "plot", base = paste(nb, "image(s)"), cand = paste(nc, "image(s)"),
          detail = plot_detail(rec$plot$pixel_share, skip))
    }
  }

  tb <- rec$time$base
  tc <- rec$time$cand
  half_tick <- 0.005  # timings come in ticks of about 10 ms on Windows; equal ticks are not a gap
  if (!tb$single && !tc$single && min(tb$n, tc$n) >= opts$min_timings &&
      max(tb$elapsed, tc$elapsed) >= opts$min_time) {
    ratio <- tc$elapsed / tb$elapsed
    # a median of zero (under the timer's resolution) has no meaningful ratio
    rel <- if (is.finite(ratio)) ratio - 1 else NA_real_
    detail <- sprintf("%s over %d and %d timings",
                      if (is.finite(ratio) && ratio > 0) sprintf("median x%.2f", ratio) else "median from or to 0 s",
                      tb$n, tc$n)
    kind <- if (tc$min > tb$max + half_tick && ratio >= opts$min_ratio) "slower" else
      if (tc$max < tb$min - half_tick && ratio <= 1 / opts$min_ratio) "faster"
    if (!is.null(kind)) {
      # (a rule compares the ratio of the two times, for which a short one needs all its digits)
      sec <- function(s) paste(format(signif(s, 3L), scientific = FALSE, decimal.mark = "."), "s")
      add(kind, path = "time", base = fmt_sec(tb$elapsed), cand = fmt_sec(tc$elapsed), rel = rel, detail = detail,
          lines = small_diff(sec(tb$elapsed), sec(tc$elapsed)))
    }
  }
  finish(step_status(vapply(rows, function(r) r$kind[1], "")))
}

# The records of a step's `runs` (NULL for a run there is none of) with the values that it shows called
# by the same names. The runner calls each by the number of its expression (`#4$est[b]`), as a value that
# one version shows can be one that the other returns invisibly. Here they are `#1`, `#2`, ..., without
# those that are NULL in every run, and an only one has no name (`est[b]`), unless the step assigns an
# object that has the name of one of its elements. A value is left out that is an object the step assigns,
# the same in every run that shows it, as that object is compared; and so are the element names (`struct`)
# of a value that some run does not show, as they are not gone. (A run of an earlier version has no
# `shown`, and its values their names.)
name_shown <- function(runs) {
  shown <- Filter(length, lapply(runs, `[[`, "shown"))
  if (!length(shown)) return(runs)
  number <- function(p) {
    to <- attr(regexpr("^#[0-9]+", p), "match.length")
    list(of = as.integer(ifelse(to > 0L, substr(p, 2L, to), NA)), rest = substring(p, pmax(to, 0L) + 1L))
  }
  named <- sort(unique(unlist(lapply(shown, function(s) s$at[!s$null]))))
  assigned <- vapply(named, function(n) {
    same_as <- unlist(lapply(shown, function(s) s$same_as[s$at %in% n]), recursive = FALSE)
    length(Reduce(intersect, same_as)) > 0L
  }, NA)
  everywhere <- Reduce(intersect, lapply(shown, `[[`, "at"))
  # (the value itself is `(value)`, as in `(value): 3 values in an object of length 1` of `capped`)
  bare <- function(rest) ifelse(grepl("^(:|$)", rest), paste0("(value)", rest), sub("^[$@]", "", rest))
  paths <- lapply(runs, function(r) number(as.character(r$shapes$path)))
  own <- unlist(lapply(paths, function(p) p$rest[is.na(p$of)]))
  alone <- length(named) == 1L && !any(unlist(lapply(paths, function(p) bare(p$rest[!is.na(p$of)]))) %in% own)
  # the paths `p` by their new names, NA for those left out (an object can be called `#1`, too)
  rename <- function(p, which = named[!assigned]) {
    n <- number(p)
    k <- which(n$of %in% unlist(lapply(shown, `[[`, "at")))
    to <- if (alone) bare(n$rest[k]) else paste0("#", match(n$of[k], named), n$rest[k])
    p[k] <- ifelse(n$of[k] %in% which, to, NA)
    p
  }
  lapply(runs, function(r) {
    if (is.null(r$shown)) return(r)
    r$values$path <- rename(r$values$path)
    r$values <- r$values[!is.na(r$values$path), , drop = FALSE]
    r$shapes$path <- rename(r$shapes$path)
    keep <- which(!is.na(r$shapes$path))
    r$shapes <- lapply(r$shapes, `[`, keep)
    r$shapes$path <- number_duplicate_paths(r$shapes$path)  # (as an element can be called `(value)`)
    r$shapes$table <- match(r$shapes$table, keep)
    r$struct <- as.character(stats::na.omit(rename(r$struct, intersect(named[!assigned], everywhere))))
    r$capped <- as.character(stats::na.omit(rename(r$capped)))
    r$shown <- NULL
    r
  })
}

# The records of a step's `runs` (from name_shown()) with the same names in every run for the rows of
# a table, the elements of a vector and the rows and columns of a matrix, by which values are matched.
# The runner names them as it sees one run at a time, so that they can differ where the rows are the
# same ones:
# - the rows of a table are named by all its columns of text where no single one tells them apart, so
#   also by one that holds a result (stars, an interval) or that only one version has. They get names
#   of the columns that every run has (rows_by_text());
# - what has another name, or a name in one version only, gets the baseline's in the paths of the
#   candidate's values (paired_names()). `keys` stay, so that shape_diff() reports the change.
# Names that differ between the two runs of a version are left as they are, as they are unstable.
same_names <- function(runs, tol) {
  has <- which(!vapply(runs, function(r) is.null(r$shapes$table), NA))
  if (!all(c(1L, 3L) %in% has) || isTRUE(runs[[1L]]$matched)) return(runs)
  cand <- which(has > 2L)
  places <- function() do.call(cbind, lapply(runs[has], function(r) match(runs[[1L]]$shapes$path, r$shapes$path)))
  at <- places()
  for (i in seq_len(NROW(at))) {
    if (anyNA(at[i, ])) next
    keys_now <- function() lapply(seq_along(has), function(k) runs[[has[k]]]$shapes$keys[[at[i, k]]])
    keys <- keys_now()
    if (any(vapply(keys, anyNA, NA))) next
    size <- vapply(seq_along(has), function(k) runs[[has[k]]]$shapes$size[at[i, k]], "")
    is_table <- all(grepl(" rows?$", size))
    if (length(unique(keys)) == 1L) {
      if (is_table) runs[has] <- names_shown(runs[has], at[i, ], keys[[1L]])
      next
    }
    paths <- if (is_table) lapply(runs[has], function(r) r$shapes$path)
    if (is_table) runs[has] <- rows_by_text(runs[has], at[i, ], has, tol)
    keys <- keys_now()
    steady <- length(unique(keys[-cand])) == 1L && length(unique(keys[cand])) == 1L
    if (steady && length(unique(size)) == 1L && !is.na(size[1L]) && is.na(runs[[1L]]$shapes$sep[i])) {
      runs[has] <- paired_names(runs[has], at[i, ], cand, tol)
    }
    # (what is in the rows can have other paths now)
    if (is_table && !identical(paths, lapply(runs[has], function(r) r$shapes$path))) at <- places()
  }
  # (run_noise() compares two of them with each other, which has to give the same paths)
  lapply(runs, function(r) {
    if (is.null(r)) return(r)
    if (length(r$added)) r$values <- do.call(rbind, c(list(r$values), r$added))
    r$added <- NULL
    r$matched <- TRUE
    r
  })
}

# The records `runs` (those of the runs `has`, of 1 to 4) with the rows of a table, the object number `at[k]`
# of the k-th, named by the columns of text that all of them have: by one, or the first few, of these
# that tell the rows apart in each and give more rows of the baseline and the candidate the same names
# than have them now. As a column can also just number the rows, or hold a result, more of the other
# values have to be the same by it, and no fewer between the two runs of a version.
rows_by_text <- function(runs, at, has, tol) {
  keys <- Map(function(r, i) r$shapes$keys[[i]], runs, at)
  if (any(lengths(keys) == 0L)) return(runs)
  columns <- text_columns(runs, at)
  if (!length(columns)) return(runs)
  cells <- Map(function(r, i, key) table_cells(r, i, key), runs, at, keys)
  # (the text of the column that names the rows by itself is in the names only)
  texts <- Map(function(v, key) lapply(columns, function(column) {
    k <- which(v$column == paste0(column, "[\r]"))
    if (!length(k)) return(key)
    text <- v$text[k][match(seq_along(key), v$row[k])]
    ifelse(is.na(text), "<NA>", text)
  }), cells, keys)
  first <- lapply(seq_along(columns), function(n) {
    lapply(texts, function(t) do.call(paste, c(unname(t[seq_len(n)]), sep = "|")))
  })
  apart <- function(by) all(vapply(by, anyDuplicated, 0L) == 0L)
  base <- 1L
  cand <- match(3L, has)
  shared <- function(by) sum(by[[base]] %in% by[[cand]])
  to <- c(utils::head(Filter(apart, first), 1L),
          Filter(apart, lapply(seq_along(columns), function(n) lapply(texts, `[[`, n))))
  now <- shared(keys)
  to <- Filter(function(by) shared(by) > now, to)
  if (!length(to)) return(runs)
  # how many cells are the same in the k-th and the l-th record, but for the columns of text
  alike <- function(by, k, l) {
    v <- cells[[k]]
    w <- cells[[l]]
    v <- v[!v$column %in% sprintf("%s[\r]", columns), ]
    j <- match(paste(v$column, match(by[[k]], by[[l]])[v$row], sep = "\r"), paste(w$column, w$row, sep = "\r"))
    same_cells(v, w[j, ], !is.na(j), tol)[1L]
  }
  pairs <- Filter(function(p) all(p %in% has), list(c(3L, 1L), 1:2, 3:4))
  score <- function(by) vapply(pairs, function(p) alike(by, match(p[1L], has), match(p[2L], has)), 0)
  before <- score(keys)
  scores <- lapply(to, score)
  good <- which(vapply(scores, function(s) {
    all(s[-1L] >= before[-1L]) && (s[1L] > before[1L] || s[1L] == before[1L] && now == 0L)
  }, NA))
  if (!length(good)) return(runs)
  # (of those with as many, the one that gives more rows a common name)
  to <- to[[good[order(-vapply(scores[good], `[`, 0, 1L), -vapply(to[good], shared, 0))[1L]]]]
  Map(function(r, i, key, name, v) {
    if (!identical(key, name)) r <- renamed(r, i, key, name)
    r$shapes$keys[[i]] <- name
    # (also in a record that has the names already: the column can have named the rows of only some)
    by <- columns[!sprintf("%s[\r]", columns) %in% v$column]
    if (length(by)) with_text(r, by[1L], name, key) else r
  }, runs, at, keys, to, cells)
}

# The records `runs` of a table whose rows have the same names in each, `keys`, with the text of the column
# that gave them, where it is another one than in the other runs: it is in the names only.
names_shown <- function(runs, at, keys) {
  if (!length(keys)) return(runs)
  columns <- text_columns(runs, at)
  if (length(columns) < 2L) return(runs)
  hidden <- lapply(runs, function(r) {
    columns[!vapply(sprintf("%s[%s]", columns, keys[1L]), function(path) any(r$values$path == path), NA)]
  })
  if (length(unique(hidden)) == 1L) return(runs)
  Map(function(r, column) if (length(column) == 1L) with_text(r, column, keys, keys) else r, runs, hidden)
}

# The values in a table, the object number `i` of the record `r`, whose rows are called `keys`: in which row
# each is, and its path with a mark for the row's name (`column`).
table_cells <- function(r, i, keys) {
  at <- row_parts(r$values$path, r$shapes, i, keys)
  data.frame(at = at$which, row = at$row, column = sprintf("%s\r%s", at$start, at$end), value = r$values$value[at$which],
             text = r$values$text[at$which], stringsAsFactors = FALSE)
}

# The plain columns of text that a table has in all of `runs` (it is the object number `at[k]` of the k-th).
text_columns <- function(runs, at) {
  Reduce(intersect, Map(function(r, i) {
    r$shapes$path[r$shapes$table %in% i & r$shapes$class %in% c("character", "factor", "ordered/factor")]
  }, runs, at))
}

# The record `r` with the text of the column of a table that named its rows by itself, which was in their
# names only (`text`), to be added to its values, now that the rows are called `name`.
with_text <- function(r, column, name, text) {
  text[text %in% "<NA>"] <- NA
  text[!is.na(text) & nchar(text) > 120L] <- long_string()
  r$added[[length(r$added) + 1L]] <- data.frame(path = sprintf("%s[%s]", column, name), value = NA_real_, text = text,
                                                stringsAsFactors = FALSE)
  r
}

# The records `runs`, of which those of the candidate (`cand`) have the baseline's names, in the paths of their
# values, for the rows, columns or elements of an object (the one number `at[k]` of the k-th record), as
# paired() finds them in the first of each version. An object with all of its names so is marked in the
# candidate's shapes (`paired`).
paired_names <- function(runs, at, cand, tol) {
  base <- runs[[1L]]
  i <- at[1L]
  one <- cand[1L]
  s <- base$shapes
  a <- s$keys[[i]]
  b <- runs[[one]]$shapes$keys[[at[one]]]
  if (grepl(" rows?$", s$size[i])) {
    v <- table_cells(base, i, a)
    w <- table_cells(runs[[one]], at[one], b)
    informative <- told_apart(v, v$column)
    in_base <- paste(v$column, v$row, sep = "\r")
    count <- function(of, rows) {
      k <- which(w$row %in% rows)
      j <- match(paste(w$column[k], of[w$row[k]], sep = "\r"), in_base)
      same_cells(v[j, ], w[k, ], informative[j], tol)
    }
    # (a column that names the rows by itself has its text in the names only)
    columns <- text_columns(runs, at)
    names_a <- columns[!sprintf("%s[\r]", columns) %in% v$column]
    names_b <- columns[!sprintf("%s[\r]", columns) %in% w$column]
    of <- paired(a, b, count, numbers = c(!length(names_a), !length(names_b)))
    # (rows_by_text() can have added it)
    not_added <- function(r, columns, key) {
      added <- if (length(r$added)) r$added[[length(r$added)]]$path
      columns[!sprintf("%s[%s]", columns, key) %in% added]
    }
    hidden_a <- not_added(base, names_a, a[1L])
    hidden_b <- not_added(runs[[one]], names_b, b[1L])
    to <- ifelse(is.na(of), b, a[of])
    if (!identical(to, b)) runs[cand] <- Map(renamed, runs[cand], at[cand], list(b), list(to))
    if (!anyNA(of)) {
      only_a <- setdiff(hidden_a, hidden_b)
      only_b <- setdiff(hidden_b, hidden_a)
      if (length(only_a)) runs[-cand] <- lapply(runs[-cand], with_text, only_a[1L], a, a)
      if (length(only_b)) runs[cand] <- lapply(runs[cand], with_text, only_b[1L], to, b)
    }
  } else {
    cells <- cell_places(base, i)
    others <- Map(cell_places, runs[cand], at[cand])
    if (is.null(cells) || any(vapply(others, is.null, NA))) return(runs)
    v <- base$values[cells, ]
    w <- runs[[one]]$values[others[[1L]], ]
    nr <- nrow(cells)
    row <- c(row(cells))
    col <- c(col(cells))
    informative <- told_apart(v, col)
    count_cells <- function(rows, cols, which) {
      k <- which(which)
      j <- (cols[col[k]] - 1L) * nr + rows[row[k]]
      same_cells(v[j, ], w[k, ], informative[j], tol)
    }
    vector <- grepl("^length", s$size[i])
    names_a <- if (vector) list(rows = a) else axis_names(a, dim(cells))
    names_b <- if (vector) list(rows = b) else axis_names(b, dim(cells))
    cols <- partners(names_a$cols, names_b$cols, ncol(cells))
    rows <- paired(names_a$rows, names_b$rows, function(of, which) count_cells(of, cols, row %in% which), nr)
    cols <- paired(names_a$cols, names_b$cols, function(of, which) {
      count_cells(ifelse(is.na(rows), partners(names_a$rows, names_b$rows, nr), rows), of, col %in% which)
    }, ncol(cells))
    of <- c(rows, cols)
    to <- (cols[col] - 1L) * nr + rows[row]
    k <- which(!is.na(to))
    runs[cand] <- Map(function(r, places) {
      r$values$path[places[k]] <- base$values$path[cells[to[k]]]
      r
    }, runs[cand], others)
  }
  if (!anyNA(of)) {
    runs[cand] <- Map(function(r, k) {
      r$shapes$paired <- c(r$shapes$paired, r$shapes$path[k])
      r
    }, runs[cand], at[cand])
  }
  runs
}

# Which of the baseline's rows (or elements, or columns) each of the candidate's `n` is, where they are
# called `a` and `b` (NULL without names): the one of its name, and of those without one the one in the
# same place among them, if most of what they hold is the same: a term with another label, not another
# term in its place (NA then). Where only one version has names, it is the one in the same place.
# `numbers` says in which version no text names the rows of a table, which are called by their numbers, or
# by those they had in the table they were taken from. If one version has numbered them anew, they are
# matched by their places where more is the same so. `count(of, which)` says how many cells of the rows
# `which` are the same, and of how many.
paired <- function(a, b, count, n = length(b), numbers = c(FALSE, FALSE)) {
  places <- as.character(seq_len(n))
  anew <- function(keys, version) is.null(keys) || numbers[version] && identical(keys, places)
  of <- partners(a, b, n)
  if (is.null(a) != is.null(b)) return(seq_len(n))
  new <- which(!(b %||% places) %in% (a %||% places))
  if (!length(new)) return(of)
  if (anew(a, 1L) != anew(b, 2L)) {
    # (names that are no numbers say nothing of a place)
    if (any(grepl("[^0-9]", c(a, b))) || count(seq_len(n), seq_len(n))[1L] > count(of, seq_len(n))[1L]) return(seq_len(n))
  }
  cells <- count(of, new)
  if (cells[2L] == 0L || 2L * cells[1L] < cells[2L]) of[new] <- NA
  of
}

partners <- function(a, b, n) {
  of <- match(b %||% as.character(seq_len(n)), a %||% as.character(seq_len(n)))
  of[is.na(of)] <- setdiff(seq_len(n), of)
  of
}

# How many of the values `v` and `w`, rows of the values of two runs, are the same, and of how many: of
# those that `informative` is TRUE for.
same_cells <- function(v, w, informative, tol) {
  k <- which(informative & !(is.na(v$value) & is.na(v$text) & is.na(w$value) & is.na(w$text)))
  a <- v$value[k]
  b <- w$value[k]
  same <- a == b | abs(a - b) <= pmax(tol * abs(a), 1e-10) | v$text[k] == w$text[k]
  c(sum(same, na.rm = TRUE), length(k))
}

# Whether no other row has the value in its column: what all rows have, as the number of cases, does
# not tell which row one is.
told_apart <- function(v, column) {
  cell <- paste(column, signif(v$value, 6L), v$text, sep = "\r")
  !(duplicated(cell) | duplicated(cell, fromLast = TRUE))
}

# Where the values of a vector, a matrix or a column that is a matrix are among those of the record `r`,
# as a matrix of their places; NULL if not all are there. (`i` is the number of the object.)
cell_places <- function(r, i) {
  s <- r$shapes
  size <- as.numeric(regmatches(s$size[i], gregexpr("[0-9]+", s$size[i]))[[1L]])
  path <- if (s$path[i] == "(value)") "" else s$path[i]
  keys <- s$keys[[i]]
  if (grepl("^length", s$size[i])) {
    # (of a name that occurs twice, the second is `x[a]#2` and its key `a#2`)
    paths <- if (is.null(keys) && size == 1) s$path[i] else sprintf("%s[%s]", path, keys %||% seq_len(size))
    near <- which(startsWith(r$values$path, paste0(path, "[")) | r$values$path == s$path[i])
    at <- near[match(paths, sub("\\](#[0-9]+)$", "\\1]", r$values$path[near]))]
    size <- c(size, 1)
  } else {
    if (length(size) == 1L) {  # (`2 columns`, of the rows of its table)
      table <- s$table[i]
      while (!is.na(table) && is.na(s$size[table])) table <- s$table[table]
      if (is.na(table) || size == 1) return(NULL)
      rows <- s$keys[[table]]
      size <- c(length(rows), size)
    }
    if (length(size) != 2L) return(NULL)
    own <- axis_names(keys, size)
    if (grepl(" x ", s$size[i])) rows <- unnumbered(own$rows) %||% seq_len(size[1L])
    # (the runner numbers them row by row)
    paths <- number_duplicate_paths(sprintf("%s[%s,%s]", path, rep(rows, each = size[2L]),
                                            rep(unnumbered(own$cols) %||% seq_len(size[2L]), size[1L])))
    at <- match(paths, r$values$path)
  }
  if (!length(at) || anyNA(at)) return(NULL)
  matrix(at, size[1L], size[2L], byrow = TRUE)
}

# The names of the rows and columns of a matrix, of its `keys` (`[a,]`, `[,b]`), each NULL without any.
axis_names <- function(keys, size) {
  if (is.null(keys)) return(list(rows = NULL, cols = NULL))
  rows <- if (length(keys) == size[1L] + size[2L]) seq_len(size[1L]) else
    if (length(keys) == size[1L] && !all(startsWith(keys, "[,"))) seq_along(keys) else integer()
  cols <- setdiff(seq_along(keys), rows)
  bare <- function(x, re) if (length(x)) sub(re, "\\1\\2", x)
  list(rows = bare(keys[rows], "^\\[(.*),\\](#[0-9]+)?$"), cols = bare(keys[cols], "^\\[,(.*)\\](#[0-9]+)?$"))
}

# Names as they were before the second `a` got the name `a#2`.
unnumbered <- function(keys) {
  bare <- sub("#[0-9]+$", "", keys)
  if (length(keys)) ifelse(bare %in% keys, bare, keys)
}

# Which of `paths` are in the rows `keys` of a table, the object number `i` of the shapes `s` (`which`), in
# which row each is (`row`), and what comes before (`start`) and after (`end`) the row's name in it: `x$est[`
# and `]`, `x$m[` and `,sd]`, `x$l[[` and `]]$fit`.
row_parts <- function(paths, s, i, keys) {
  within <- if (s$path[i] == "(value)") "" else paste0(s$path[i], "$")
  # the table's columns, with those of a table in it, and what a column of S4, say, is made of (without a
  # size, as each has a value for each row)
  of <- which(s$table %in% i)
  loose <- which(is.na(s$table) & startsWith(s$path, within))
  loose <- loose[is.na(s$size[loose]) | grepl(" columns?$", s$size[loose])]
  new <- of
  while (length(new)) {
    inside <- function(k) any(startsWith(s$path[k], paste0(rep(s$path[new], each = 2L), c("@", "$"))))
    new <- setdiff(c(which(s$table %in% new), loose[vapply(loose, inside, NA)]), of)
    of <- c(of, new)
  }
  near <- if (length(of)) which(startsWith(paths, within))
  paths <- paths[near]
  row <- integer(length(paths))
  start <- end <- character(length(paths))
  for (first in c(rbind(sprintf("%s[[", s$path[of]), sprintf("%s[", s$path[of])))) {
    k <- which(row == 0L & startsWith(paths, first))
    if (!length(k)) next
    rest <- substring(paths[k], nchar(first) + 1L)
    n <- match(rest, paste0(keys, "]"), 0L)
    left <- which(n == 0L)
    # (the longest of the names that fit, as one can be `a],b`)
    for (j in if (length(left)) order(nchar(keys))) {
      n[left[startsWith(rest[left], paste0(keys[j], "]")) | startsWith(rest[left], paste0(keys[j], ","))]] <- j
    }
    hit <- n > 0L
    row[k[hit]] <- n[hit]
    start[k[hit]] <- first
    end[k[hit]] <- substring(rest[hit], nchar(keys[n[hit]]) + 1L)
  }
  k <- which(row > 0L)
  list(which = near[k], row = row[k], start = start[k], end = end[k])
}

# The record `r` with the names `to` in place of `from` for the rows of a table, the object number `i`, in the
# paths of what is in them.
renamed <- function(r, i, from, to) {
  swap <- function(paths) {
    at <- row_parts(paths, r$shapes, i, from)
    paths[at$which] <- paste0(at$start, to[at$row], at$end)
    paths
  }
  values <- swap(r$values$path)
  last <- length(r$added)
  if (last) r$added[[last]]$path <- swap(r$added[[last]]$path)
  r$shapes$path <- swap(r$shapes$path)
  r$values$path <- values
  r
}

# The warnings of run `r` of the four `runs` (the baseline's first, 1, or the candidate's, 3) that
# the other version does not give, as they are (`text`) and as a rule holds them (`held`, see
# line_keys()). One that differs between the two runs of a version (`noisy`, but none is known to be
# in a step that fails), also only in its numbers, as a convergence warning that names the gradient,
# is among them only where both runs of its version give it, but for those numbers, and neither run
# of the other does.
lone_warnings <- function(runs, r, noisy) {
  text <- held <- runs[[r]] %||% character()
  other <- if (r == 1L) 3:4 else 1:2
  form <- number_skeleton(text)
  lone <- !text %in% runs[[other[1L]]]
  random <- text %in% noisy | form %in% number_skeleton(noisy) | !text %in% runs[[r + 1L]]
  if (any(random)) {
    known <- line_keys(runs, NULL)
    held[random] <- known[[r]]$held[random]
    bare <- lapply(known, `[[`, "bare")
    lone[random] <- (held %in% known[[r + 1L]]$held & !bare[[r]] %in% unlist(bare[other]))[random]
  }
  k <- which(lone & !duplicated(held))
  list(text = text[k], held = held[k])
}

# "changed" when a difference other than `unstable` was found, "unstable" when that is
# the only one, "same" otherwise.
step_status <- function(kinds) {
  if (any(kinds != "unstable")) "changed" else if (length(kinds)) "unstable" else "same"
}

# The settings for comparing a version's two runs with each other: its own plot
# folders, and no timing labels.
self_opts <- function(opts, side) {
  opts$self[[side]] %||% utils::modifyList(opts, list(min_timings = Inf, self = NULL))
}

# How the two runs of one version differ in a step: the step compared with itself by
# compare_step(), so that the rules are the ones used between versions (numbers within
# tol, printed lines that differ only in such numbers, plot_tol, R stopping against an
# ordinary error). NULL when the version ran once.
#
# `outcome` is FALSE when the runs disagree on how the step ends, and nothing in it can
# be compared; `outcome_why` says how: "errors" (one run errors and the other does
# not), "runs" (one run does not run the step) or "ends" (both error, but in one R
# stopped in it, it timed out or pkgdossier could not capture it); NA when `outcome` is
# TRUE. The rest lists what differs: the lines of the console output and of the printed
# value in changed rows of the line diff of the two runs, other than rows that differ
# only in numbers within tol (`console`, `printed`), those of them that come and go
# (`*_unpaired`: no line of their form in the other run is left to pair them with),
# value paths (with both runs' values in `value_runs`, always a list), the paths of the
# objects whose class, size or names differ (`shapes`), element paths,
# warning messages, messages whose condition class differs, the images whose drawing
# differs (`plot_images`, by number, when both runs draw as many: the checksum differs
# and, with the png package, more than plot_tol of the pixels; `plot` is TRUE when
# there are any), whether the number of images differs (`plot_count`) and whether the
# error message differs. `n_console`, `n_printed` and `n_warnings` count lines and
# warnings for the unstable detail: a changed row of the line diff is one line, and so
# is a removed and an added line of the same form (one line printed elsewhere); a
# warning gone and a new one of the same form are one warning whose numbers moved.
# `lines` holds, for each stream that differs, where the differing lines are in each
# run and the forms of the lines that come and go, for real_changes(); compare_step()
# leaves it out of the step's record.
run_noise <- function(r1, r2, opts) {
  if (is.null(r2)) return(NULL)
  out <- list(outcome = TRUE, outcome_why = NA_character_, console = character(), console_unpaired = character(),
              n_console = 0L, printed = character(), printed_unpaired = character(), n_printed = 0L,
              values = character(), value_runs = list(), shapes = character(), elements = character(),
              warnings = character(),
              n_warnings = 0L, classes = character(), plot = FALSE, plot_images = integer(), plot_count = FALSE,
              error = FALSE)
  # runs that agree in every part compared differ in nothing, as most steps' runs do
  parts <- c("not_run", "printed", "transcript", "values", "shapes", "struct", "warnings", "warning_classes",
             "error", "error_class", "shown_errors", "shown_error_classes", "plot_md5", "files")
  if (identical(r1[parts], r2[parts])) return(out)
  if (!identical(isTRUE(r1$not_run), isTRUE(r2$not_run))) {
    out$outcome <- FALSE
    out$outcome_why <- "runs"
    return(out)
  }
  s <- compare_step(r1, NULL, r2, NULL, opts)
  d <- s$diffs
  of <- function(kinds, col = "path") {
    v <- d[[col]][d$kind %in% kinds]
    unique(v[!is.na(v)])
  }
  paths <- function(rows) vapply(rows, function(r) as.character(r[[1]]), "")
  if (any(d$kind %in% c("error_new", "error_fixed"))) {
    out$outcome <- FALSE
    out$outcome_why <- if (!is.null(r1$error) && !is.null(r2$error)) "ends" else "errors"
  }
  at <- list()
  for (stream in c("console", "printed")) {
    if (!any(d$kind == "output_changed" & d$path %in% stream)) next
    lines <- changed_lines(if (stream == "console") s$transcript_diff else s$printed_diff, opts$tol)
    out[[stream]] <- lines$all
    out[[paste0(stream, "_unpaired")]] <- lines$unpaired
    out[[paste0("n_", stream)]] <- lines$n
    at[[stream]] <- lines$at
  }
  if (!is.null(r1$values) && !is.null(r2$values)) {
    # place by place, whatever the length: where the runs differ is what is left out
    v <- value_diff(r1$values, r2$values, opts$tol)
    out$value_runs <- c(v$changed, v$text_changed)
    out$values <- unique(c(paths(out$value_runs), paths(v$only_base), paths(v$only_cand)))
  }
  out$shapes <- paths(s$values$shape_changed)
  out$elements <- of(c("field_removed", "field_added"))
  new <- of("warning_new", "cand")
  gone <- of("warning_gone", "base")
  out$warnings <- unique(c(new, gone))
  out$n_warnings <- length(new) + length(gone) - sum(pair_forms(number_skeleton(new), number_skeleton(gone))$x)
  out$classes <- of("condition_class_changed", "detail")
  if (length(r1$files) == length(r2$files)) {
    # an image whose checksum differs, unless its pixels differ by no more than plot_tol
    differ <- vapply(seq_along(r1$files), function(k) !identical(r1$plot_md5[k], r2$plot_md5[k]), logical(1))
    share <- s$plot$pixel_share
    if (!is.null(share)) differ <- differ & (is.na(share) | share > opts$plot_tol)
    out$plot_images <- which(differ)
  }
  out$plot <- length(out$plot_images) > 0L
  out$plot_count <- any(d$detail[d$kind == "plot_changed"] %in% "different number of images")
  # (when both runs error: when only one does, that is the outcome)
  out$error <- out$outcome && !identical(r1$error, r2$error)
  if (length(at)) out$lines <- at
  out
}

is_noisy <- function(z) {
  !is.null(z) && (!z$outcome || length(z$console) > 0L || length(z$printed) > 0L || length(z$values) > 0L ||
                    length(z$shapes) > 0L || length(z$elements) > 0L || length(z$warnings) > 0L ||
                    length(z$classes) > 0L || z$plot || z$plot_count || z$error)
}

# The parts that differ, in words: "2 console lines, 1 value", counted as run_noise()
# counts them.
noise_words <- function(z) {
  if (!is_noisy(z)) return(character())
  count <- function(n, one, many) if (n > 0L) sprintf("%d %s", n, if (n == 1L) one else many)
  why <- c(errors = "whether it errors", runs = "whether it runs", ends = "whether it runs to its end")
  c(if (!z$outcome) why[[z$outcome_why]],
    count(z$n_console, "console line", "console lines"),
    count(z$n_printed, "printed line", "printed lines"),
    count(length(z$values), "value", "values"),
    count(length(z$shapes), "object's class, size or names", "objects' class, size or names"),
    count(length(z$elements), "element name", "element names"),
    count(z$n_warnings, "warning", "warnings"),
    count(length(z$classes), "condition class", "condition classes"),
    if (z$plot) "its drawing",
    if (z$plot_count) "how many images it draws",
    if (z$error) "its error message")
}

noise_detail <- function(nb, nc) {
  parts <- list(baseline = noise_words(nb), candidate = noise_words(nc))
  parts <- parts[lengths(parts) > 0L]
  said <- sprintf("the two runs of the %s disagree in %s", names(parts),
                  vapply(parts, function(p) paste(p, collapse = ", "), ""))
  whole <- isFALSE(nb$outcome) || isFALSE(nc$outcome)
  paste0(paste(said, collapse = "; "), if (whole) "; the step is not compared" else "; those parts are not compared")
}

# Timings pooled over both runs of a version: the timed repeats where there are any,
# otherwise the captured runs' own times (marked `single`: too few to label).
pool_times <- function(x, x2) {
  r <- rbind(x$reps, x2$reps)
  if (is.null(r) || nrow(r) == 0L) {
    e <- c(x$elapsed, x2$elapsed)
    cpu <- c(x$cpu, x2$cpu)
    if (!length(e)) {
      return(list(elapsed = NA_real_, cpu = NA_real_, n = 0L, min = NA_real_, max = NA_real_, single = TRUE))
    }
    return(list(elapsed = stats::median(e), cpu = stats::median(cpu), n = length(e),
                min = min(e), max = max(e), single = TRUE))
  }
  list(elapsed = stats::median(r[, "elapsed"]), cpu = stats::median(r[, "cpu"]), n = nrow(r),
       min = min(r[, "elapsed"]), max = max(r[, "elapsed"]), single = FALSE)
}

# Line diff by longest common subsequence; runs of deletions and insertions are paired
# into "~" rows so the report can show them side by side. The lines both sides share
# at the start and the end are matched first, so a local change in long output costs
# little; the LCS, quadratic in time and memory, runs only on the part between them,
# and when that part has more than `max_cells` line pairs it is shown as one replaced
# block instead.
line_diff <- function(a, b, max_cells = 4e6) {
  a <- a %||% character()
  b <- b %||% character()
  n <- length(a)
  m <- length(b)
  k <- min(n, m)
  same <- a[seq_len(k)] == b[seq_len(k)]
  same[is.na(same)] <- FALSE
  pre <- if (all(same)) k else which(!same)[1L] - 1L
  k <- k - pre
  same <- a[n - seq_len(k) + 1L] == b[m - seq_len(k) + 1L]
  same[is.na(same)] <- FALSE
  suf <- if (all(same)) k else which(!same)[1L] - 1L
  keep <- function(x) list("=", x, x)
  mid_a <- a[seq_len(n - pre - suf) + pre]
  mid_b <- b[seq_len(m - pre - suf) + pre]
  c(lapply(a[seq_len(pre)], keep),
    lcs_rows(mid_a, mid_b, max_cells),
    lapply(a[seq_len(suf) + n - suf], keep))
}

lcs_rows <- function(a, b, max_cells) {
  n <- length(a)
  m <- length(b)
  if (as.numeric(n) * m > max_cells) {
    ops <- c(lapply(a, function(x) c("-", x, "")), lapply(b, function(x) c("+", "", x)))
    return(pair_ops(ops))
  }
  # L[i, j] is the length of the longest common subsequence of a[i:n] and b[j:m]. It
  # needs L[i+1, j+1], L[i+1, j] and L[i, j+1] only, so the cells of one anti-diagonal
  # (the same i + j) do not depend on each other: each is filled in one vectorised
  # step, from the bottom-right corner up. Equal lines get equal codes (match(), like
  # identical(), finds NA equal to NA).
  n1 <- n + 1L
  L <- integer(n1 * (m + 1L))
  if (n > 0L && m > 0L) {
    codes <- match(c(a, b), unique(c(a, b)))
    ca <- codes[seq_len(n)]
    cb <- codes[n + seq_len(m)]
    for (s in (n + m):2L) {
      i <- max(1L, s - m):min(n, s - 1L)
      j <- s - i
      k <- i + (j - 1L) * n1                      # the cells (i, j)
      v <- pmax(L[k + 1L], L[k + n1])             # L[i+1, j], L[i, j+1]
      eq <- ca[i] == cb[j]
      v[eq] <- L[k[eq] + n1 + 1L] + 1L            # L[i+1, j+1] + 1
      L[k] <- v
    }
  }
  dim(L) <- c(n1, m + 1L)
  ops <- list()
  i <- 1L
  j <- 1L
  while (i <= n || j <= m) {
    if (i <= n && j <= m && identical(a[i], b[j])) {
      ops[[length(ops) + 1L]] <- c("=", a[i], b[j])
      i <- i + 1L
      j <- j + 1L
    } else if (j <= m && (i > n || L[i, j + 1L] >= L[i + 1L, j])) {
      ops[[length(ops) + 1L]] <- c("+", "", b[j])
      j <- j + 1L
    } else {
      ops[[length(ops) + 1L]] <- c("-", a[i], "")
      i <- i + 1L
    }
  }
  pair_ops(ops)
}

# Runs of "-" and "+" become "~" rows (one deleted and one inserted line side by side),
# with any surplus left as "-" or "+". Each run is taken whole by its positions, so a
# long replaced block costs time in proportion to its length.
pair_ops <- function(ops) {
  n <- length(ops)
  op <- vapply(ops, `[[`, "", 1L)
  edit <- op %in% c("-", "+")
  out <- vector("list", n)
  n_out <- 0L
  k <- 1L
  while (k <= n) {
    if (!edit[k]) {
      n_out <- n_out + 1L
      out[[n_out]] <- list("=", ops[[k]][2], ops[[k]][3])
      k <- k + 1L
      next
    }
    end <- k
    while (end < n && edit[end + 1L]) end <- end + 1L
    run <- k:end
    dels <- vapply(ops[run[op[run] == "-"]], function(o) o[2], "")
    ins <- vapply(ops[run[op[run] == "+"]], function(o) o[3], "")
    for (p in seq_len(max(length(dels), length(ins)))) {
      l <- if (p <= length(dels)) dels[p] else NA_character_
      r <- if (p <= length(ins)) ins[p] else NA_character_
      n_out <- n_out + 1L
      out[[n_out]] <- list(if (!is.na(l) && !is.na(r)) "~" else if (!is.na(l)) "-" else "+",
                           if (is.na(l)) "" else l, if (is.na(r)) "" else r)
    }
    k <- end + 1L
  }
  out[seq_len(n_out)]
}

# The changed rows of a line diff but those that differ only in their numbers, as
# digits_within() decides. Lines added or removed are never digits only.
beyond_tol <- function(rows, tol) {
  rows[!digits_within(vapply(rows, `[[`, "", 1L), vapply(rows, `[[`, "", 2L), vapply(rows, `[[`, "", 3L), tol)]
}

# For each row of a line diff (`op`, with its lines `a` and `b`): TRUE for a "~" row whose
# two lines differ only in their numbers, each pair within `tol` relative to the larger,
# or no further apart than value_diff() notices (1e-10, so that floating-point noise
# around zero, `2.220446e-16`, is no change): the same text once numbers are masked
# (whitespace runs collapsed, since column widths move with the digits) and as many
# numbers on each side.
digits_within <- function(op, a, b, tol) {
  out <- op == "~" & same_form(number_skeleton(a), number_skeleton(b))
  k <- which(out)
  if (!length(k)) return(out)
  na <- regmatches(a[k], gregexpr(number_re(), a[k], perl = TRUE))
  nb <- regmatches(b[k], gregexpr(number_re(), b[k], perl = TRUE))
  as_many <- lengths(na) == lengths(nb)
  out[k[!as_many]] <- FALSE
  row <- rep(k[as_many], lengths(na[as_many]))
  na <- as.character(unlist(na[as_many]))
  nb <- as.character(unlist(nb[as_many]))
  whole <- whole_pairs(whole_numbers(a[k[as_many]], na), whole_numbers(b[k[as_many]], nb))
  row <- c(row, row[whole$at])
  x <- suppressWarnings(as.numeric(c(na, whole$a)))
  y <- suppressWarnings(as.numeric(c(nb, whole$b)))
  rel <- abs(x - y) / pmax(abs(x), abs(y), 1e-12)
  # (an infinite number equals only itself)
  apart <- is.na(x) | is.na(y) | (x != y & (is.na(rel) | (rel > tol & abs(x - y) > 1e-10)))
  out[unique(row[apart])] <- FALSE
  out
}

# A number with a decimal comma is two for number_re(), whose values do not say all of it: those
# of `0,05` are those of `0,5`, those of `-0,35` are those of `0,35`, and those of `2,0e-08` are
# those of `2,0e-03`. For each of the numbers `x` of `lines`, which gregexpr() found `at`: the
# whole number, as "0.05", if it can be the decimals of one, NA if not.
whole_numbers <- function(lines, x, at = gregexpr(number_re(), lines, perl = TRUE, useBytes = TRUE)) {
  whole <- rep(NA_character_, length(x))
  comma <- which(grepl(",[0-9]", lines, useBytes = TRUE))
  if (!length(comma)) return(whole)
  after <- gregexpr("(?<=,)[0-9]", lines[comma], perl = TRUE, useBytes = TRUE)
  at <- lapply(at, function(m) m[which(m > 0L)])
  row <- rep(seq_along(at), lengths(at))
  at <- unlist(at)
  k <- which(paste(row, at) %in% paste(rep(comma, lengths(after)), unlist(after)))
  # the number that ends at the comma, a zero if there is none, as in `p = ,05`
  ends <- c(0L, at + nchar(x, "bytes"))[k]
  before <- ifelse(c(0L, row)[k] == row[k] & ends == at[k] - 1L, c("", x)[k], "0")
  # (`1.234` before the comma is 1234, `.0` is the end of a row of dots, a point behind the
  # decimals ends a sentence, and a number with an exponent has one digit before the comma)
  is <- grepl("^[-+]?([.]?[0-9]+|[1-9][0-9]{0,2}[.][0-9]{3}),[0-9]+[.]?$|^[-+]?[.]?[0-9],[0-9]+[eE]",
              paste0(before, ",", x[k]))
  whole[k[is]] <- paste0(sub(".", "", before[is], fixed = TRUE), ".", sub("[.]$", "", x[k[is]]))
  whole
}

# Which whole numbers say more than the two that they are for number_re(): those whose decimals
# start with a zero, unless they are zeros alone, and those with a minus sign before a zero.
says_more <- function(whole) grepl("[.]0+[1-9eE]|^-0+[.]0*[1-9]", whole)

# The pairs of whole numbers to compare, and where they are (`at`): those of which one says more,
# as a comma can also part two numbers, `(1,10]`.
whole_pairs <- function(a, b) {
  at <- which(!is.na(a) & !is.na(b) & (says_more(a) | says_more(b)))
  list(at = at, a = a[at], b = b[at])
}

# A line with its numbers masked and its runs of white space collapsed: its form, which
# digits_within() compares number by number.
number_skeleton <- function(s) {
  if (!length(s)) return(character())
  gsub("\\s+", " ", trimws(gsub(number_re(), "#", s, perl = TRUE)))
}

number_re <- function() "[-+]?(?:[0-9]+\\.?[0-9]*|\\.[0-9]+)(?:[eE][-+]?[0-9]+)?"

# TRUE where two forms (number_skeleton()) are the same, NA lines included.
same_form <- function(a, b) (is.na(a) & is.na(b)) | (!is.na(a) & !is.na(b) & a == b)

# Pairs the forms in `x` with those in `y` one to one, in order: TRUE for the elements of
# each that have a partner of the same form in the other.
pair_forms <- function(x, y) {
  u <- unique(c(x, y))
  kx <- paste(match(x, u), rank_in_group(match(x, u)))
  ky <- paste(match(y, u), rank_in_group(match(y, u)))
  list(x = kx %in% ky, y = ky %in% kx)
}

# The rank of each element among the elements of its group, in order.
rank_in_group <- function(g) {
  r <- integer(length(g))
  o <- order(g, seq_along(g))
  r[o] <- sequence(rle(g[o])$lengths)
  r
}

# The line diff of a version's two runs, as run_noise() keeps it. Rows whose lines differ
# only in numbers within `tol` are no difference. A "~" row whose two lines have the
# same form is one line whose numbers moved. The lines of the other changed rows (a "-"
# row has one in the first run, a "+" row one in the second, a "~" row of two forms one
# in each) are paired one to one with lines of the same form in the other run: those
# paired were printed elsewhere, those left come and go. Returns the lines of the
# changed rows (`all`), those that come and go (`unpaired`), the number of lines that
# differ (`n`: a changed row is one, and so is a "-" and a "+" row of the same form) and,
# for real_changes(), where the lines of the changed rows (`changed`) and those that
# come and go (`unpaired`) are in the first run (`a`) and in the second (`b`), and the
# forms of the lines that come and go (`extra`) in each run.
changed_lines <- function(rows, tol) {
  rows <- rows %||% list()
  op <- vapply(rows, `[[`, "", 1L)
  a <- vapply(rows, `[[`, "", 2L)
  b <- vapply(rows, `[[`, "", 3L)
  i <- cumsum(op != "+")  # where a row's line is in the first run
  j <- cumsum(op != "-")  # and in the second
  ch <- op != "=" & !digits_within(op, a, b, tol)
  fa <- number_skeleton(a)
  fb <- number_skeleton(b)
  moved <- ch & op == "~" & same_form(fa, fb)
  ha <- which(ch & !moved & op != "+")
  hb <- which(ch & !moved & op != "-")
  p <- pair_forms(fa[ha], fb[hb])
  ua <- ha[!p$x]
  ub <- hb[!p$y]
  dels <- which(ch & op == "-")
  ins <- which(ch & op == "+")
  # the lines of the rows chosen on each side, row by row
  lines_of <- function(ka, kb) unique(c(a[ka], b[kb])[order(c(2L * ka - 1L, 2L * kb))])
  in_a <- which(ch & op != "+")
  in_b <- which(ch & op != "-")
  list(all = lines_of(in_a, in_b), unpaired = lines_of(ua, ub),
       n = sum(ch) - sum(pair_forms(fa[dels], fb[ins])$x),
       at = list(changed = list(a = i[in_a], b = j[in_b]), unpaired = list(a = i[ua], b = j[ub]),
                 extra = list(a = fa[ua], b = fb[ub])))
}

# What real_changes() needs of a version to compare its run `run` ("a" or "b") with the
# other version's: where in that run the lines that differ between the version's runs
# are (`changed`) and those that come and go (`unpaired`), and the forms of the lines
# its other run prints beyond it (`extra`). NULL when the stream does not differ.
line_view <- function(z, stream, run) {
  w <- z$lines[[stream]]
  if (is.null(w)) return(NULL)
  other <- if (run == "a") "b" else "a"
  list(changed = w$changed[[run]], unpaired = w$unpaired[[run]], extra = w$extra[[other]])
}

# The changed rows of a line diff between the versions (between their first runs, or
# between their second runs), without the lines that are noise. `vb` and `vc` are each
# version's line_view() for the runs compared, NULL for a version whose runs print the
# same lines; without either, every changed row is kept. A form is a line with its
# numbers masked (number_skeleton()).
# - A "~" row whose two lines have the same form is noise, both lines, when either line
#   is where its version's runs differ.
# - The other rows are taken line by line: the baseline's lines ("-" rows and "~" rows of
#   two forms) and the candidate's ("+" rows and "~" rows of two forms), in four steps.
#   1. A line its version's runs do not share (the diff of the two runs found no line of
#      its form in the other run for it) comes and goes, and is noise.
#   2. Of the other lines, a line of the baseline and one of the candidate of the same
#      form are noise together when one of them is where its version's runs differ (the
#      line was printed elsewhere), paired so that as many lines as can be are left out.
#   3. A line still left is noise when it can be paired with a line of the same form of
#      the other version that comes and goes (step 1), each such line paired once.
#   4. Of the lines still left, as many of each form as the other version's other run
#      prints beyond the run compared are noise: that run lacks them.
#   A pair in step 2 leaves out two lines, and a partner or a count in steps 3 and 4 one,
#   so pairs come first: the steps leave out as many lines as can be.
# When no line is noise, every changed row is kept. Otherwise the lines that are not
# noise are compared as usual: in each run of changed rows they are paired again, as
# line_diff() pairs a run, so that a line is compared with a line of the other version
# that is compared too, not with one that is noise (in a "~" row of two forms, one line
# can be noise and the other not).
real_changes <- function(rows, vb, vc) {
  ops <- vapply(rows, `[[`, "", 1L)
  if (is.null(vb) && is.null(vc)) return(rows[ops != "="])
  k <- which(ops != "=")
  i <- cumsum(ops != "+")[k]  # where a row's baseline line is in the baseline's run
  j <- cumsum(ops != "-")[k]  # and its candidate line in the candidate's
  op <- ops[k]
  fa <- number_skeleton(vapply(rows[k], `[[`, "", 2L))
  fb <- number_skeleton(vapply(rows[k], `[[`, "", 3L))
  moved_a <- i %in% vb$changed
  moved_b <- j %in% vc$changed
  same <- op == "~" & same_form(fa, fb)
  noise <- same & (moved_a | moved_b)
  ha <- which(!same & op != "+")  # the baseline's lines, taken one by one
  hb <- which(!same & op != "-")  # and the candidate's
  ga <- i[ha] %in% vb$unpaired    # 1. those that come and go
  gb <- j[hb] %in% vc$unpaired
  na <- ga
  nb <- gb
  la <- which(!na)                # 2. pairs of the others
  lb <- which(!nb)
  p <- pair_moved(fa[ha][la], moved_a[ha][la], fb[hb][lb], moved_b[hb][lb])
  na[la[p$x]] <- TRUE
  nb[lb[p$y]] <- TRUE
  la <- which(!na)                # 3. partners that come and go
  na[la[pair_forms(fa[ha][la], fb[hb][gb])$x]] <- TRUE
  lb <- which(!nb)
  nb[lb[pair_forms(fb[hb][lb], fa[ha][ga])$x]] <- TRUE
  na[!na] <- up_to(fa[ha][!na], vc$extra)  # 4. the other version's surplus
  nb[!nb] <- up_to(fb[hb][!nb], vb$extra)
  noise_a <- noise_b <- noise  # the rows whose baseline line, or candidate line, is noise
  noise_a[ha] <- na
  noise_b[hb] <- nb
  if (!any(noise_a) && !any(noise_b)) return(rows[k])
  # the lines left of each run of changed rows (between two lines both versions print)
  # are paired again, as line_diff() pairs a run: the baseline's in order with the
  # candidate's
  run <- cumsum(c(TRUE, diff(k) > 1L))
  ka <- which(op != "+" & !noise_a)
  kb <- which(op != "-" & !noise_b)
  ends <- seq_len(max(run))
  left <- c(lapply(rows[k[ka]], function(r) c("-", r[[2]], "")), lapply(rows[k[kb]], function(r) c("+", "", r[[3]])),
            rep(list(c("=", "", "")), max(run)))
  # by run: its baseline lines, its candidate lines, then a line that ends it
  at <- order(c(run[ka], run[kb], ends), rep(1:3, c(length(ka), length(kb), max(run))), c(ka, kb, ends))
  rest <- pair_ops(left[at])
  rest[vapply(rest, `[[`, "", 1L) != "="]
}

# TRUE for as many of the lines of forms `f` (the first ones, in order) as there are
# lines of each form in `extra`.
up_to <- function(f, extra) {
  if (!length(f) || !length(extra)) return(logical(length(f)))
  u <- unique(f)
  g <- match(f, u)
  rank_in_group(g) <= tabulate(match(extra, u), length(u))[g]
}

# Pairs lines of the baseline (forms `fx`, `mx` TRUE where its version's runs differ)
# with lines of the candidate (`fy`, `my`), one to one and of the same form, so that each
# pair has a line where its version's runs differ, with as many pairs as can be: TRUE
# for the lines paired.
pair_moved <- function(fx, mx, fy, my) {
  px <- logical(length(fx))
  py <- logical(length(fy))
  link <- function(kx, ky) {
    p <- pair_forms(fx[kx], fy[ky])
    px[kx[p$x]] <<- TRUE
    py[ky[p$y]] <<- TRUE
  }
  link(which(mx), which(!my))
  link(which(!mx), which(my))
  link(which(mx & !px), which(my & !py))
  list(x = px, y = py)
}

diff_detail <- function(rows) {
  ops <- vapply(rows, `[[`, "", 1L)
  sprintf("%d line(s) changed, %d removed, %d added", sum(ops == "~"), sum(ops == "-"), sum(ops == "+"))
}

# Whether a changed row of the first runs' line diff is steady: each of its lines is
# printed as often in both runs of the baseline (`a1`, `a2`) and as often in both runs
# of the candidate (`b1`, `b2`), and not as often by the two versions. Such a change
# shows between the second runs too, wherever their line diff puts it; numbers that
# straddle tol between the runs are not steady, as their lines differ.
steady_change <- function(r, a1, a2, b1, b2) {
  n <- function(s, x) sum(x == s, na.rm = TRUE)
  lines <- unique(c(if (r[[1]] != "+") r[[2]], if (r[[1]] != "-") r[[3]]))
  all(vapply(lines, function(s) n(s, a1) == n(s, a2) && n(s, b1) == n(s, b2) && n(s, a1) != n(s, b1), logical(1)))
}

first_change <- function(rows, side) {
  for (r in rows) if (r[[1]] != "=") return(r[[side]])
  NA_character_
}

# The lines that one version prints and the other does not: what is told of a changed stream,
# and what a rule holds. real_changes() says whether there are any, but not which, as it knows
# a line by its form only. Here lines are the same that say the same (line_keys()). `runs` are
# the lines of the baseline's two runs and of the candidate's two (one run stands for both).
# - The first runs are compared in order, as line_diff() does it (match_lines()), so that a line
#   is told beside the one it replaced, and one that is at another place now as gone and new.
# - A line with a number that moves, and every line where a version's two runs print other lines
#   or print them in another order, can be gone or new by chance. It is told only as often as
#   both runs of its version print it beyond either run of the other.
# - A time can also be the same in both runs of a version by chance. Its line is then the same as
#   one of the other version with another time, but where that would hide another result (see
#   `loose` in line_keys()).
# - Of the lines that are the same but for a number that moves, one version may print more. Then
#   those are told whose number does not move, as an estimate among times, before the others.
# - Which numbers move is not always seen. Of the lines of a form, at least as many are told as both
#   runs of a version print beyond either run of the other.
# Returns rows as line_diff() does, each with its two lines once more as a rule holds them.
told_rows <- function(runs, tol) {
  known <- line_keys(runs, tol)
  a <- known[[1L]]
  b <- known[[3L]]
  op <- match_lines(a, b)
  i <- replace(cumsum(op != "+"), op == "+", NA)  # where a row's line is in the baseline's run
  j <- replace(cumsum(op != "-"), op == "-", NA)  # and in the candidate's
  runs_agree <- identical(a$key, known[[2L]]$key) && identical(b$key, known[[4L]]$key)
  told <- function(v, k, only) {
    nth <- function(k) paste(v$loose[k], rank_in_group(v$loose[k]))
    steady <- k[op == "=" & !v$random[k] & (a$random[i] | b$random[j])]
    more <- k[op == only]
    k <- sort(c(more, steady[nth(steady) %in% nth(more[v$random[more]])]))
    keep <- runs_agree & !v$random[k] | rank_in_group(v$key[k]) <= v$beyond[k]
    left <- !keep & k %in% more
    short <- v$surplus[k] - stats::ave(as.integer(keep), v$form[k], FUN = sum)
    k[keep | left & rank_in_group(paste(v$form[k], left)) <= short]
  }
  gone <- told(a, i, "-")
  new <- told(b, j, "+")
  p <- pair_moved(a$loose[gone], a$random[gone], b$loose[new], b$random[new])
  gone <- gone[!p$x]
  new <- new[!p$y]
  # where both versions have a line left that is the same in both runs, and the two differ only in
  # times, as `half-life 2 h` that is `half-life 3 h` now, it can be a result: they are told as they are
  steady <- function(v, k) v$bare[k][!v$random[k]]
  both <- intersect(steady(a, gone), steady(b, new))
  as_printed <- function(v) ifelse(!v$random & v$bare %in% both, v$line, v$held)
  a$held <- as_printed(a)
  b$held <- as_printed(b)
  # between two lines that both versions print, with no number that moves, the baseline's are
  # told in order with the candidate's
  block <- cumsum(op == "=" & !(a$random[i] | b$random[j])) * (length(op) + 1)
  # where a version's other run prints them in another order, as parallel workers do, all are told
  # in the order of their texts, so that a rule fits later runs as well (of lines that say the same,
  # as `took 0.51 s` does twice, it is not known which is which where one run prints more)
  nth <- function(v) paste(v$key, rank_in_group(v$key))
  moved <- function(v, other, k) {
    uneven <- c(v$key[!nth(v) %in% nth(other)], other$key[!nth(other) %in% nth(v)])
    is.unsorted(match(nth(v), nth(other))[k[!v$key[k] %in% uneven]])
  }
  if (moved(a, known[[2L]], gone) || moved(b, known[[4L]], new)) {
    gone <- gone[order(a$held[gone], method = "radix")]
    new <- new[order(b$held[new], method = "radix")]
    block[] <- 0
  }
  at_a <- block[match(gone, i)]
  at_b <- block[match(new, j)]
  at_a <- at_a + rank_in_group(at_a)
  at_b <- at_b + rank_in_group(at_b)
  at <- sort(unique(c(at_a, at_b)))
  i <- gone[match(at, at_a)]
  j <- new[match(at, at_b)]
  side <- function(lines, k) ifelse(is.na(k), "", lines[k])
  sign <- ifelse(is.na(i), "+", ifelse(is.na(j), "-", "~"))
  rows <- Map(list, sign, side(a$line, i), side(b$line, j), side(a$held, i), side(b$held, j))
  # (compared as a rule holds them: a result of 0 is not the time that is 0 in the first run)
  unname(rows)[!digits_within(sign, side(a$held, i), side(b$held, j), tol)]
}

# The lines `a` and `b` of two runs (from line_keys()) matched in order, as rows "=" for two
# lines, "-" for one of `a` and "+" for one of `b`. As many as can be are matched: lines with
# the same key, and lines that are the same but for a number that moves in one of them; of the
# ways to do so, the one with the most lines of the same key, where one in which no number moves
# counts more, as the same number can be there by chance. As in line_diff(), the lines both
# have at the start and the end are matched first, and none is of a part between them with more
# than `max_cells` pairs.
match_lines <- function(a, b, max_cells = 4e6) {
  n <- length(a$key)
  m <- length(b$key)
  k <- min(n, m)
  start <- match(FALSE, a$key[seq_len(k)] == b$key[seq_len(k)], k + 1L) - 1L
  k <- k - start
  end <- match(FALSE, rev(a$key)[seq_len(k)] == rev(b$key)[seq_len(k)], k + 1L) - 1L
  n <- n - start - end
  m <- m - start - end
  op <- c(rep("-", n), rep("+", m))
  if (n > 0L && m > 0L && as.numeric(n) * m <= max_cells) {
    worth <- function(i, j) {
      i <- i + start
      j <- j + start
      same <- a$key[i] == b$key[j]
      2 * (n + m) * (same | a$loose[i] == b$loose[j] & (a$random[i] | b$random[j])) + same * (2 - a$random[i])
    }
    # best[i, j] is what the lines from the i-th of `a` and the j-th of `b` on are worth, one
    # anti-diagonal at a time as in lcs_rows()
    best <- matrix(0, n + 1L, m + 1L)
    for (s in (n + m):2L) {
      i <- max(1L, s - m):min(n, s - 1L)
      k <- i + (s - i - 1L) * (n + 1L)
      best[k] <- pmax(best[k + 1L], best[k + n + 1L], best[k + n + 2L] + worth(i, s - i))
    }
    op <- character()
    i <- j <- 1L
    while (i <= n && j <= m) {
      w <- worth(i, j)
      row <- if (w > 0 && best[i, j] == best[i + 1L, j + 1L] + w) "=" else
        if (best[i, j + 1L] >= best[i + 1L, j]) "+" else "-"
      op[length(op) + 1L] <- row
      i <- i + (row != "+")
      j <- j + (row != "-")
    }
    op <- c(op, rep("-", n - i + 1L), rep("+", m - j + 1L))
  }
  c(rep("=", start), op, rep("=", end))
}

# Which numbers in the lines of one form move, beside those `known` to. Times of few digits can be
# the same values in both runs of a version, as 0.01 and 0.02 s in one and 0.02 and 0.01 s in the
# other, so that neither run lacks one. What moves is then what the runs have to leave out to print
# the same lines (or one of them some more):
# - of the `timed` numbers, one that is enough, or the only two that are, or all. But lines can come
#   in the order of their times, which leaves the times in the same order in both runs and the
#   results not, and a steady number can have a unit of time as well, as in `after 5 s: 3 events`.
#   So it is not known where another number is enough that has as few values as the timed ones, and
#   without which the lines are in the same order;
# - or else one other number: of several, one without which the lines are in the same order, and of
#   these the one with the fewest values, but none where another one has as few;
# - or else, where timed numbers are left, all of those and another number, if no other is enough
#   with them, and where none is left, two numbers, if no other two are enough.
# `value` has a row for each line, of the run `run`, and a column for each number.
moving_numbers <- function(value, run, known, timed) {
  left <- which(!known)
  same <- function(out) {
    s <- do.call(paste, c(list(rep("", nrow(value))), lapply(setdiff(left, out), function(q) value[, q])))
    # (lines that nothing tells apart any more are the same of necessity)
    if (length(unique(s)) == 1L && !all(timed[out])) return(c(FALSE, FALSE))
    of_version <- lapply(c(1L, 3L), function(r) {
      a <- s[run == r]
      b <- s[run == r + 1L]
      p <- pair_forms(a, b)
      n <- seq_len(min(length(a), length(b)))
      c(all(p$x) || all(p$y), all(a[n] == b[n]))
    })
    of_version[[1L]] & of_version[[2L]]
  }
  only <- function(sets) {
    fits <- Filter(function(out) same(out)[1L], sets)
    if (length(fits) == 1L) fits[[1L]]
  }
  pairs <- function(of) if (length(of) %in% 3:12) utils::combn(of, 2L, simplify = FALSE)
  values <- function(out) length(unique(do.call(paste, lapply(out, function(q) value[, q]))))

  one <- vapply(left, same, c(NA, NA))
  count <- vapply(left, values, 0L)
  fits <- order(!one[2L, ], count)
  fits <- fits[one[1L, fits]]
  other <- fits[!timed[left[fits]]]
  timely <- fits[timed[left[fits]]]
  times <- left[timed[left]]
  move <- if (length(times) && same(times)[1L]) {
    if (all(count[other[one[2L, other]]] > values(times))) {
      if (length(timely)) left[timely[1L]] else {
        two <- only(pairs(times))
        if (length(two)) two else times
      }
    }
  } else if (length(other)) {
    if (sum(count[other] <= count[other[1L]]) == 1L) left[other[1L]]
  } else {
    only(if (length(times)) lapply(setdiff(left, times), c, times) else pairs(left))
  }
  known[move] <- TRUE
  known
}

# What a small diff has in place of a number that differs from run to run, as a time does. In
# a rule it stands for any number (same_lines()).
random_number <- "<number>"

# The lines of each of the four runs `runs` (`line`), and what told_rows() needs to know of them:
# - `key`: the same for lines that say the same, which have the same form and the same numbers
#   within `tol`, but for the numbers that move from run to run, as a time does;
# - `random`: whether the other run of the version has another line in its place. The lines of a
#   form are taken in order, or, where one run prints more of them, by what they say. Among
#   these lines a number moves where the run with fewer lines of the form, or as many, has one
#   that the other run lacks: in `fold 1: 0.51 s` and `fold 2: 0.62 s` the time moves and the
#   fold does not, also when one run prints them in another order or prints a fold more. Of the
#   numbers of which neither run lacks one, moving_numbers() says which move;
# - `loose`: the key that a line has, or would have, without the numbers that move. A line whose
#   number does not move can be a time that is the same by chance, but not where each version has
#   one that the other lacks and they print another number of such lines, or as many whose number
#   moves, none of which says the same: `[1] 71` that is `[1] 75` now has changed, beside a new
#   `[1] 0.46` as well as beside one that both print. Its key stays as it is, as does that of each
#   line that says the same;
# - `bare`: the same for lines that differ only in numbers that move or have a unit of time;
# - `beyond`: how many lines of its key both runs of its version print beyond either of the other,
#   and `surplus`: how many lines of its `form`;
# - `held`: the line as a rule holds it, with <number> for a number that moves, and for one with a
#   unit of time that is the same in both runs, as other lines show that this is by chance (not for
#   one that is far larger than theirs, nor for a result: see `loose`, and `both` in told_rows()).
line_keys <- function(runs, tol) {
  lines <- as_utf8(unlist(runs))
  run <- rep(seq_along(runs), lengths(runs))
  twin <- run - 1L + 2L * (run %% 2L)  # the other run of the same version
  u <- unique(lines)
  id <- match(lines, u)
  parts <- line_parts(u)
  form <- paste(lengths(parts$numbers), parts$form)  # (a `#` can be one that the line itself has)
  form <- match(form, form)
  numbers <- split(seq_along(unlist(parts$numbers)), rep(factor(seq_along(u)), lengths(parts$numbers)))
  place <- rep(form, lengths(numbers)) * (max(lengths(numbers), 0L) + 1) + sequence(lengths(numbers))
  x <- as.character(unlist(parts$numbers))
  timed <- unlist(parts$timed)
  value <- number_codes(place, x, tol)
  # (decimals after a comma as "0.05", and zeros alone as "1.00": what is before the comma is a
  # number of its own, but for its sign and that it is not zero. Where the comma parts two numbers
  # in a line of the form, as in `7,0.5`, it can do so in all: there, only decimals that say more
  # are taken as such, and with an exponent only as in `1,05e-05`, as `7,0e+00` can be a zero)
  whole <- whole_numbers(u, x, parts$at)
  size <- abs(suppressWarnings(as.numeric(ifelse(is.na(whole), x, whole))))
  more <- says_more(whole)
  k <- which(ifelse(place %in% place[is.na(whole)], more & grepl("[.]0+[1-9]|[.][0-9]+$", whole),
                    place %in% place[more]))
  whole <- sub("^(-(?=0+[.]))?.*?([.]0*[1-9])", "\\10\\2", whole[k], perl = TRUE)
  whole <- sub("^[-+]?0*[1-9][0-9]*(?=[.]0+([eE][-+]?0+)?$)", "1", whole, perl = TRUE)
  whole <- paste(value[k], number_codes(place[k], whole, tol))
  value[k] <- length(x) + match(whole, whole)
  says <- function(value) paste(form, vapply(numbers, function(k) paste(value[k], collapse = " "), ""))
  # for each line, how many lines of the same `x` its run prints up to it, and run `r` in all
  in_run <- function(x, r) x + 2L * length(u) * (r - 1L)
  nth <- function(x) rank_in_group(in_run(x, run))
  count <- function(x, r, which = TRUE) tabulate(in_run(x, run)[which], 8L * length(u))[in_run(x, r)]

  of_form <- form[id]
  exact <- match(says(value), says(value))[id]
  other <- match(paste(in_run(of_form, twin), nth(of_form)), paste(in_run(of_form, run), nth(of_form)))
  random <- ifelse(count(of_form, run) == count(of_form, twin), exact != exact[other], nth(exact) > count(exact, twin))
  moving <- place %in% unlist(lapply(c(1L, 3L), function(r) {
    x <- unlist(numbers[id[random & run == r]])
    y <- unlist(numbers[id[random & run == r + 1L]])
    p <- unique(place[c(x, y)])
    times <- function(k) tabulate(match(place[k], p), length(p))
    lacks <- function(k, other) p %in% place[other[!value[other] %in% value[k]]]
    p[times(x) <= times(y) & lacks(y, x) | times(y) <= times(x) & lacks(x, y)]
  }))
  # (the forms of which each run of a version still prints lines that the other does not)
  same <- says(ifelse(moving, 0L, value))
  same <- match(same, same)[id]
  lacking <- in_run(of_form, run)[nth(same) > count(same, twin)]
  open <- unique(of_form[in_run(of_form, run) %in% lacking & in_run(of_form, twin) %in% lacking])
  moving <- moving | place %in% unlist(lapply(open, function(f) {
    k <- which(of_form == f)
    at <- do.call(rbind, numbers[id[k]])
    if (length(at) * ncol(at)^2 > 2e7) return(NULL)  # (would take long)
    place[at[1L, moving_numbers(matrix(value[at], nrow(at)), run[k], moving[at[1L, ]], timed[at[1L, ]])]]
  }))
  keys <- list(says(value), says(ifelse(moving, 0L, value)))
  keys <- lapply(keys, function(k) match(k, unique(unlist(keys)))[id])
  key <- ifelse(random, keys[[2L]], keys[[1L]])
  first <- ifelse(run <= 2L, 3L, 1L)  # the first run of the other version
  beyond <- pmin(count(key, run), count(key, twin)) - pmax(count(key, first), count(key, first + 1L))
  loose <- keys[[2L]]
  lone <- ifelse(random | nth(key) <= count(key, first), NA, loose)  # those the other version lacks
  as_many <- count(loose, run, random) == count(loose, first, random) & !exact %in% exact[random]
  k <- which((count(loose, run) != count(loose, first) | as_many) & nth(lone) <= count(lone, first))
  loose <- ifelse(key %in% key[k], key, loose)
  without <- function(which) {  # the lines, with <number> for the numbers `which`
    masked <- u
    regmatches(masked, parts$at) <- lapply(seq_along(u), function(l) {
      ifelse(which[numbers[[l]]], random_number, parts$numbers[[l]])
    })
    Encoding(masked) <- "UTF-8"
    masked[id]
  }
  # (one more than ten times as large as those that move is no time that is the same by chance)
  k <- unlist(numbers[id[random]])
  k <- k[order(size[k], decreasing = TRUE)]
  large <- (size > 10 * size[k][match(place, place[k])]) %in% TRUE
  held <- ifelse(random, without(moving), ifelse(loose == keys[[2L]], without(moving & timed & !large), lines))
  surplus <- pmin(count(of_form, run), count(of_form, twin)) - pmax(count(of_form, first), count(of_form, first + 1L))
  bare <- says(ifelse(moving | timed, 0L, value))[id]
  known <- list(line = lines, key = key, random = random, loose = loose, bare = bare, beyond = beyond,
                form = of_form, surplus = surplus, held = held)
  lapply(seq_along(runs), function(r) lapply(known, `[`, run == r))
}

# What is one number in a line: also a time of day with its date or its seconds, as two runs have the
# same hour, and <number>.
any_number_re <- function() {
  day <- "[0-9]{1,4}[-./][0-9]{1,2}[-./][0-9]{1,4}[T ]"
  seconds <- ":[0-9]{2}(?:[.][0-9]+)?"
  clock <- sprintf("(?<![0-9:.])(?:(?:%1$s)?%2$s%3$s|%1$s%2$s|%4$s%2$s%3$s [0-9]{4})(?![0-9:])",
                   day, "[0-9]{1,2}:[0-9]{2}", seconds, "[A-Z][a-z]{2} [A-Z][a-z]{2} [ 0-9][0-9] ")
  paste(random_number, clock, number_re(), sep = "|")
}

# The numbers of each of the lines `s` (`numbers`), where they are (`at`, from gregexpr()), which
# have a unit of time behind them (`timed`), and the line's form: the line with `#` for each. The
# blanks that summary() of a data frame puts before a number as its column gets wider (`Min.   :1.00`)
# are not in the form.
line_parts <- function(s) {
  re <- any_number_re()
  at <- gregexpr(re, s, perl = TRUE, useBytes = TRUE)  # (quick also in long text that is not ASCII)
  form <- gsub("\\s+", " ", trimws(gsub(re, "#", s, perl = TRUE)))
  # (no letter comes after a unit, which can be any byte that is not ASCII, and `m` is one in `3m 20s`;
  # the micro sign and the Greek mu before `s` are two bytes each)
  unit <- paste0("(?:(?:[mnu]|\\xc2\\xb5|\\xce\\xbc)?s|(?:m|milli)?sec(?:ond)?s?|min(?:ute)?s?|",
                 "m(?=\\s+[0-9.,]+\\s*s)|h(?:(?:ou)?rs?)?)")
  unit <- paste0(unit, "(?![A-Za-z0-9_\\x80-\\xff])")
  # (`?>`: a number is not tried again with fewer digits, which takes very long with a thousand)
  timed <- gregexpr(sprintf("(?>%s)(?=(?:,[0-9]+)?\\s*%s)", re, unit), s, perl = TRUE, useBytes = TRUE)
  list(numbers = regmatches(s, at), at = at, timed = Map(function(m, t) m[m > 0L] %in% t, at, timed),
       form = gsub(": #", ":#", form, fixed = TRUE))
}

# A code for each of the numbers `x`: the same for those at the same `place` that are the same
# within `tol`, as digits_within() has it, or, where `tol` is NULL, have the same digits.
number_codes <- function(place, x, tol) {
  value <- suppressWarnings(as.numeric(x))
  id <- paste(place, x)
  k <- which(!duplicated(id))
  k <- k[order(place[k], value[k])]
  code <- integer(length(k))
  first <- k[1L]  # the smallest of those with the same code
  for (i in seq_along(k)) {
    apart <- abs(value[k[i]] - value[first])
    if (place[k[i]] != place[first] || !(x[k[i]] == x[first] || !is.null(tol) && is.finite(apart) &&
                                         apart <= max(1e-10, tol * abs(value[c(first, k[i])])))) first <- k[i]
    code[i] <- first
  }
  code[match(id, id[k])]
}

# The rows of told_rows() as a small diff, NULL without any; of rows of line_diff(), which have
# no lines for a rule, the lines themselves. An empty line parts a line that is gone from one
# that is new at another place, which would read as the one that replaced it.
changed_text <- function(rows) {
  if (!length(rows)) return(NULL)
  op <- vapply(rows, `[[`, "", 1L)
  side <- function(from_end, none) ifelse(op == none, NA, vapply(rows, function(r) r[[length(r) - from_end]], ""))
  small_diff(side(1L, "+"), side(0L, "-"), apart = which(op == "-" & c(op[-1L], "") == "+"))
}

# Texts of the two versions as a small diff: each line of `a` after "- ", each of `b` after
# "+ ", and below the text of `a` the one of `b` that replaced it. NA is no text. Below the
# elements `apart` of `a` comes an empty line.
small_diff <- function(a, b, apart = integer()) {
  marked <- function(x, sign) {
    # (a line end more, as strsplit() drops an empty last line)
    l <- strsplit(paste0(as_utf8(x), "\n"), "\n", fixed = TRUE)
    l <- vapply(l, function(l) paste(ifelse(nzchar(l), paste(sign, l), sign), collapse = "\n"), "")
    ifelse(is.na(x), NA_character_, l)
  }
  both <- rbind(marked(a, "-"), marked(b, "+"))
  both[2L, apart] <- ""
  paste(both[!is.na(both)], collapse = "\n")
}

# The change of a text as a small diff where the candidate's text says too little for a rule:
# an empty one and one with a wildcard would accept others.
text_lines <- function(base, cand) {
  cand <- as_utf8(cand)
  if (is.na(cand) || !(cand %in% c("", "NA") || grepl("[*?]", cand) || startsWith(cand, diff_mark))) return(NA_character_)
  small_diff(base, cand)
}

# Numbers that moved (relative change above tol, an NA appearing or going away, or an
# infinite value becoming finite or changing sign), tiny differences below tol
# (counted), changed short strings, paths one side lacks (what a longer or shorter
# vector or table has more of; shape_diff() labels these).
value_diff <- function(va, vb, tol) {
  # paths must be unique to be matched; the runner numbers repeated ones
  va$path <- number_duplicate_paths(va$path)
  vb$path <- number_duplicate_paths(vb$path)
  path <- unique(c(va$path, vb$path))
  if (!length(path)) {
    return(list(n_compared = 0L, n_changed = 0L, n_tiny = 0L, tiny_max_rel = 0,
                changed = list(), text_changed = list(), only_base = list(), only_cand = list()))
  }
  of_a <- match(path, va$path)
  of_b <- match(path, vb$path)
  m <- list(path = path, value.a = va$value[of_a], text.a = va$text[of_a],
            value.b = vb$value[of_b], text.b = vb$text[of_b])
  in_a <- !is.na(of_a)
  in_b <- !is.na(of_b)
  both <- in_a & in_b
  num <- both & is.na(m$text.a) & is.na(m$text.b)
  diff <- abs(m$value.a - m$value.b)
  rel <- diff / pmax(abs(m$value.a), 1e-12)
  na_flip <- num & (is.na(m$value.a) != is.na(m$value.b))
  inf_flip <- num & !is.na(m$value.a) & !is.na(m$value.b) &
    (is.infinite(m$value.a) | is.infinite(m$value.b)) & m$value.a != m$value.b
  changed <- num & ((!is.na(rel) & rel > tol & diff > 1e-10) | na_flip | inf_flip)
  tiny <- num & !changed & !is.na(rel) & rel > 1e-8 & diff > 1e-12
  # a number in one version and a string in the other: the same when the string says
  # that number (the changed class is labelled by itself), else both as text
  mixed_a <- both & is.na(m$text.a) & !is.na(m$value.a) & !is.na(m$text.b)
  mixed_b <- both & is.na(m$text.b) & !is.na(m$value.b) & !is.na(m$text.a)
  as_number <- suppressWarnings(as.numeric(ifelse(mixed_a, m$text.b, ifelse(mixed_b, m$text.a, NA))))
  number <- ifelse(mixed_a, m$value.a, m$value.b)
  says_it <- (mixed_a | mixed_b) & !is.na(as_number) &
    (as_number == number | (is.finite(number) & abs(as_number - number) <= tol * pmax(abs(number), 1e-12)))
  m$text.a[mixed_a] <- vapply(m$value.a[mixed_a], fmt_num, "")
  m$text.b[mixed_b] <- vapply(m$value.b[mixed_b], fmt_num, "")
  # (a text in one version only differs: NA is none, and `==` says nothing of it)
  txt_changed <- both & !says_it & (is.na(m$text.a) != is.na(m$text.b) | (m$text.a != m$text.b) %in% TRUE)
  pick <- function(rows, cols) {
    unname(do.call(Map, c(list(function(...) list(...)), unname(lapply(m[cols], `[`, rows)), USE.NAMES = FALSE)))
  }
  list(
    n_compared = sum(num), n_changed = sum(changed), n_tiny = sum(tiny),
    tiny_max_rel = if (any(tiny)) max(rel[tiny]) else 0,
    changed = pick(changed, c("path", "value.a", "value.b")),
    text_changed = pick(txt_changed, c("path", "text.a", "text.b")),
    only_base = pick(in_a & !in_b, c("path", "value.a", "text.a")),
    only_cand = pick(!in_a & in_b, c("path", "value.b", "text.b"))
  )
}

# The objects both versions have (`a` and `b`, the runner's shapes) whose class, size or
# names differ, as rows of path, baseline, candidate and which of the three differs
# ("class", "size" or "names"). Those whose shape differs between the two runs of a
# version (`noisy`) are left out. A size is compared with one of the same sort (rows
# with rows, a length with a length) unless the class is the same, and names only where
# the size is: more or fewer elements already say so. Names are compared as a set, since
# rows and elements are matched by name. A list whose element names struct_paths() found
# added or removed (`elements`) is labelled field_added or field_removed, and again here only
# where those do not say it all (`listed`).
shape_diff <- function(a, b, noisy = character(), elements = character()) {
  rows <- list()
  j <- match(a$path, b$path)
  sort_of <- function(size) sub("s$", "", gsub("[0-9]+", "#", size))
  # a plain vector of nothing but NA is no other class than the vector it stands for:
  # what its values became says it
  all_na <- function(class) class == "logical (NA)"
  is_plain <- function(class) {
    class %in% c("logical (NA)", "logical", "numeric", "character", "factor", "ordered/factor", "Date", "POSIXct/POSIXt")
  }
  for (i in which(!is.na(j) & !a$path %in% noisy)) {
    k <- j[i]
    keys <- list(a$keys[[i]], b$keys[[k]])
    # (where one version's names are not recorded, which are gone or new is not known)
    if (anyNA(unlist(keys))) keys <- list(NULL, NULL)
    # (in the same order in every session)
    only_in <- function(x, y) sort(as.character(setdiff(x, y)), method = "radix")
    gone <- only_in(keys[[1L]], keys[[2L]])
    new <- only_in(keys[[2L]], keys[[1L]])
    parent <- if (a$path[i] == "(value)") "" else paste0(a$path[i], a$sep[i])
    named <- length(c(gone, new)) > 0L
    # (those say it all where the candidate's elements have names, and the baseline's, if it has any)
    has_names <- lengths(keys) > 0L | c(a$size[i] %in% "length 0", FALSE)
    listed <- named && all(has_names) && identical(a$sep[i], b$sep[k]) && !is.na(a$sep[i]) &&
      all(paste0(parent, c(gone, new)) %in% elements)
    text <- function(max) c(names_text(gone, keys[[1L]], max), names_text(new, keys[[2L]], max))
    same_class <- a$class[i] == b$class[k] || (all_na(a$class[i]) && is_plain(b$class[k])) ||
      (all_na(b$class[k]) && is_plain(a$class[i]))
    sizes <- c(a$size[i], b$size[k])
    same_sort <- same_class || identical(sort_of(sizes[1L]), sort_of(sizes[2L]))
    # a rule needs all the names, as a class or a size does not say which have changed with it,
    # and the sizes that get no row of their own, as that of what was NULL
    all <- if (!listed) rbind(if (!same_sort) sizes, if (named) text(Inf))
    add <- function(base, cand, what) {
      change <- if (what != "names") c(base, cand)
      lines <- small_diff(c(change[1L], all[, 1L]), c(change[2L], all[, 2L]))
      rows[[length(rows) + 1L]] <<- list(a$path[i], base, cand, what, lines)
    }
    if (!same_class) add(sub(" (NA)", "", a$class[i], fixed = TRUE), sub(" (NA)", "", b$class[k], fixed = TRUE), "class")
    if (listed) next
    if (!anyNA(sizes) && sizes[1] != sizes[2]) {
      if (same_sort) add(sizes[1], sizes[2], "size")
    } else if (same_class && named) {
      few <- text(5L)
      add(few[1L], few[2L], "names")
    }
  }
  rows
}

# The columns that a table has in one version (`a`, the runner's shapes) and not in the other
# (`b`), of the tables both have. The runner's struct_paths() names a column only where names lead
# to its table, at most three levels down, and two columns of one name once.
lost_columns <- function(a, b) {
  i <- which(!is.na(a$table))  # (a run of an earlier version has no `table`)
  a$path[i[a$path[a$table[i]] %in% b$path & !a$path[i] %in% b$path]]
}

# Those of the elements `paths` of one version (`a`, the runner's shapes) that are in an object of
# which the other (`b`) has noted the class only, as it is of `skip_classes` there: whether it has
# them as well is not known. Such an object has no names on record (NA), as one over a size cap has
# none, but nor has it columns or, if it is no table, a size.
in_skipped <- function(paths, a, b) {
  if (is.null(b$table)) return(character())
  known <- !vapply(b$keys, anyNA, NA) | seq_along(b$path) %in% b$table | grepl("^length| x ", b$size)
  skipped <- intersect(b$path[!known], a$path)
  if (!length(skipped)) return(character())
  inside <- vapply(paths, function(p) any(startsWith(p, paste0(rep(skipped, each = 3L), c("$", "@", "[[")))), NA)
  # (what is in a value that is shown has no name before its own; that value comes last)
  shown <- if ("(value)" %in% skipped) a$path[-seq_len(match("(value)", a$path))]
  paths[inside | paths %in% shown]
}

# The first few of the names only one version has.
names_text <- function(x, all, max) {
  if (is.null(all)) return("no names")
  if (!length(x)) return("no such names")
  paste0(paste(utils::head(x, max), collapse = ", "),
         if (length(x) > max) sprintf(" and %d more", length(x) - max) else "")
}

# The objects that shape_diff() reports changed (`rows`), that have a size in both versions and
# whose elements have no names in both versions to be matched by: vectors (`vectors`) and
# tables (`tables`, whose rows can still be keyed by a column; text_in_order() sees that from
# their paths). `a` and `b` are the runner's shapes, which it needs too.
resized_objects <- function(rows, a, b) {
  path <- unique(vapply(rows %||% list(), `[[`, "", 1L))
  size <- function(s, path) s$size[match(path, s$path)]
  path <- path[!is.na(size(a, path)) & !is.na(size(b, path))]
  is_table <- grepl(" rows?$", size(a, path)) & grepl(" rows?$", size(b, path))
  named <- intersect(a$path[lengths(a$keys) > 0L], b$path[lengths(b$keys) > 0L])
  list(vectors = setdiff(path[!is_table], named), tables = path[is_table], shapes = list(a, b))
}

# The elements of a vector, or of one column of a table, in order, as rows of a run's values
# `v`: NULL unless all are known and text. `s` are the run's shapes, `path` is where the
# elements are (see element_paths()) and `object` the vector or the table itself. They are looked
# up by their names, or by their places without any. The column that gives the rows of a table
# their names (row_keys() in the runner) is not among the values: its elements are those names.
elements_in_order <- function(v, s, path, object) {
  i <- match(object, s$path)
  n <- as.numeric(gsub("[^0-9]", "", s$size[i]))
  keys <- s$keys[[i]]
  at <- element_paths(path, keys %||% if (n <= nrow(v)) seq_len(n))
  if (is.null(keys) && n == 1 && path == object) at <- path
  if (length(at) != n || anyNA(keys)) return(NULL)  # as over a size cap
  # (of a name that occurs twice, the second is `x[a]#2` and its key `a#2`)
  k <- match(at, sub("\\](#[0-9]+)$", "\\1]", v$path))
  text <- s$class[match(path, s$path)] %in% c("character", "factor", "ordered/factor")
  found <- if (!anyNA(k)) v[k, ] else if (all(is.na(k)) && text && length(keys)) {
    # (a missing text is the key `<NA>`)
    data.frame(path = NA_character_, value = NA_real_, text = replace(keys, keys %in% "<NA>", NA), stringsAsFactors = FALSE)
  }
  if (all(is.na(found$value))) found
}

# The paths of the elements `i` (names or places) of what is at `path`: `x[3]` of `x`. Of a column
# that is a matrix or a list, `path` has a mark where they go: `x$m[<mark>,sd]`, `x$l[[<mark>]]`.
element_paths <- function(path, i) {
  ends <- strsplit(path, place_mark, fixed = TRUE)[[1L]]
  if (length(ends) == 2L) paste0(rep(ends[1L], length(i)), i, rep(ends[2L], length(i))) else
    sprintf("%s[%s]", if (path == "(value)") "" else path, i)
}

place_mark <- "\001"

# The text of the vectors and table columns in `resized` (from resized_objects()) matched
# in order, as the lines of the console output are, and not place by place: one element
# put in at the start would change every place after it, and the size says that already.
# Returns, as value_diff() does, the text that was replaced (`text_changed`, by its place
# in `va`) and what only one side has (`only_base`, `only_cand`, by its own place), without
# the paths in `noise`, and the paths of all the elements it matched (`base`, `cand`).
# `texts` says, as a small diff for each of the objects, which texts are gone and which are
# new, as a size does not. Where the elements have names in one version only, by which none
# is compared, the replaced ones are among them.
text_in_order <- function(va, vb, resized, noise) {
  out <- list(base = character(), cand = character(), text_changed = list(), only_base = list(), only_cand = list(),
              texts = list())
  if (!length(c(resized$vectors, resized$tables))) return(out)
  # the elements numbered by place, by the object they are in (`x[3]` is in `x`, and an only
  # element is `x`), in the order of the values, which is the same in every session. Those of a
  # column that is a matrix are in one of its columns, and an only text of each element of one
  # that is a list is in the list (see element_paths())
  columns <- unlist(lapply(resized$shapes, function(s) s$path[!is.na(s$table)]))
  by_object <- function(v) {
    obj <- sub("\\[[0-9]+\\]$", "", v$path)
    obj <- ifelse(obj == v$path, NA, ifelse(nzchar(obj), obj, "(value)"))
    for (cell in c("(?<!\\[)(\\[)[0-9]+(,.*\\])$", "(\\[\\[)[0-9]+(\\]\\])$")) {
      k <- grep(cell, v$path, perl = TRUE)
      k <- k[sub(cell, "", v$path[k], perl = TRUE) %in% columns]
      obj[k] <- sub(cell, paste0("\\1", place_mark, "\\2"), v$path[k], perl = TRUE)
    }
    only <- v$path %in% resized$vectors
    obj[only] <- v$path[only]
    split(seq_along(obj), factor(obj, unique(obj[!is.na(obj)])))
  }
  in_a <- by_object(va)
  in_b <- by_object(vb)
  # which elements of `a` and `b` belong together, as the rows of a line diff do
  match_up <- function(a, b) {
    # (as codes, so that NA is a text like any other)
    texts <- unique(c(a$text, b$text))
    code <- function(v) as.character(match(v$text, texts))
    op <- vapply(line_diff(code(a), code(b)), `[[`, "", 1L)
    i <- cumsum(op != "+")
    j <- cumsum(op != "-")
    list(op = op, i = i, j = j, random_a = op != "+" & a$path[pmax(i, 1L)] %in% noise$base,
         random_b = op != "-" & b$path[pmax(j, 1L)] %in% noise$cand)
  }
  # the vector itself, or the innermost table that has it for a column, as columns have no size
  # of their own (a step's value has no name: its elements are `[3]`, its columns' `col[3]`)
  sizes <- do.call(rbind, lapply(resized$shapes, function(s) data.frame(path = s$path, size = s$size)))
  tables <- sizes$path[grepl(" rows?$", sizes$size)]
  columns_of <- sub("^\\(value\\)\\$$", "", sprintf("%s$", tables))
  # (`x[3]` can be of an `x` that is assigned, or of the column `x` of a table that is shown: of
  # the first where there are as many as its size says)
  size_of <- function(obj) {
    vapply(resized$shapes, function(s) sum(as.numeric(gsub("[^0-9]", "", s$size[s$path %in% obj])), na.rm = TRUE), 0)
  }
  object_of <- function(obj) {
    if (obj %in% resized$vectors || all(size_of(obj) == c(length(in_a[[obj]]), length(in_b[[obj]])))) return(obj)
    k <- which(startsWith(obj, columns_of))
    tables[k[which.max(nchar(columns_of[k]))]]
  }
  has_names <- function(s, of) {
    keys <- s$keys[[match(of, s$path)]]
    !is.null(keys) && !identical(keys, as.character(seq_along(keys)))
  }
  for (obj in union(names(in_a), names(in_b))) {
    of <- object_of(obj)
    if (!any(of %in% c(resized$vectors, resized$tables))) next
    if (any(of %in% resized$shapes[[2L]]$paired)) next  # each element has a row of its own (paired_names())
    a <- va[in_a[[obj]], ]
    b <- vb[in_b[[obj]], ]
    by_place <- function(v) identical(v$path, obj) || identical(v$path, element_paths(obj, seq_len(nrow(v))))
    if (nrow(a) == nrow(b) && by_place(a) && by_place(b)) next  # each has a row of its own
    in_place <- all(is.na(c(a$value, b$value))) && by_place(a) && by_place(b)
    if (in_place) {
      m <- match_up(a, b)
      rows <- function(sign, make) {
        lapply(which(m$op == sign & !m$random_a & !m$random_b), function(k) make(m$i[k], m$j[k]))
      }
      out$base <- c(out$base, a$path)
      out$cand <- c(out$cand, b$path)
      out$text_changed <- c(out$text_changed, rows("~", function(i, j) list(a$path[i], a$text[i], b$text[j])))
      out$only_base <- c(out$only_base, rows("-", function(i, j) list(a$path[i], NA_real_, a$text[i])))
      out$only_cand <- c(out$only_cand, rows("+", function(i, j) list(b$path[j], NA_real_, b$text[j])))
    }
    # (of rows with names in both versions, the names say which are gone or new)
    if (all(vapply(resized$shapes, has_names, NA, of))) next
    all_a <- elements_in_order(va, resized$shapes[[1L]], obj, of)
    all_b <- elements_in_order(vb, resized$shapes[[2L]], obj, of)
    if (is.null(all_a) || is.null(all_b)) next
    m <- match_up(all_a, all_b)
    # (a replaced text has a row of its own where these are the elements matched above, unless
    # the other version's differs from run to run)
    own_rows <- in_place && identical(a$path, all_a$path) && identical(b$path, all_b$path)
    told <- m$op != "=" & !(own_rows & m$op == "~" & !m$random_a & !m$random_b)
    text <- function(x) ifelse(is.na(x), "NA", x)
    gone <- text(all_a$text[m$i[told & m$op != "+" & !m$random_a]])
    new <- text(all_b$text[m$j[told & m$op != "-" & !m$random_b]])
    out$texts[[of]] <- c(out$texts[[of]], if (length(gone)) small_diff(gone, NA), if (length(new)) small_diff(NA, new))
  }
  out
}

# The numbers and short strings of a step compared between the versions. Paths that
# differ between the two runs of a version (`noise`, by version) are left out and
# counted. With two runs per version, a number or string counts as moved only when it
# moved between every run of the baseline and every run of the candidate, as slower and
# faster need every timing beyond the other version's; those that moved between some runs
# only are counted (`n_some_runs`). The text of the objects in `resized` is matched in
# order (text_in_order()).
moved_values <- function(base, cand, noise, tol, resized = list()) {
  noisy <- unique(unlist(noise))
  compare <- function(va, vb) {
    text <- text_in_order(va, vb, resized, noise)
    # (an only element, `x`, is compared with the first of several, `x[1]`)
    keep <- function(v, matched) {
      v <- v[!v$path %in% c(noisy, matched), , drop = FALSE]
      only <- v$path %in% setdiff(resized$vectors, intersect(va$path, vb$path))
      v$path[only] <- sprintf("%s[1]", sub("^\\(value\\)$", "", v$path[only]))
      v
    }
    d <- value_diff(keep(va, text$base), keep(vb, text$cand), tol)
    d$texts <- if (length(text$texts)) text$texts
    if (!length(c(text$base, text$cand))) return(d)
    paths <- unique(c(va$path, vb$path))
    for (part in c("text_changed", "only_base", "only_cand")) {
      rows <- c(d[[part]], text[[part]])
      d[[part]] <- rows[order(match(vapply(rows, `[[`, "", 1L), paths))]
    }
    d
  }
  out <- compare(base[[1]], cand[[1]])
  if (length(noisy)) out$n_unstable <- length(noisy)
  moved <- function(v) vapply(c(v$changed, v$text_changed), function(r) as.character(r[[1]]), "")
  # nothing moved between the first runs: the other pairs of runs cannot add a change
  if (!length(moved(out))) return(out)
  pairs <- list(list(base[[2]], cand[[2]]), list(base[[1]], cand[[2]]), list(base[[2]], cand[[1]]))
  pairs <- Filter(function(p) !is.null(p[[1]]) && !is.null(p[[2]]), pairs)
  if (!length(pairs)) return(out)
  everywhere <- Reduce(intersect, lapply(pairs, function(p) moved(compare(p[[1]], p[[2]]))), moved(out))
  some <- setdiff(moved(out), everywhere)
  if (length(some)) {
    within <- function(rows) Filter(function(r) r[[1]] %in% everywhere, rows)
    out$changed <- within(out$changed)
    out$text_changed <- within(out$text_changed)
    out$n_changed <- length(out$changed)
    out$n_some_runs <- length(some)
  }
  out
}

rel_change <- function(a, b) {
  if (is.na(a) || is.na(b) || a == 0) return(NA_real_)
  (b - a) / abs(a)
}

# (with the digits that tell apart two numbers further from each other than `tol`)
fmt_num <- function(v, tol = 1e-4) {
  if (is.na(v)) "NA" else format(v, digits = min(15, max(7, ceiling(-log10(tol)) + 1)), decimal.mark = ".")
}

fmt_sec <- function(s) sprintf("%.3f s", s)

class_str <- function(cl) paste(cl %||% character(), collapse = "/")

# Share of pixels that differ between two PNG files (any channel), or NA when the
# images differ in size or cannot be read.
pixel_share <- function(a, b) {
  img_a <- tryCatch(png::readPNG(a), error = function(e) NULL)
  img_b <- tryCatch(png::readPNG(b), error = function(e) NULL)
  if (is.null(img_a) || is.null(img_b) || !identical(dim(img_a), dim(img_b))) return(NA_real_)
  differ <- abs(img_a - img_b) > 1e-8
  if (length(dim(differ)) == 3L) {
    any_channel <- differ[, , 1L]
    for (k in seq_len(dim(differ)[3L])[-1L]) any_channel <- any_channel | differ[, , k]
    differ <- any_channel
  }
  mean(differ)
}

# The detail of a plot_changed row: the share of differing pixels of each image
# compared, and the images left out because their drawing differs between runs.
plot_detail <- function(share, skipped = integer()) {
  out <- if (is.null(share) || !length(share) || all(is.na(share))) "image checksums differ" else
    sprintf("%s of pixels differ", paste(ifelse(is.na(share), "size changed", fmt_share(share)), collapse = ", "))
  if (length(skipped) == 1L) out <- sprintf("%s; image %d differs between runs and is not compared", out, skipped)
  if (length(skipped) > 1L) {
    out <- sprintf("%s; images %s differ between runs and are not compared", out, paste(skipped, collapse = ", "))
  }
  out
}

fmt_share <- function(x) {
  ifelse(x > 0 & x < 0.0001, "<0.01%", sprintf("%.2f%%", 100 * x))
}

number_duplicate_paths <- function(paths) {
  if (!anyDuplicated(paths)) return(paths)
  k <- stats::ave(seq_along(paths), paths, FUN = seq_along)
  ifelse(k > 1L, paste0(paths, "#", k), paths)
}

# What the runner puts for a string of more than 120 characters (inst/runner/runner.R
# has the same text).
long_string <- function() "<more than 120 characters>"

# Whether what is at `path` is a package version, or one of several (`x[2]`), by the runner's shapes.
is_version <- function(path, shapes) {
  of <- sub("\\[[^[]*\\](#[0-9]+)?$", "", path)
  any(grepl("numeric_version", shapes$class[shapes$path %in% c(path, if (nzchar(of)) of else "(value)")], fixed = TRUE))
}

# Differences that are the package's own DESCRIPTION fields: the path's last element
# is a field of one version's installed DESCRIPTION, and the two sides are that
# field's values in the two versions. If the field is in only one of them, so is the element,
# whose value is in the record of that version's run (`runs`: the baseline's and the
# candidate's, with the paths of the differences). So is, at any path, the package's version
# as packageVersion() gives it.
own_metadata <- function(rows, desc_base, desc_cand, runs = NULL) {
  norm <- function(x) if (is.null(x) || is.na(x)) NA_character_ else gsub("\\s+", " ", trimws(x))
  # (a field of more than 120 characters is collected as long_string(); its white space
  # may be laid out otherwise here)
  is_field <- function(shown, field) {
    identical(norm(shown), norm(field)) || (identical(shown, long_string()) && nchar(norm(field)) > 100L)
  }
  fields <- union(names(desc_base), names(desc_cand))
  only_in <- function(run, path, field) is_field(run$values$text[match(path, run$values$path)], field)
  # (3.8.3 where DESCRIPTION has 3.8-3)
  version <- function(desc) if (!is.null(desc$Version)) as.character(package_version(desc$Version, strict = FALSE))
  versions <- list(version(desc_base), version(desc_cand))
  vapply(seq_len(nrow(rows)), function(i) {
    path <- rows$path[i]
    if (rows$detail[i] %in% "version" && is_field(rows$base[i], versions[[1L]]) &&
        is_field(rows$cand[i], versions[[2L]])) return(TRUE)
    if (is.na(path)) return(FALSE)
    f <- sub("^.*[$@]", "", path)  # (`Version` alone is in the value that the step shows)
    if (!f %in% fields) return(FALSE)
    switch(rows$kind[i],
      value_moved = is_field(rows$base[i], desc_base[[f]]) && is_field(rows$cand[i], desc_cand[[f]]),
      field_removed = f %in% names(desc_base) && !f %in% names(desc_cand) && only_in(runs[[1L]], path, desc_base[[f]]),
      field_added = f %in% names(desc_cand) && !f %in% names(desc_base) && only_in(runs[[2L]], path, desc_cand[[f]]),
      FALSE)
  }, logical(1))
}
