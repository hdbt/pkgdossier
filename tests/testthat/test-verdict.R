# What a comparison makes of its steps: grouped differences, the verdict line, the
# status of a step once its package's own DESCRIPTION fields are left out, the timing
# of a step not repeated under one version, and the JSON of a version whose two runs
# agree. Steps are compared from records made by hand; the status and the JSON come
# from a copy of the fixture's runs.

# One run's record of a step, as in test-stability.R: the arguments replace fields of
# a step that prints `[1] 1` and holds a = 1.
run_record <- function(...) {
  rec <- list(id = "s", kind = "chunk", label = "s", code = "f()", transcript = character(),
              printed = "[1] 1", warnings = character(), warning_classes = list(), error = NULL,
              error_class = NULL, shown_errors = character(), shown_error_classes = list(),
              elapsed = 0.01, cpu = 0.01, values = number_rows(a = 1), struct = character(),
              plot_md5 = character(), files = character(), w = 7, h = 7)
  args <- list(...)
  for (nm in names(args)) rec[nm] <- list(args[[nm]])
  if (is.null(args$warning_classes)) {
    rec$warning_classes <- rep(list(c("simpleWarning", "warning", "condition")), length(rec$warnings))
  }
  rec
}
number_rows <- function(...) {
  v <- c(...)
  data.frame(path = names(v), value = unname(v), text = NA_character_, stringsAsFactors = FALSE)
}
compare_four <- function(base_a, base_b, cand_a, cand_b) {
  opts <- list(tol = 1e-4, min_time = 0.03, min_ratio = 1.2, min_timings = 5, plot_tol = 0, png = FALSE,
               plots_base = tempdir(), plots_cand = tempdir())
  pkgdossier:::compare_step(base_a, base_b, cand_a, cand_b, opts)
}
kinds <- function(r) r$diffs$kind
error_class <- c("simpleError", "error", "condition")

# A comparison of one scenario whose steps are compare_step() records, put together
# as compare_runs() puts them together.
comparison_of <- function(...) {
  steps <- list(...)
  rows <- list()
  for (id in names(steps)) {
    if (nrow(steps[[id]]$diffs)) {
      rows[[id]] <- cbind(scenario = "s", step = id, label = id, steps[[id]]$diffs, stringsAsFactors = FALSE)
    }
    steps[[id]]$id <- id
    steps[[id]]$label <- id
    steps[[id]]$diffs <- NULL
  }
  structure(list(scenarios = list(list(id = "s", steps = unname(steps), not_run = list())),
                 differences = do.call(rbind, unname(rows))),
            class = "pkgdossier_comparison")
}

# The fixture's runs, copied, with a console line that only base_b's `meta` step
# prints: the baseline's two runs of that step disagree, and the candidate's agree.
meta_noise <- function() {
  r <- get_res()
  d <- r$d
  d$work <- file.path(tempdir(), "ud-meta-noise")
  unlink(d$work, recursive = TRUE)
  dir.create(d$work)
  file.copy(file.path(r$d$work, c("versions.rds", "runs")), d$work, recursive = TRUE)
  f <- file.path(d$work, "runs", "base_b", "results.rds")
  res <- readRDS(f)
  res$scenarios$api$steps$meta$transcript <- c(res$scenarios$api$steps$meta$transcript,
                                               "a line only this run prints")
  saveRDS(res, f)
  compare_runs(d)
}
by_id <- function(items, id) items[[which(vapply(items, `[[`, "", "id") == id)]]

test_that("a grouped change keeps a detail only when all its occurrences have it", {
  rows <- function(steps, detail) {
    data.frame(scenario = "s", step = steps, label = steps, kind = "output_changed", severity = 3L,
               path = "printed", base = "[1] 1", cand = "[1] 2", rel_change = NA_real_, detail = detail,
               news = NA_character_, no_news = TRUE, accepted = FALSE, accepted_reason = NA_character_,
               stringsAsFactors = FALSE)
  }
  d <- rows(c("a", "b", "c"), c("1 line(s) changed, 0 removed, 0 added", "1 line(s) changed, 2 removed, 0 added",
                                "1 line(s) changed, 0 removed, 0 added"))
  g <- pkgdossier:::group_differences(d)
  expect_equal(g$n, 3L)
  expect_true(is.na(g$detail))
  expect_equal(pkgdossier:::group_differences(d[c(1, 3), ])$detail, "1 line(s) changed, 0 removed, 0 added")
})

