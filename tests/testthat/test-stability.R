# Each version's two runs of a step are compared with each other by the rules used
# between versions, and only what differs between them is left out of the comparison
# of the versions.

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
text_rows <- function(...) {
  v <- c(...)
  data.frame(path = names(v), value = NA_real_, text = unname(v), stringsAsFactors = FALSE)
}
compare_four <- function(base_a, base_b, cand_a, cand_b) {
  opts <- list(tol = 1e-4, min_time = 0.03, min_ratio = 1.2, min_timings = 5, plot_tol = 0, png = FALSE,
               plots_base = tempdir(), plots_cand = tempdir())
  pkgdossier:::compare_step(base_a, base_b, cand_a, cand_b, opts)
}
kinds <- function(r) r$diffs$kind
error_class <- c("simpleError", "error", "condition")
console <- function(...) run_record(transcript = c(...))
printed <- function(...) run_record(printed = c(...))
chains <- function(k, t) sprintf("Chain %d: Elapsed Time: %s seconds", k, t)
iterations <- function(v) sprintf("iter %d value %s", seq_along(v), v)

test_that("two runs of a version that agree within tol are stable", {
  r <- compare_four(run_record(values = number_rows(a = 0.1 + 0.2)), run_record(values = number_rows(a = 0.3)),
                    run_record(values = number_rows(a = 0.3)), run_record(values = number_rows(a = 0.3)))
  expect_equal(r$status, "same")
  expect_false(r$unstable$base)
  expect_null(r$noise)
  r <- compare_four(run_record(printed = "[1] 0.3000001"), run_record(printed = "[1] 0.3000002"),
                    run_record(printed = "[1] 0.3000001"), run_record(printed = "[1] 0.3000001"))
  expect_equal(r$status, "same")
  # last-bit noise near zero, printed: no further apart than value_diff() notices
  r <- compare_four(run_record(printed = "[1] 0"), run_record(printed = "[1] 2.220446e-16"),
                    run_record(printed = "[1] -1.110223e-16"), run_record(printed = "[1] 0"))
  expect_equal(r$status, "same")
})

test_that("a noisy step still shows a new error", {
  r <- compare_four(run_record(values = number_rows(a = 0.51)), run_record(values = number_rows(a = 0.73)),
                    run_record(error = "boom", error_class = error_class),
                    run_record(error = "boom", error_class = error_class))
  expect_equal(kinds(r), c("unstable", "error_new"))
  expect_equal(r$status, "error_new")
})

test_that("a number that differs between runs is left out, and the others are compared", {
  r <- compare_four(run_record(values = number_rows(a = 1, t = 0.51)), run_record(values = number_rows(a = 1, t = 0.73)),
                    run_record(values = number_rows(a = 2, t = 0.6)), run_record(values = number_rows(a = 2, t = 0.9)))
  expect_equal(r$status, "changed")
  expect_equal(kinds(r), c("unstable", "value_moved"))
  expect_equal(r$diffs$path[2], "a")
  expect_equal(r$values$n_unstable, 1L)
  expect_equal(r$noise$base$values, "t")
  # the unstable row keeps the sides accept rules match on
  expect_equal(r$diffs$base[1], "differs between runs")
  expect_equal(r$diffs$cand[1], "differs between runs")
  expect_true(is.na(r$diffs$path[1]))
  expect_match(r$diffs$detail[1], "baseline disagree in 1 value; .*those parts are not compared")
})

test_that("a number moves only when it moves between every run of each version", {
  r <- compare_four(run_record(values = number_rows(b = 1.00009)), run_record(values = number_rows(b = 1)),
                    run_record(values = number_rows(b = 0.99991)), run_record(values = number_rows(b = 1)))
  expect_equal(r$status, "same")
  expect_equal(r$values$n_some_runs, 1L)
  r <- compare_four(run_record(values = number_rows(b = 1.00001)), run_record(values = number_rows(b = 1)),
                    run_record(values = number_rows(b = 1.0003)), run_record(values = number_rows(b = 1.00031)))
  expect_equal(kinds(r), "value_moved")
  # a short string that changed between every pair of runs, beside a number that moved
  # between some pairs only
  mixed <- function(b, s) rbind(number_rows(b = b), text_rows(s = s))
  r <- compare_four(run_record(values = mixed(1.00009, "x")), run_record(values = mixed(1, "x")),
                    run_record(values = mixed(0.99991, "y")), run_record(values = mixed(1, "y")))
  expect_equal(kinds(r), "value_moved")
  expect_equal(r$diffs$path, "s")
  expect_equal(r$values$n_some_runs, 1L)
})

