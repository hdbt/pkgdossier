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

# The fixture's dossier with a copy of its runs, where `edit` changes the record of the
# `meta` step in some of the `runs`.
meta_edited <- function(runs, edit) {
  r <- get_res()
  d <- r$d
  d$work <- tempfile("ud-meta-")
  dir.create(d$work)
  file.copy(file.path(r$d$work, c("versions.rds", "runs")), d$work, recursive = TRUE)
  for (f in file.path(d$work, "runs", runs, "results.rds")) {
    res <- readRDS(f)
    res$scenarios$api$steps$meta <- edit(res$scenarios$api$steps$meta)
    saveRDS(res, f)
  }
  d
}
# With a console line that only base_b's step prints, the baseline's two runs of it disagree,
# and the candidate's agree.
meta_noise <- function() {
  compare_runs(meta_edited("base_b", function(s) {
    s$transcript <- c(s$transcript, "a line only this run prints")
    s
  }))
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
  # it is accepted when all of them are, and says how many steps it does not name
  d <- rows(letters[1:5], NA_character_)
  expect_equal(pkgdossier:::group_differences(d)$where, "s/a, s/b, s/c and 2 more")
  expect_false(pkgdossier:::group_differences(transform(d, accepted = c(TRUE, TRUE, TRUE, TRUE, FALSE)))$accepted)
  expect_true(pkgdossier:::group_differences(transform(d, accepted = TRUE))$accepted)
  # of one severity, what occurs most comes first
  expect_equal(pkgdossier:::group_differences(transform(d, cand = c("z", "y", "y", "y", "y")))$n, c(4L, 1L))
})

test_that("equal changes of two columns of a table that a step shows stay two", {
  moved <- function(steps, paths) {
    data.frame(scenario = "s", step = steps, label = steps, kind = "value_moved", severity = 2L, path = paths, base = "1",
               cand = "2", rel_change = 1, detail = NA_character_, news = NA_character_, no_news = TRUE, accepted = FALSE)
  }
  grouped <- function(...) with(pkgdossier:::group_differences(moved(...)), paste(path, n, steps))
  expect_equal(grouped("a", c("estimate[age]", "error[age]")), c("estimate[age] 1 1", "error[age] 1 1"))
  # each of them in every step that has it
  expect_equal(grouped(c("a", "a", "b", "b"), c("estimate[age]", "error[age]")), c("estimate[age] 2 2", "error[age] 2 2"))
  expect_equal(grouped(c("a", "a", "b", "c"), c("estimate[age]", "error[age]", "estimate[age]", "z[age]")),
               c("estimate[age] 2 2", "error[age] 1 1", "z[age] 1 1"))
  # but not those of objects that several steps assign, nor what several objects of a step hold
  expect_equal(grouped(c("a", "b"), c("m1[age]", "m2[age]")), "*[age] 2 2")
  expect_equal(grouped("a", c("m1$estimate[age]", "m2$estimate[age]")), "*$estimate[age] 2 1")
  # and what a function gives as another class is one change, if several steps assign two of its results
  expect_equal(grouped("a", c("n", "n.obs")), c("n 1 1", "n.obs 1 1"))
  expect_equal(grouped(c("a", "a", "b", "b"), c("m1", "m2", "m3", "m4")), "* 4 2")
  expect_equal(grouped(c("a", "a", "b"), c("m1", "m2", "m1")), "* 3 2")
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

test_that("an element that is gone is a field of DESCRIPTION if it holds what the field did", {
  skip_if_installs()
  # packageDescription() of the baseline has a field `Date` here, and so has another object of the step
  d <- meta_edited(c("base_a", "base_b"), function(s) {
    paths <- c("info$Date", "other$Date")
    s$values <- rbind(s$values, data.frame(path = paths, value = NA_real_, text = c("2020-01-01", "III")))
    s$struct <- c(s$struct, paths)
    s
  })
  f <- file.path(d$work, "versions.rds")
  vers <- readRDS(f)
  desc <- readLines(file.path(vers$base$lib, d$pkg, "DESCRIPTION"))
  vers$base$lib <- file.path(d$work, "lib")
  dir.create(file.path(vers$base$lib, d$pkg), recursive = TRUE)
  writeLines(c(desc, "Date: 2020-01-01"), file.path(vers$base$lib, d$pkg, "DESCRIPTION"))
  saveRDS(vers, f)
  cmp <- compare_runs(d)
  meta <- differences(cmp)[differences(cmp)$step == "meta", ]
  expect_equal(paste(meta$kind, meta$path), "field_removed other$Date")
  expect_equal(cmp$meta$own_metadata, get_res()$cmp$meta$own_metadata + 1L)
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