test_that("the verdict counts an unstable step as compared, unless nothing in it is compared", {
  # the baseline's two runs disagree in one number, which is left out; the rest is compared
  part <- compare_four(run_record(values = number_rows(a = 1, t = 0.51)), run_record(values = number_rows(a = 1, t = 0.73)),
                       run_record(values = number_rows(a = 1, t = 0.6)), run_record(values = number_rows(a = 1, t = 0.6)))
  expect_equal(part$status, "unstable")
  x <- comparison_of(part = part)
  v <- pkgdossier:::verdict_line(x, x$differences)
  expect_false(grepl("no step could be compared", v, fixed = TRUE))
  expect_match(v, "\\b1 unstable step\\b")
  # one run errors and the other does not, under either version: nothing in the step is
  # compared
  whole <- compare_four(run_record(), run_record(error = "boom", error_class = error_class), run_record(), run_record())
  expect_equal(whole$status, "unstable")
  x <- comparison_of(whole = whole)
  expect_match(pkgdossier:::verdict_line(x, x$differences), "no step could be compared", fixed = TRUE)
  x <- comparison_of(whole = compare_four(run_record(), run_record(), run_record(),
                                          run_record(error = "boom", error_class = error_class)))
  expect_match(pkgdossier:::verdict_line(x, x$differences), "no step could be compared", fixed = TRUE)
  x <- comparison_of(part = part, whole = whole)
  expect_match(pkgdossier:::verdict_line(x, x$differences), "\\b2 unstable steps\\b")
  # a comparison made before steps were compared in part has no noise records
  old <- part
  old$noise <- NULL
  x <- comparison_of(old = old)
  expect_match(pkgdossier:::verdict_line(x, x$differences), "no step could be compared", fixed = TRUE)
})

test_that("a step whose other differences are its package's own DESCRIPTION fields is unstable", {
  skip_if_installs()
  meta <- by_id(by_id(meta_noise()$scenarios, "api")$steps, "meta")
  expect_true(meta$own_metadata >= 1L)  # Version at least
  expect_equal(meta$kinds, "unstable")
  expect_equal(meta$status, "unstable")
})

test_that("a step not repeated under one version is timed by the captured runs of both", {
  reps <- function(s) matrix(s, 3L, 2L, dimnames = list(NULL, c("elapsed", "cpu")))
  why <- "not repeated: it changes `counter` in place"
  base <- function() run_record(elapsed = 0.4, cpu = 0.4, reps = reps(0.5))
  cand <- function(...) run_record(elapsed = 2, cpu = 2, ...)
  r <- compare_four(base(), base(), cand(not_repeated = why), cand(not_repeated = why))
  expect_null(r$not_repeated$base)
  expect_equal(r$not_repeated$cand, why)
  # the baseline's repeats are left out, so that neither version is timed by repeats
  # the other lacks
  expect_true(r$time$base$single)
  expect_equal(r$time$base$n, 2L)
  expect_equal(r$time$base$elapsed, 0.4)
  expect_equal(r$time$ratio, 5)
  expect_length(kinds(r), 0L)
  # not repeated under the baseline, in its second run only: the repeats of its first
  # run and of the candidate are left out
  r <- compare_four(base(), run_record(elapsed = 0.4, cpu = 0.4, not_repeated = why), cand(reps = reps(2)),
                    cand(reps = reps(2)))
  expect_equal(r$not_repeated$base, why)
  expect_null(r$not_repeated$cand)
  expect_true(r$time$base$single)
  expect_true(r$time$cand$single)
  expect_equal(r$time$cand$n, 2L)
  # repeated under both versions, the same timings are labelled
  r <- compare_four(base(), base(), cand(reps = reps(2)), cand(reps = reps(2)))
  expect_equal(kinds(r), "slower")
})

test_that("the JSON has null noise for a version whose two runs agree", {
  skip_if_installs()
  f <- tempfile(fileext = ".json")
  write_dossier_json(meta_noise(), f)
  doc <- jsonlite::fromJSON(f, simplifyVector = FALSE)
  expect_equal(validate_json(doc, dossier_schema()), character())
  noise <- by_id(by_id(doc$scenarios, "api")$steps, "meta")$noise
  expect_true(all(c("base", "cand") %in% names(noise)))
  expect_null(noise$cand)
  expect_true("a line only this run prints" %in% unlist(noise$base$console))
})