test_that("printed lines change only when they change between the first and between the second runs", {
  # each version's runs agree within tol; the first runs differ beyond it, the second
  # runs not at all
  r <- compare_four(run_record(printed = "[1] 1.00009", values = number_rows(b = 1.00009)),
                    run_record(printed = "[1] 1", values = number_rows(b = 1)),
                    run_record(printed = "[1] 0.99991", values = number_rows(b = 0.99991)),
                    run_record(printed = "[1] 1", values = number_rows(b = 1)))
  expect_equal(r$status, "same")
  expect_true(r$printed_digits_only)
  expect_equal(r$values$n_some_runs, 1L)
  r <- compare_four(printed("[1] 1.00001"), printed("[1] 1"), printed("[1] 1.0003"), printed("[1] 1.00031"))
  expect_equal(kinds(r), "output_changed")
  # a change each version prints alike in both its runs is kept, although the diff of
  # the second runs, where a moving line comes and goes, puts 0.9 beside a moving line
  r <- compare_four(printed("[1] 0.097", "[1] 0.220", "[1] 0.5", "done"),
                    printed("[1] 0.898", "[1] 0.288", "[1] 0.5", "done"),
                    printed("[1] 0.756", "[1] 0.040", "[1] 0.9", "done"),
                    printed("[1] 0.592", "[1] 0.9", "done"))
  expect_true("output_changed" %in% kinds(r))
  expect_equal(r$diffs$base[r$diffs$kind == "output_changed"], "[1] 0.5")
  expect_equal(r$diffs$cand[r$diffs$kind == "output_changed"], "[1] 0.9")
})

test_that("lines that differ between runs are left out, and the other lines are compared", {
  # a new line beside a printed number that moves between runs
  base <- function(i) c("Coefficients:", sprintf("(Intercept) %s", c("0.513", "0.731")[i]), "x 0.5")
  r <- compare_four(run_record(printed = base(1)), run_record(printed = base(2)),
                    run_record(printed = c(base(1), "Variance basis: REML")),
                    run_record(printed = c(base(2), "Variance basis: REML")))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  expect_equal(r$diffs$cand[2], "Variance basis: REML")
  # a package's own timings beside a changed message
  console <- function(t, n) c(sprintf("bmerge done in %ss", t), sprintf("Assigning to %d row subset", n))
  r <- compare_four(run_record(transcript = console("0.001", 3)), run_record(transcript = console("0.002", 3)),
                    run_record(transcript = console("0.003", 4)), run_record(transcript = console("0.004", 4)))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  expect_equal(r$diffs$base[2], "Assigning to 3 row subset")
  # a real change beside a random number of the same form
  r <- compare_four(run_record(printed = c("[1] 10", "[1] 0.2875775")), run_record(printed = c("[1] 10", "[1] 0.7883051")),
                    run_record(printed = c("[1] 11", "[1] 0.4089769")), run_record(printed = c("[1] 11", "[1] 0.8830174")))
  expect_equal(r$diffs$cand[kinds(r) == "output_changed"], "[1] 11")
  # a timing line the candidate no longer prints is a change; its numbers alone are not
  r <- compare_four(run_record(transcript = c("took 0.1 s", "done")), run_record(transcript = c("took 0.2 s", "done")),
                    run_record(transcript = "done"), run_record(transcript = "done"))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  r <- compare_four(run_record(transcript = "took 0.1 s"), run_record(transcript = "took 0.2 s"),
                    run_record(transcript = "took 0.3 s"), run_record(transcript = "took 0.4 s"))
  expect_equal(kinds(r), "unstable")
  expect_true(r$transcript_noise_only)
  # a printed number that moves between runs, where the candidate prints another line
  r <- compare_four(printed("[1] 0.2875775"), printed("[1] 0.7883051"), printed("Error: singular"),
                    printed("Error: singular"))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  # a number that differs between runs within tol does not hide a real change of its line
  lines <- function(a, t) run_record(transcript = c(paste("a", a), paste("t", t)))
  r <- compare_four(lines("0.5000001", "0.1"), lines("0.5000002", "0.2"), lines("0.7", "0.3"), lines("0.7", "0.4"))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  expect_equal(r$diffs$cand[2], "a 0.7")
})

