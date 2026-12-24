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
#' numbers, and strings of up to 120 characters, factors, dates and times as text. Each
#' object is compared by its class, its size (the length of a vector or list, the rows
#' of a table, the dimensions of a matrix) and its names too, and `detail` says which
#' changed: a result that got shorter is one `value_moved`, `length 5` to `length 3`,
#' not one for each element it lost. Elements and rows are matched by name where they
#' have names, so their order is not compared, and else by their place. The text of a
#' vector or table that got longer or shorter is matched in order instead, so that an
#' element put in at the start does not count as a change of every other: only text that
#' was replaced is reported beside the new size, by its place in the baseline, and the
#' report lists the elements only one version has. Not told apart are whole numbers stored
#' as integers or as doubles, and strings of more than 120 characters. Time differences
#' are compared by class and size only, since most say how long something took, and the
#' time or date of the run itself (`Sys.time()`, `Sys.Date()`) is no difference.
#'
#' **Determinism.** With `order = "abba"` each version ran twice, and its two runs of
#' a step are first compared with each other, by the same rules. What differs between
#' them comes from the step (unseeded randomness, a clock), not from the version, and is
#' left out of the comparison of the versions: the numbers and short strings, the
#' objects whose class, size or names differ, the element names, the warnings (also when only their numbers differ, as a convergence
#' warning that names its gradient), the condition classes, the images whose drawing
#' differs (when both versions draw as many images), the number of images, and the
#' lines of the console output and of the printed value that differ. The step gets an
#' `unstable` difference that says what was left out (`detail`), and the rest of the
#' step is compared as usual; a step whose only difference is `unstable` has status
#' `"unstable"`. When one run errors and the other does not, one run does not run the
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
#' **NEWS candidates.** The candidate's NEWS (`NEWS.md` or a plain-text `NEWS`, at
#' the top level or in `inst/`, or else `inst/NEWS.Rd` through the news database R
#' builds when installing it) is read from the sections written after the baseline's
#' version. For each step, the bullets that name a function of the
#' package the step uses are attached to the step and to each of its differences
#' (column `news`). A function is "used" when its name appears in the step's code,
#' when it is a method for the class of the step's last visible value (so
#' `print.myclass()` for a printed `myclass` object), or when it produced an object
#' the step uses: `fit <- fit_model(d)` in one step makes `summary(fit)` in a later
#' step use `fit_model()` too, following assignments through the scenario. An object
#' assigned anew no longer counts as made by what made its old value. A bullet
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
#'   differ between any two versions.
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
      if (!keep_metadata && nrow(rec$diffs)) {
        own <- own_metadata(rec$diffs, desc_base, desc_cand)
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
        rec$diffs$news <- vapply(seq_len(nrow(rec$diffs)), function(k) {
          b <- rank_news(rec$news, rec$diffs$kind[k], rec$diffs$path[k])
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
  accepted <- apply_accept(diffs, accept)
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
             detail = character(), news = character(), no_news = logical(),
             accepted = logical(), accepted_reason = character(), stringsAsFactors = FALSE)
}

version_labels <- function(vers) {
  b <- vers$base$version
  c <- vers$cand$version
  if (identical(b, c)) list(base = paste(b, "(baseline)"), cand = paste(c, "(candidate)")) else list(base = b, cand = c)
}

# One step: the record the report shows, plus its labelled differences.
compare_step <- function(x, x2, y, y2, opts) {
  rows <- list()
  add <- function(kind, path = NA_character_, base = NA_character_, cand = NA_character_,
                  rel = NA_real_, detail = NA_character_) {
    rows[[length(rows) + 1L]] <<- data.frame(
      kind = kind, severity = difference_kinds()[[kind]], path = path,
      base = as.character(base), cand = as.character(cand), rel_change = rel,
      detail = detail, stringsAsFactors = FALSE)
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
    if (has_shapes) rec$values$shape_changed <- shape_changed
  }
  if (!is.null(x$struct) && !is.null(y$struct)) {
    rec$struct <- list(only_base = setdiff(setdiff(x$struct, y$struct), quiet("elements")),
                       only_cand = setdiff(setdiff(y$struct, x$struct), quiet("elements")))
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
    rec$diffs <- if (length(rows)) do.call(rbind, rows) else
      empty_diffs()[, setdiff(names(empty_diffs()), c("scenario", "step", "label", "accepted", "accepted_reason"))]
    rec$kinds <- unique(rec$diffs$kind)
    rec
  }

  if (rec$unstable$base || rec$unstable$cand) {
    add("unstable", base = if (rec$unstable$base) "differs between runs" else "stable",
        cand = if (rec$unstable$cand) "differs between runs" else "stable",
        detail = noise_detail(noise$base, noise$cand))
    # when one run errors, does not run the step or does not run it to its end, and the
    # other does, nothing in the step can be compared
    if (isFALSE(noise$base$outcome) || isFALSE(noise$cand$outcome)) return(finish("unstable"))
  }
  # a condition whose class differs between the two runs of a version
  class_noise <- quiet("classes")

  eb <- x$error
  ec <- y$error
  if (!is.null(eb) || !is.null(ec)) {
    if (!is.null(eb) && !is.null(ec)) {
      if (identical(eb, ec) && !identical(x$error_class, y$error_class) && !eb %in% class_noise) {
        add("condition_class_changed", path = "error", base = class_str(x$error_class),
            cand = class_str(y$error_class), detail = eb)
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
      add("error_new", path = "error", cand = ec, detail = class_str(y$error_class))
      return(finish("error_new"))
    }
    add("error_fixed", path = "error", base = eb, detail = class_str(x$error_class))
    return(finish("error_fixed"))
  }

  # errors a chunk with error = TRUE shows are in its console output, and compared
  # there; a changed class is noted here
  if (length(x$shown_errors) || length(y$shown_errors)) rec$expected_error <- TRUE
  for (k in seq_along(x$shown_errors)) {
    j <- match(x$shown_errors[k], y$shown_errors)
    if (!is.na(j) && !identical(x$shown_error_classes[[k]], y$shown_error_classes[[j]]) &&
        !x$shown_errors[k] %in% class_noise) {
      add("condition_class_changed", path = "error", base = class_str(x$shown_error_classes[[k]]),
          cand = class_str(y$shown_error_classes[[j]]), detail = x$shown_errors[k])
    }
  }

  wb <- x$warnings %||% character()
  wc <- y$warnings %||% character()
  # a warning that differs between the two runs of a version (also only in its numbers,
  # as a convergence warning that names the gradient) is not new or gone
  noisy_warnings <- quiet("warnings")
  noisy_forms <- number_skeleton(noisy_warnings)
  noisy_warning <- function(w) w %in% noisy_warnings || number_skeleton(w) %in% noisy_forms
  for (w in setdiff(wc, wb)) if (!noisy_warning(w)) add("warning_new", path = "warning", cand = w)
  for (w in setdiff(wb, wc)) if (!noisy_warning(w)) add("warning_gone", path = "warning", base = w)
  for (w in intersect(wb, wc)) {
    cb <- x$warning_classes[[match(w, wb)]]
    cc <- y$warning_classes[[match(w, wc)]]
    if (!identical(cb, cc) && !w %in% class_noise) {
      add("condition_class_changed", path = "warning", base = class_str(cb), cand = class_str(cc), detail = w)
    }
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
  for (s in list(c("console", "transcript"), c("printed", "printed"))) {
    first <- rec[[paste0(s[2], "_diff")]]
    if (is.null(first) || (s[1] == "printed" && !isFALSE(rec$printed_same))) next
    changed <- real_changes(first, line_view(noise$base, s[1], "a"), line_view(noise$cand, s[1], "a"))
    found <- if (!length(changed)) "noise_only" else if (digits_only(changed, opts$tol)) "digits_only" else "changed"
    if (found == "changed" && !is.null(x2) && !is.null(y2) &&
        !(identical(x2[[s[2]]], x[[s[2]]]) && identical(y2[[s[2]]], y[[s[2]]]))) {
      again <- real_changes(line_diff(x2[[s[2]]], y2[[s[2]]]), line_view(noise$base, s[1], "b"),
                            line_view(noise$cand, s[1], "b"))
      if (!length(again) || digits_only(again, opts$tol)) {
        steady <- Filter(function(r) steady_change(r, x[[s[2]]], x2[[s[2]]], y[[s[2]]], y2[[s[2]]]), changed)
        if (length(steady) && !digits_only(steady, opts$tol)) {
          changed <- steady
        } else {
          found <- if (digits_only(changed, Inf)) "digits_only" else "noise_only"
        }
      }
    }
    if (found == "changed") {
      add("output_changed", path = s[1], detail = diff_detail(changed),
          base = first_change(changed, 2L), cand = first_change(changed, 3L))
    } else {
      rec[[paste0(s[2], "_", found)]] <- TRUE
    }
  }

  v <- rec$values
  if (!is.null(v)) {
    for (r in v$changed) add("value_moved", path = r[[1]], base = fmt_num(r[[2]]), cand = fmt_num(r[[3]]),
                             rel = rel_change(r[[2]], r[[3]]))
    # (a string that became or stopped being NA is shown as a number is)
    for (r in v$text_changed) add("value_moved", path = r[[1]], base = r[[2]] %|NA% "NA", cand = r[[3]] %|NA% "NA",
                                  detail = "text")
    for (r in v$shape_changed) add("value_moved", path = r[[1]], base = r[[2]], cand = r[[3]], detail = r[[4]])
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
    if (tc$min > tb$max + half_tick && ratio >= opts$min_ratio) {
      add("slower", path = "time", base = fmt_sec(tb$elapsed), cand = fmt_sec(tc$elapsed), rel = rel,
          detail = detail)
    } else if (tc$max < tb$min - half_tick && ratio <= 1 / opts$min_ratio) {
      add("faster", path = "time", base = fmt_sec(tb$elapsed), cand = fmt_sec(tc$elapsed), rel = rel,
          detail = detail)
    }
  }
  finish(step_status(vapply(rows, function(r) r$kind[1], "")))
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

# TRUE when every changed row of a line diff differs only in its numbers, as
# digits_within() decides. Lines added or removed are never digits only.
digits_only <- function(rows, tol) {
  op <- vapply(rows, `[[`, "", 1L)
  k <- op != "="
  if (!any(k)) return(FALSE)
  all(digits_within(op[k], vapply(rows[k], `[[`, "", 2L), vapply(rows[k], `[[`, "", 3L), tol))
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
  x <- suppressWarnings(as.numeric(unlist(na[as_many])))
  y <- suppressWarnings(as.numeric(unlist(nb[as_many])))
  rel <- abs(x - y) / pmax(abs(x), abs(y), 1e-12)
  # (an infinite number equals only itself)
  apart <- is.na(x) | is.na(y) | (x != y & (is.na(rel) | (rel > tol & abs(x - y) > 1e-10)))
  out[unique(row[apart])] <- FALSE
  out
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

# Numbers that moved (relative change above tol, an NA appearing or going away, or an
# infinite value becoming finite or changing sign), tiny differences below tol
# (counted), changed short strings, paths one side lacks (what a longer or shorter
# vector or table has more of; shape_diff() labels these).
value_diff <- function(va, vb, tol) {
  # paths must be unique for the merge; the runner numbers repeated ones
  va$path <- number_duplicate_paths(va$path)
  vb$path <- number_duplicate_paths(vb$path)
  m <- merge(va, vb, by = "path", all = TRUE, suffixes = c(".a", ".b"), sort = FALSE)
  if (!nrow(m)) {
    return(list(n_compared = 0L, n_changed = 0L, n_tiny = 0L, tiny_max_rel = 0,
                changed = list(), text_changed = list(), only_base = list(), only_cand = list()))
  }
  in_a <- m$path %in% va$path
  in_b <- m$path %in% vb$path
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
  txt_changed <- both & !says_it & (!is.na(m$text.a) | !is.na(m$text.b)) & !mapply(identical, m$text.a, m$text.b)
  ord <- order(match(m$path, unique(c(va$path, vb$path))))
  pick <- function(idx, cols) {
    idx <- ord[idx[ord]]
    unname(lapply(idx, function(i) unname(as.list(m[i, cols]))))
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
# added or removed (`elements`) is labelled field_added or field_removed, not again here.
shape_diff <- function(a, b, noisy = character(), elements = character()) {
  rows <- list()
  j <- match(a$path, b$path)
  sort_of <- function(size) sub("rows$", "row", gsub("[0-9]+", "#", size))
  # a plain vector of nothing but NA is no other class than the vector it stands for:
  # what its values became says it
  all_na <- function(class) class == "logical (NA)"
  is_plain <- function(class) {
    class %in% c("logical (NA)", "logical", "numeric", "character", "factor", "ordered/factor", "Date", "POSIXct/POSIXt")
  }
  for (i in which(!is.na(j) & !a$path %in% noisy)) {
    k <- j[i]
    add <- function(base, cand, what) rows[[length(rows) + 1L]] <<- list(a$path[i], base, cand, what)
    same_class <- a$class[i] == b$class[k] || (all_na(a$class[i]) && is_plain(b$class[k])) ||
      (all_na(b$class[k]) && is_plain(a$class[i]))
    if (!same_class) add(sub(" (NA)", "", a$class[i], fixed = TRUE), sub(" (NA)", "", b$class[k], fixed = TRUE), "class")
    gone <- setdiff(a$keys[[i]], b$keys[[k]])
    new <- setdiff(b$keys[[k]], a$keys[[i]])
    parent <- if (a$path[i] == "(value)") "" else paste0(a$path[i], a$sep[i])
    if (length(c(gone, new)) && !is.na(a$sep[i]) && all(paste0(parent, c(gone, new)) %in% elements)) next
    sizes <- c(a$size[i], b$size[k])
    if (!anyNA(sizes) && sizes[1] != sizes[2]) {
      if (same_class || sort_of(sizes[1]) == sort_of(sizes[2])) add(sizes[1], sizes[2], "size")
    } else if (same_class && length(c(gone, new))) {
      add(names_text(gone, a$keys[[i]]), names_text(new, b$keys[[k]]), "names")
    }
  }
  rows
}

# The first few of the names only one version has.
names_text <- function(x, all, max = 5L) {
  if (is.null(all)) return("no names")
  if (!length(x)) return("no such names")
  paste0(paste(utils::head(x, max), collapse = ", "),
         if (length(x) > max) sprintf(" and %d more", length(x) - max) else "")
}

# The objects whose size shape_diff() reports changed (`rows`) and whose elements have no
# names to be matched by: vectors (`vectors`) and tables (`tables`, whose rows can still
# be keyed by a column; text_in_order() sees that from their paths).
resized_objects <- function(rows, a, b) {
  size <- Filter(function(r) r[[4]] == "size", rows %||% list())
  path <- vapply(size, `[[`, "", 1L)
  is_table <- grepl(" rows?$", vapply(size, `[[`, "", 2L)) & grepl(" rows?$", vapply(size, `[[`, "", 3L))
  named <- c(a$path[lengths(a$keys) > 0L], b$path[lengths(b$keys) > 0L])
  list(vectors = setdiff(path[!is_table], named), tables = path[is_table])
}

# The text of the vectors and table columns in `resized` (from resized_objects()) matched
# in order, as the lines of the console output are, and not place by place: one element
# put in at the start would change every place after it, and the size says that already.
# Returns, as value_diff() does, the text that was replaced (`text_changed`, by its place
# in `va`) and what only one side has (`only_base`, `only_cand`, by its own place), without
# the paths in `noise`, and the paths of all the elements it matched (`base`, `cand`).
text_in_order <- function(va, vb, resized, noise) {
  out <- list(base = character(), cand = character(), text_changed = list(), only_base = list(), only_cand = list())
  if (!length(unlist(resized))) return(out)
  # (a step's value has no name: its elements are `[3]`, its columns' `col[3]`)
  columns_of <- sub("^\\(value\\)\\$$", "", sprintf("%s$", resized$tables))
  # the elements numbered by place, by the object they are in (`x[3]` is in `x`)
  by_object <- function(v) {
    k <- grep("\\[[0-9]+\\]$", v$path)
    obj <- sub("\\[[0-9]+\\]$", "", v$path[k])
    split(k, ifelse(nzchar(obj), obj, "(value)"))
  }
  in_a <- by_object(va)
  in_b <- by_object(vb)
  for (obj in intersect(names(in_a), names(in_b))) {
    if (!obj %in% resized$vectors && !any(startsWith(obj, columns_of))) next
    a <- va[in_a[[obj]], ]
    b <- vb[in_b[[obj]], ]
    by_place <- function(v) identical(v$path, sprintf("%s[%d]", if (obj == "(value)") "" else obj, seq_len(nrow(v))))
    if (!all(is.na(c(a$value, b$value))) || !by_place(a) || !by_place(b) || nrow(a) == nrow(b)) next
    # (as codes, so that NA is a text like any other)
    texts <- unique(c(a$text, b$text))
    code <- function(v) as.character(match(v$text, texts))
    op <- vapply(line_diff(code(a), code(b)), `[[`, "", 1L)
    i <- cumsum(op != "+")
    j <- cumsum(op != "-")
    quiet <- (op != "+" & a$path[pmax(i, 1L)] %in% noise$base) | (op != "-" & b$path[pmax(j, 1L)] %in% noise$cand)
    rows <- function(sign, make) lapply(which(op == sign & !quiet), make)
    out$base <- c(out$base, a$path)
    out$cand <- c(out$cand, b$path)
    out$text_changed <- c(out$text_changed, rows("~", function(k) list(a$path[i[k]], a$text[i[k]], b$text[j[k]])))
    out$only_base <- c(out$only_base, rows("-", function(k) list(a$path[i[k]], NA_real_, a$text[i[k]])))
    out$only_cand <- c(out$only_cand, rows("+", function(k) list(b$path[j[k]], NA_real_, b$text[j[k]])))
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
    keep <- function(v, matched) v[!v$path %in% c(noisy, matched), , drop = FALSE]
    d <- value_diff(keep(va, text$base), keep(vb, text$cand), tol)
    if (!length(text$base)) return(d)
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

fmt_num <- function(v) if (is.na(v)) "NA" else format(v, digits = 7)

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

# Differences that are the package's own DESCRIPTION fields: the path's last element
# is a field of one version's installed DESCRIPTION, and the two sides are that
# field's values in the two versions (or the field is in only one of them).
own_metadata <- function(rows, desc_base, desc_cand) {
  norm <- function(x) if (is.null(x) || is.na(x)) NA_character_ else gsub("\\s+", " ", trimws(x))
  # (a field of more than 120 characters is collected as long_string(); its white space
  # may be laid out otherwise here)
  is_field <- function(shown, field) {
    identical(norm(shown), norm(field)) || (identical(shown, long_string()) && nchar(norm(field)) > 100L)
  }
  fields <- union(names(desc_base), names(desc_cand))
  vapply(seq_len(nrow(rows)), function(i) {
    path <- rows$path[i]
    if (is.na(path) || !grepl("[$@]", path)) return(FALSE)
    f <- sub("^.*[$@]", "", path)
    if (!f %in% fields) return(FALSE)
    switch(rows$kind[i],
      value_moved = is_field(rows$base[i], desc_base[[f]]) && is_field(rows$cand[i], desc_cand[[f]]),
      field_removed = f %in% names(desc_base) && !f %in% names(desc_cand),
      field_added = f %in% names(desc_cand) && !f %in% names(desc_base),
      FALSE)
  }, logical(1))
}