test_that("a version that prints fewer lines of a form whose numbers move has changed", {
  r <- compare_four(console(chains(1:4, c("0.11", "0.12", "0.13", "0.14"))),
                    console(chains(1:4, c("0.21", "0.22", "0.23", "0.24"))),
                    console(chains(1:2, c("0.31", "0.32"))), console(chains(1:2, c("0.41", "0.42"))))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  expect_equal(r$diffs$detail[2], "0 line(s) changed, 2 removed, 0 added")
  # as many chains in both versions: only their times differ, between runs
  r <- compare_four(console(chains(1:4, c("0.11", "0.12", "0.13", "0.14"))),
                    console(chains(1:4, c("0.21", "0.22", "0.23", "0.24"))),
                    console(chains(1:4, c("0.31", "0.32", "0.33", "0.34"))),
                    console(chains(1:4, c("0.41", "0.42", "0.43", "0.44"))))
  expect_equal(kinds(r), "unstable")
  r <- compare_four(console(iterations(c("3.1", "2.1", "1.1"))), console(iterations(c("3.2", "2.2", "1.2"))),
                    console(iterations(c("3.3", "2.3"))), console(iterations(c("3.4", "2.4"))))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  expect_equal(r$diffs$base[2], "iter 3 value 1.1")
  r <- compare_four(console(iterations(c("3.1", "2.1"))), console(iterations(c("3.2", "2.2"))),
                    console(iterations(c("3.3", "2.3", "1.3"))), console(iterations(c("3.4", "2.4", "1.4"))))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  expect_equal(r$diffs$cand[2], "iter 3 value 1.3")
  # 5 or 6 iterations under the baseline and 8 under the candidate: 2 more than any
  # baseline run prints
  r <- compare_four(console(iterations(1:5 + 0.1)), console(iterations(1:6 + 0.2)),
                    console(iterations(1:8 + 0.3)), console(iterations(1:8 + 0.4)))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  expect_equal(r$diffs$detail[2], "0 line(s) changed, 0 removed, 2 added")
  expect_equal(r$diffs$cand[2], "iter 7 value 7.3")
  # 5 or 6 under the baseline, 6 or 7 under the candidate: no change both pairs of
  # runs show
  r <- compare_four(console(iterations(1:5 + 0.1)), console(iterations(1:6 + 0.2)),
                    console(iterations(1:6 + 0.3)), console(iterations(1:7 + 0.4)))
  expect_equal(kinds(r), "unstable")
})

test_that("a line is compared by its place, not by the text of other lines", {
  # line 1 is TRUE or FALSE from run to run; line 2 is TRUE in the baseline, FALSE in
  # the candidate. The baseline's second run prints a FALSE its first run lacks, so the
  # candidate's FALSE is left out, and the baseline's TRUE is gone
  r <- compare_four(printed("[1] TRUE", "[1] TRUE"), printed("[1] FALSE", "[1] TRUE"),
                    printed("[1] TRUE", "[1] FALSE"), printed("[1] FALSE", "[1] FALSE"))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  expect_equal(r$diffs$base[2], "[1] TRUE")
  expect_equal(r$diffs$detail[2], "0 line(s) changed, 1 removed, 0 added")
  # a timing line the candidate prints in every run, in one place or another, and the
  # baseline never
  r <- compare_four(console("A"), console("A"), console("took 0.3 s", "A"), console("A", "took 0.4 s"))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  expect_equal(r$diffs$cand[2], "took 0.3 s")
  # a line the baseline prints twice, the candidate once or not at all
  r <- compare_four(console("A", "S 1", "S 2"), console("A", "S 1", "S 2"), console("A", "S 1"), console("A"))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  expect_equal(r$diffs$detail[2], "0 line(s) changed, 1 removed, 0 added")
  # of two notes, the first comes and goes, the last is always printed
  r <- compare_four(console("note", "A", "note"), console("A", "note"), console("A"), console("A"))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  expect_equal(r$diffs$detail[2], "0 line(s) changed, 1 removed, 0 added")
  # of the baseline's two timing lines the first comes and goes, the second moves; the
  # candidate no longer prints "done"
  r <- compare_four(console("took 0.3 s", "A", "took 0.1 s", "done"), console("A", "took 0.2 s", "done"),
                    console("A", "took 0.5 s"), console("A", "took 0.6 s"))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  expect_equal(r$diffs$detail[2], "0 line(s) changed, 1 removed, 0 added")
  expect_equal(r$diffs$base[2], "done")
})

test_that("the lines that are not left out are compared with each other", {
  # the candidate prints its timing line after the coefficient, whose last digit moved
  # within tol: digits only, not a coefficient changed into a timing line
  fit <- function(...) console("Fitting model", ...)
  r <- compare_four(fit("elapsed 0.12 s", "coef 1.000001"), fit("elapsed 0.15 s", "coef 1.000001"),
                    fit("coef 1.000002", "elapsed 0.11 s"), fit("coef 1.000002", "elapsed 0.13 s"))
  expect_equal(kinds(r), "unstable")
  expect_true(r$transcript_digits_only)
  r <- compare_four(fit("elapsed 0.12 s", "coef 1.000001"), fit("elapsed 0.15 s", "coef 1.000001"),
                    fit("coef 1.5", "elapsed 0.11 s"), fit("coef 1.5", "elapsed 0.13 s"))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  expect_equal(c(r$diffs$base[2], r$diffs$cand[2]), c("coef 1.000001", "coef 1.5"))
  # a line replaced where the timing line moved: the change shown is the replaced line,
  # not the timing line, whose numbers an accepted difference could not match again
  r <- compare_four(console("x", "t 0.1"), console("x", "t 0.2"), console("t 0.3", "y"), console("t 0.4", "y"))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  expect_equal(c(r$diffs$base[2], r$diffs$cand[2]), c("x", "y"))
  expect_equal(r$diffs$detail[2], "1 line(s) changed, 0 removed, 0 added")
})

test_that("a line that comes and goes in either version is left out", {
  note <- c("A", "note: cache rebuilt")
  r <- compare_four(console("A"), console(note), console(note), console(note))
  expect_equal(kinds(r), "unstable")
  expect_true(r$transcript_noise_only)
  r <- compare_four(console(note), console(note), console("A"), console(note))
  expect_equal(kinds(r), "unstable")
  expect_true(r$transcript_noise_only)
  # printed by the first run only
  r <- compare_four(console(note), console("A"), console("A"), console("A"))
  expect_equal(kinds(r), "unstable")
  # a line in each version that comes and goes, with other text
  r <- compare_four(printed("x", "note: cache hit"), printed("x"), printed("x", "note: warm start"), printed("x"))
  expect_equal(kinds(r), "unstable")
  # a line that is one text or another in the baseline, and one of them in the candidate
  r <- compare_four(console("A", "tmp"), console("A", "note"), console("A", "note"), console("A", "note"))
  expect_equal(kinds(r), "unstable")
  # one text or another in both versions, so that both pairs of runs differ in it
  r <- compare_four(console("A", "tmp"), console("A", "note"), console("A", "note"), console("A", "tmp"))
  expect_equal(kinds(r), "unstable")
  # the candidate prints it twice in every run, the baseline at most once: one is new
  r <- compare_four(console("A"), console("A", "n"), console("A", "n", "n"), console("A", "n", "n"))
  expect_equal(kinds(r), c("unstable", "output_changed"))
  expect_equal(r$diffs$detail[2], "0 line(s) changed, 0 removed, 1 added")
  r <- compare_four(console("A"), console("A", "n"), console("A", "n"), console("A", "n", "n"))
  expect_equal(kinds(r), "unstable")
})

test_that("a line the runs print in other places is left out", {
  # each version prints its timing line in a place of its own
  r <- compare_four(console("t 0.1", "A"), console("t 0.2", "A"), console("A", "t 0.3"), console("A", "t 0.4"))
  expect_equal(kinds(r), "unstable")
  # both versions print it in one place or the other
  r <- compare_four(console("t 0.1", "A"), console("A", "t 0.2"), console("A", "t 0.3"), console("t 0.4", "A"))
  expect_equal(kinds(r), "unstable")
  r <- compare_four(printed("[1] 0.2875775", "same"), printed("[1] 0.7883051", "same"),
                    printed("same", "[1] 0.4089769"), printed("same", "[1] 0.8830174"))
  expect_equal(kinds(r), "unstable")
  # the baseline prints it in one place or the other, the candidate always after A
  r <- compare_four(console("took 0.1 s", "A"), console("A", "took 0.2 s"), console("A", "took 0.5 s"),
                    console("A", "took 0.5 s"))
  expect_equal(kinds(r), "unstable")
  expect_identical(r$noise$base$n_console, 1L)
  # the baseline prints it once or twice, the candidate once: the second runs print it
  # as often, each in a place of its own
  r <- compare_four(console("took 1 s", "A", "took 2 s"), console("took 3 s", "A"), console("A", "took 5 s"),
                    console("A", "took 6 s"))
  expect_equal(kinds(r), "unstable")
  expect_true(r$transcript_noise_only)
  # a line that comes and goes in one version is the line the other version prints
  # elsewhere: the baseline's first run and the candidate's second print the same forms
  r <- compare_four(console("took 0.8 s", "x 0.3"), console("[1] TRUE", "took 0.6 s"), console("x 0.5"),
                    console("took 0.4 s", "x 0.2"))
  expect_equal(kinds(r), "unstable")
  # one version prints its timing line last, the other first or not at all; both ways
  last <- list(console("[1] FALSE", "took 0.57 s"), console("[1] FALSE", "took 0.72 s"))
  first <- list(console("took 0.93 s", "[1] FALSE"), console("[1] FALSE", "[1] FALSE"))
  r <- compare_four(last[[1]], last[[2]], first[[1]], first[[2]])
  expect_equal(kinds(r), "unstable")
  r <- compare_four(first[[1]], first[[2]], last[[1]], last[[2]])
  expect_equal(kinds(r), "unstable")
})

test_that("warnings, element names and plots that differ between runs are left out", {
  r <- compare_four(run_record(warnings = "w"), run_record(), run_record(), run_record())
  expect_equal(kinds(r), "unstable")
  expect_equal(r$status, "unstable")
  # a warning that names a number that moves, beside a real new warning
  r <- compare_four(run_record(warnings = "max|grad| = 0.00213"), run_record(warnings = "max|grad| = 0.00214"),
                    run_record(warnings = c("max|grad| = 0.00215", "boundary (singular) fit")),
                    run_record(warnings = c("max|grad| = 0.00215", "boundary (singular) fit")))
  expect_equal(kinds(r), c("unstable", "warning_new"))
  expect_equal(r$diffs$cand[2], "boundary (singular) fit")
  # one that names such a number, in both runs of one version and in neither of the other, is new or gone
  took <- function(...) run_record(warnings = sprintf("part %d took %s s", seq_along(c(...)), c(...)))
  r <- compare_four(run_record(), run_record(), took("1.21"), took("1.35"))
  expect_equal(kinds(r), c("unstable", "warning_new"))
  expect_equal(r$diffs$cand[2], "part 1 took 1.21 s")
  expect_equal(r$diffs$lines[2], "+ part 1 took <number> s")
  r <- compare_four(took("1.21", "2.4"), took("1.35", "2.5"), run_record(), run_record())
  expect_equal(kinds(r), c("unstable", "warning_gone", "warning_gone"))
  expect_equal(r$diffs$lines[-1], c("- part 1 took <number> s", "- part 2 took <number> s"))
  # once, however often the runs give it, and also where the number differs in its last digits
  r <- compare_four(run_record(), run_record(), run_record(warnings = c("took 0.1 s", "took 0.2 s")),
                    run_record(warnings = c("took 0.3 s", "took 0.4 s")))
  expect_equal(kinds(r), c("unstable", "warning_new"))
  worker <- function(id) run_record(warnings = sprintf("worker %s died", id))
  r <- compare_four(run_record(), run_record(), worker("48213"), worker("48216"))
  expect_equal(r$diffs$lines, c(NA, "+ worker <number> died"))
  r <- compare_four(worker("1.2e-12"), worker("1.3e-12"), run_record(), run_record())
  expect_equal(r$diffs$lines, c(NA, "- worker <number> died"))
  # another number of it that is the same in each version's runs is a change of its own
  failed <- function(n, s) run_record(warnings = sprintf("%d of 100 fits failed after %s s", n, s))
  r <- compare_four(failed(3, "0.12"), failed(3, "0.15"), failed(90, "0.31"), failed(90, "0.35"))
  expect_equal(kinds(r), c("unstable", "warning_new", "warning_gone"))
  expect_equal(r$diffs$lines[-1], c("+ 90 of 100 fits failed after <number> s", "- 3 of 100 fits failed after <number> s"))
  expect_equal(kinds(compare_four(failed(3, "0.12"), failed(3, "0.15"), failed(3, "0.31"), failed(3, "0.35"))), "unstable")
  # but not where only one run gives it, or a run of the other version one like it
  expect_equal(kinds(compare_four(run_record(), run_record(), took("1.21"), run_record())), "unstable")
  expect_equal(kinds(compare_four(took("1.1"), run_record(), took("1.21"), took("1.35"))), "unstable")
  expect_equal(kinds(compare_four(run_record(), took("1.1"), took("1.21"), took("1.35"))), "unstable")
  r <- compare_four(run_record(struct = c("x", "x$t1")), run_record(struct = c("x", "x$t2")),
                    run_record(struct = c("x", "x$t3")), run_record(struct = c("x", "x$t4")))
  expect_equal(kinds(r), "unstable")
  expect_length(r$struct$only_base, 0L)
  # a drawing that differs between runs is not compared, a different number of images is
  r <- compare_four(run_record(plot_md5 = "a", files = "p.png"), run_record(plot_md5 = "b", files = "p.png"),
                    run_record(plot_md5 = "c", files = "p.png"), run_record(plot_md5 = "c", files = "p.png"))
  expect_equal(kinds(r), "unstable")
  expect_true(r$plot$unstable)
  r <- compare_four(run_record(plot_md5 = "a", files = "p1.png"), run_record(plot_md5 = "b", files = "p1.png"),
                    run_record(plot_md5 = c("c", "d"), files = c("p1.png", "p2.png")),
                    run_record(plot_md5 = c("c", "d"), files = c("p1.png", "p2.png")))
  expect_equal(kinds(r), c("unstable", "plot_changed"))
  # a number of images that differs between runs is not compared
  r <- compare_four(run_record(plot_md5 = "a", files = "p1.png"),
                    run_record(plot_md5 = c("a", "b"), files = c("p1.png", "p2.png")),
                    run_record(plot_md5 = c("a", "b"), files = c("p1.png", "p2.png")),
                    run_record(plot_md5 = c("a", "b"), files = c("p1.png", "p2.png")))
  expect_equal(kinds(r), "unstable")
  expect_match(r$diffs$detail[1], "how many images it draws")
})

test_that("an image whose drawing differs between runs is left out, and the others are compared", {
  images <- function(...) run_record(plot_md5 = c(...), files = c("p1.png", "p2.png"))
  r <- compare_four(images("a1", "b1"), images("a1", "b2"), images("A1", "b3"), images("A1", "b4"))
  expect_equal(kinds(r), c("unstable", "plot_changed"))
  expect_identical(r$noise$base$plot_images, 2L)
  expect_true(r$noise$base$plot)
  expect_true(r$plot$unstable)
  expect_match(r$diffs$detail[2], "image 2 differs between runs and is not compared")
  # only the image that differs between runs differs between the versions
  r <- compare_four(images("a1", "b1"), images("a1", "b2"), images("a1", "b3"), images("a1", "b4"))
  expect_equal(kinds(r), "unstable")
  expect_false(r$plot$changed)
  expect_true(r$plot$unstable)
})

test_that("condition classes that differ between runs are left out", {
  wc <- function(cls) list(c(cls, "warning", "condition"))
  ec <- function(cls) c(cls, "error", "condition")
  r <- compare_four(run_record(warnings = "w", warning_classes = wc("simpleWarning")),
                    run_record(warnings = "w", warning_classes = wc("myWarning")),
                    run_record(warnings = "w", warning_classes = wc("myWarning")),
                    run_record(warnings = "w", warning_classes = wc("myWarning")))
  expect_equal(kinds(r), "unstable")
  expect_match(r$diffs$detail[1], "disagree in 1 condition class;")
  r <- compare_four(run_record(warnings = "w", warning_classes = wc("simpleWarning")),
                    run_record(warnings = "w", warning_classes = wc("simpleWarning")),
                    run_record(warnings = "w", warning_classes = wc("myWarning")),
                    run_record(warnings = "w", warning_classes = wc("myWarning")))
  expect_equal(kinds(r), "condition_class_changed")
  r <- compare_four(run_record(error = "boom", error_class = ec("simpleError")),
                    run_record(error = "boom", error_class = ec("myError")),
                    run_record(error = "boom", error_class = ec("myError")),
                    run_record(error = "boom", error_class = ec("myError")))
  expect_equal(kinds(r), "unstable")
  expect_equal(r$status, "error_both")
  r <- compare_four(run_record(shown_errors = "boom", shown_error_classes = list(ec("simpleError"))),
                    run_record(shown_errors = "boom", shown_error_classes = list(ec("myError"))),
                    run_record(shown_errors = "boom", shown_error_classes = list(ec("myError"))),
                    run_record(shown_errors = "boom", shown_error_classes = list(ec("myError"))))
  expect_equal(kinds(r), "unstable")
  # an error message that differs between runs does not hide a fixed error
  r <- compare_four(run_record(error = "boom 1", error_class = ec("simpleError")),
                    run_record(error = "boom 2", error_class = ec("simpleError")), run_record(), run_record())
  expect_equal(kinds(r), c("unstable", "error_fixed"))
  expect_match(r$diffs$detail[1], "its error message")
})

test_that("a step whose runs disagree on whether it errors, or runs, is not compared", {
  r <- compare_four(run_record(), run_record(error = "boom", error_class = error_class),
                    run_record(values = number_rows(a = 2)), run_record(values = number_rows(a = 2)))
  expect_equal(r$status, "unstable")
  expect_equal(kinds(r), "unstable")
  expect_match(r$diffs$detail[1], "whether it errors; the step is not compared")
  expect_equal(r$noise$base$outcome_why, "errors")
  # R stopping in one run and an ordinary error in the other
  crash <- c("pkgdossier_crash", "error", "condition")
  r <- compare_four(run_record(error = "R stopped in this step: segfault", error_class = crash),
                    run_record(error = "bad input", error_class = error_class),
                    run_record(error = "bad input", error_class = error_class),
                    run_record(error = "bad input", error_class = error_class))
  expect_equal(kinds(r), "unstable")
  expect_match(r$diffs$detail[1], "whether it runs to its end; the step is not compared")
  expect_equal(r$noise$base$outcome_why, "ends")
  r <- compare_four(run_record(), run_record(not_run = TRUE),
                    run_record(values = number_rows(a = 0.51)), run_record(values = number_rows(a = 0.73)))
  expect_equal(kinds(r), "unstable")
  expect_match(r$diffs$detail[1], "baseline disagree in whether it runs; .*candidate disagree in 1 value")
  expect_equal(r$noise$base$outcome_why, "runs")
  expect_true(is.na(r$noise$cand$outcome_why))
})

test_that("the unstable detail counts a line or warning whose numbers move as one", {
  r <- compare_four(console(chains(1:4, c("0.11", "0.12", "0.13", "0.14"))),
                    console(chains(1:4, c("0.21", "0.22", "0.23", "0.24"))),
                    console(chains(1:4, c("0.11", "0.12", "0.13", "0.14"))),
                    console(chains(1:4, c("0.11", "0.12", "0.13", "0.14"))))
  expect_match(r$diffs$detail[1], "baseline disagree in 4 console lines;")
  expect_identical(r$noise$base$n_console, 4L)
  r <- compare_four(run_record(warnings = "max|grad| = 0.00213"), run_record(warnings = "max|grad| = 0.00214"),
                    run_record(warnings = "max|grad| = 0.00215"), run_record(warnings = "max|grad| = 0.00215"))
  expect_equal(kinds(r), "unstable")
  expect_match(r$diffs$detail[1], "baseline disagree in 1 warning;")
  expect_identical(r$noise$base$n_warnings, 1L)
  r <- compare_four(printed("[1] TRUE"), printed("[1] FALSE"), printed("[1] TRUE"), printed("[1] TRUE"))
  expect_match(r$diffs$detail[1], "baseline disagree in 1 printed line;")
  expect_identical(r$noise$base$n_printed, 1L)
  expect_identical(r$noise$base$n_console, 0L)
  r <- compare_four(console("took 0.1 s", "A"), console("A", "took 0.2 s"), console("took 0.1 s", "A"),
                    console("took 0.1 s", "A"))
  expect_match(r$diffs$detail[1], "baseline disagree in 1 console line;")
  # the record keeps what the report reads: not where the lines are, and value_runs is
  # always a list
  expect_null(r$noise$base$lines)
  expect_identical(r$noise$base$value_runs, list())
  r <- compare_four(run_record(values = NULL, warnings = "w"), run_record(values = NULL), run_record(values = NULL),
                    run_record(values = NULL))
  expect_identical(r$noise$base$value_runs, list())
})

test_that("the Markdown summary tells steps compared in part from steps not compared", {
  step <- function(id, base = NULL, cand = NULL) {
    list(id = id, unstable = list(base = !is.null(base), cand = !is.null(cand)), noise = list(base = base, cand = cand))
  }
  x <- list(meta = list(labels = list(base = "1.0.0", cand = "1.1.0")), scenarios = list(list(id = "s", steps = list(
    step("part", base = list(outcome = TRUE)),
    step("whole", base = list(outcome = TRUE), cand = list(outcome = FALSE)),
    list(id = "same", unstable = list(base = FALSE, cand = FALSE))))))
  det <- pkgdossier:::determinism_steps(x)
  expect_equal(det$part, "1.0.0 s/part")
  expect_equal(det$whole, "1.1.0 s/whole")
  expect_true(det$why)
  # a comparison made before steps were compared in part set them aside whole
  x$scenarios[[1]]$steps <- list(list(id = "old", unstable = list(base = TRUE, cand = FALSE)))
  det <- pkgdossier:::determinism_steps(x)
  expect_equal(det$whole, "1.0.0 s/old")
  expect_false(det$why)
})

test_that("a version that ran once is not checked against itself", {
  r <- compare_four(run_record(values = number_rows(a = 1)), NULL, run_record(values = number_rows(a = 2)), NULL)
  expect_equal(kinds(r), "value_moved")
  expect_false(r$unstable$base)
})

test_that("compare_runs() compares each version's runs with that version's own plots", {
  skip_if_not_installed("png")
  # four runs of one plot step, stored as run_scenarios() stores them
  work <- withr::local_tempdir("ud-stability-")
  runs <- c("base_a", "cand_a", "cand_b", "base_b")
  white <- array(1, c(10, 10, 3))
  dot <- white
  dot[1, 1, ] <- 0
  dots <- dot
  dots[10, 10, ] <- 0  # 1 pixel of 100 differs between the baseline's runs
  half <- white
  half[1:5, , ] <- 0
  images <- list(base_a = dot, base_b = dots, cand_a = half, cand_b = half)
  for (run in runs) {
    dir.create(file.path(work, "runs", run, "plots"), recursive = TRUE)
    f <- file.path(work, "runs", run, "plots", "p.png")
    png::writePNG(images[[run]], f)
    st <- run_record(id = "draw", label = "draw", files = "p.png", plot_md5 = unname(tools::md5sum(f)))
    saveRDS(list(meta = list(label = run), scenarios = list(s = list(title = "s", steps = list(draw = st)))),
            file.path(work, "runs", run, "results.rds"))
  }
  saveRDS(list(base = list(version = "1.0.0", lib = work), cand = list(version = "1.1.0", lib = work)),
          file.path(work, "versions.rds"))
  runner <- system.file("runner", "runner.R", package = "pkgdossier", mustWork = TRUE)
  saveRDS(list(plan = data.frame(run = runs), order = "abba", reps = 0L, runner = unname(tools::md5sum(runner))),
          file.path(work, "runs", "runs.rds"))
  d <- structure(list(pkg = "udfake", work = work, order = "abba"), class = "pkgdossier_dossier")
  # the baseline's runs differ within plot_tol, its first run and the candidate's
  # beyond it
  cmp <- compare_runs(d, plot_tol = 0.05, api = FALSE)
  expect_equal(differences(cmp)$kind, "plot_changed")
  expect_false(cmp$scenarios[[1]]$steps[[1]]$unstable$base)
  expect_equal(cmp$scenarios[[1]]$steps[[1]]$plot$pixel_share, 0.49)
})

test_that("an infinite value that becomes finite, or changes sign, has moved", {
  v <- pkgdossier:::value_diff(number_rows(a = Inf, b = -Inf, c = 5, d = Inf), number_rows(a = 5, b = Inf, c = Inf, d = Inf),
                               tol = 1e-4)
  expect_equal(vapply(v$changed, `[[`, "", 1L), c("a", "b", "c"))
})
