test_that("glob_match handles wildcards, literal metacharacters and empty patterns", {
  g <- pkgdossier:::glob_match
  expect_equal(g("est$main", c("est$main", "estXmain")), c(TRUE, FALSE))
  expect_equal(g("fit_*", c("fit_a", "fit", "xfit_a")), c(TRUE, FALSE, FALSE))
  expect_equal(g("a?c", c("abc", "ac")), c(TRUE, FALSE))
  expect_equal(g("*", c("x", NA)), c(TRUE, TRUE))
  expect_equal(g("", c("x", NA)), c(TRUE, TRUE))
  expect_equal(g(NA, "x"), TRUE)
  expect_equal(g("x", NA), FALSE)
  expect_equal(g("x*", c("xy", NA)), c(TRUE, FALSE))
  expect_equal(g("ok ?", c("ok \u00e9", "ok \U0001F600", "ok")), c(TRUE, TRUE, FALSE))
  latin1 <- function(x) iconv(x, "UTF-8", "latin1")
  expect_equal(g("\u00e9 *", latin1(c("\u00e9 a", "\u00e8 a"))), c(TRUE, FALSE))
  expect_equal(g(latin1("\u00e9 *"), c("\u00e9 a", "\u00e8 a")), c(TRUE, FALSE))
  expect_equal(g("?", c("x", "caf\xe9")), c(TRUE, FALSE))  # not valid UTF-8, as a name can be
  expect_true(all(g("a$b[?] \u00e9*", latin1(paste0("a$b[", letters, "] \u00e9")))))  # more than ten
})

test_that("glob_match finds what a regular expression finds, in texts of any length", {
  g <- pkgdossier:::glob_match
  all_of <- function(chars) unique(do.call(paste0, expand.grid(rep(list(c("", chars)), 4L))))
  texts <- all_of(c("a", "\n"))
  patterns <- setdiff(all_of(c("a", "\n", "*", "?")), "")
  right <- lapply(patterns, function(p) grepl(utils::glob2rx(p), texts))
  expect_identical(lapply(patterns, g, x = texts), right)
  expect_identical(lapply(patterns, function(p) vapply(texts, g, NA, pattern = p, USE.NAMES = FALSE)), right)

  # what follows a `*` is looked for a thousand places at a time: none is left out
  far <- paste0("a", strrep("x", c(0:2, 997:1003, 1997:2003, 5000)), "bcd")
  expect_true(all(g("a*b?d", far)))
  expect_false(any(g("a*b?e", far)))

  long <- paste0(strrep("cell * %d is empty? ", 4000L), "no")  # 80,000 characters
  expect_equal(g(long, c(long, paste0(long, "!"), sub("no$", "yes", long))), c(TRUE, FALSE, FALSE))
  expect_equal(g(paste0(substr(long, 1L, 50000L), "*"), c(long, "cell")), c(TRUE, FALSE))
})

test_that("the rule written for a difference accepts it whatever its text, and no other text", {
  bar <- paste0(sprintf("\r  |%-20s| %3d%%", strrep("=", 0:20), 5L * 0:20), collapse = "")
  text <- c("Processed 5\r", bar, "a \032 b", "one\r\ntwo\n\nthree", "C:\\reports\\", "say \"hi\", twice",
            paste0(strrep("Did * converge? ", 300L), "no"), strrep("x", 3000L), "NA",
            "<U+000D> <U+001A> <U+003C>")
  rows <- function(text) {
    data.frame(kind = "warning_new", scenario = "s", step = letters[seq_along(text)],
               path = c(paste0(strrep("list(", 600L), "\r"), rep("warning", length(text) - 1L)), cand = text,
               lines = vapply(text, pkgdossier:::text_lines, "", base = NA), stringsAsFactors = FALSE)
  }
  d <- rows(text)
  rules <- tempfile(fileext = ".csv")
  accept_differences(d, rules, reason = "read")
  accepted <- function(text, by = rules) pkgdossier:::apply_accept(rows(text), by)$diffs$accepted
  expect_true(all(accepted(text)))
  expect_true(all(accepted(text, by = utils::read.csv(rules))))
  expect_true(all(accepted(text, by = d)))
  # and by the table without its column `lines`, which is read as a file is, with its codes
  expect_equal(which(!accepted(text, by = d[names(d) != "lines"])), length(text))
  # also from a comparison that an earlier version stored, whose differences have no `lines`
  stored <- tempfile(fileext = ".csv")
  accept_differences(d[names(d) != "lines"], stored)
  expect_true(all(accepted(text, by = stored)))
  accept_differences(d, rules)  # the same differences again add no rule
  expect_equal(nrow(utils::read.csv(rules)), nrow(d))
  accept_differences(rows(sub("100", "50", text))[2L, ], rules)  # another text of a step adds one
  expect_equal(nrow(utils::read.csv(rules)), nrow(d) + 1L)

  expect_false(any(accepted(paste0(text, "."))))
  expect_false(any(accepted(substr(text, 1L, nchar(text) - 1L))))
  odd <- grepl("[\r\032]", text)
  expect_equal(sum(odd), 4L)
  for (other in c("  ", "\n\n", "??")) expect_false(any(accepted(chartr("\r\032", other, text))[odd]))
  expect_equal(which(!accepted(sub("<U+000D>", "\r", text, fixed = TRUE))), length(text))

  # `?` in a rule written by hand stands for a carriage return as for any other character
  expect_equal(which(accepted(text, by = transform(d[1L, ], cand = "Processed ??"))), 1L)

  # Searching a text takes time. One that did not change is not searched, nor is one of
  # another step, nor one of many that lacks a piece of the pattern.
  testthat::local_mocked_bindings(has_parts = function(text, parts) stop("searched"))
  expect_true(all(accepted(text)))
  for (f in c("kind", "scenario", "step", "path")) {
    others <- d
    others[[f]] <- "another"
    expect_false(any(accepted(text, by = others)))
  }
  expect_false(any(pkgdossier:::glob_match("Is it right? Fit 0 *", sprintf("Is it right? Fit %d is", 1:50))))
})

# The rows of differences() for a step that two versions ran, once or twice, each run given
# as what it printed or as the parts of its record that matter.
changes <- function(base, cand, base_b = NULL, cand_b = NULL) {
  record <- function(x) {
    if (is.null(x)) return(NULL)
    if (is.character(x)) x <- list(transcript = x)
    rec <- list(id = "s", kind = "chunk", label = "s", code = "f()", transcript = character(), printed = character(),
                warnings = character(), elapsed = 0.01, cpu = 0.01, struct = character(), plot_md5 = character(),
                files = character(), w = 7, h = 7)
    rec$warning_classes <- rep(list("simpleWarning"), length(x$warnings))
    rec[names(x)] <- x
    rec
  }
  opts <- list(tol = 1e-4, min_time = 0.03, min_ratio = 1.2, min_timings = 5, plot_tol = 0, png = FALSE,
               plots_base = "", plots_cand = "")
  d <- pkgdossier:::compare_step(record(base), record(base_b), record(cand), record(cand_b), opts)$diffs
  cbind(scenario = rep("a", nrow(d)), step = rep("s", nrow(d)), d)
}
# The rules file for the differences `d`, and whether rules accept all of `d`, or all that
# `cand` changes.
rules_for <- function(d) {
  rules <- tempfile(fileext = ".csv")
  accept_differences(d, rules)
  rules
}
accept_all <- function(rules, d) {
  got <- pkgdossier:::apply_accept(d, rules, 1e-4)$diffs$accepted
  stopifnot(length(got) > 0L)
  all(got)
}
accepts <- function(rules, base, cand, ...) accept_all(rules, changes(base, cand, ...))
# The rules of a file as other programs than R read them on Windows.
read_elsewhere <- function(rules) {
  rules <- utils::read.csv(rules, colClasses = "character")
  rules[] <- lapply(rules, gsub, pattern = "\n", replacement = "\r\n", fixed = TRUE)
  rules
}
value <- function(text = NA_character_, number = NA_real_) {
  list(values = data.frame(path = "x$a", value = number, text = text, stringsAsFactors = FALSE), struct = "x$a")
}
# A vector `x` of texts.
texts <- function(...) {
  text <- as.character(c(...))
  shapes <- data.frame(path = "x", class = "character", size = paste("length", length(text)), stringsAsFactors = FALSE)
  shapes$keys <- list(NULL)
  shapes$sep <- "$"
  path <- if (length(text) == 1L) "x" else sprintf("x[%d]", seq_along(text))
  list(shapes = shapes,
       values = data.frame(path = path, value = rep(NA_real_, length(text)), text = text, stringsAsFactors = FALSE))
}
# An object `x` by its size, its names and its class.
sized <- function(n, names, class = "old") {
  shapes <- data.frame(path = "x", class = class, size = if (!is.na(n)) paste("length", n) else NA_character_,
                       stringsAsFactors = FALSE)
  shapes$keys <- list(if (nzchar(names)) strsplit(names, ",")[[1L]])
  shapes$sep <- "$"
  list(shapes = shapes, values = data.frame(path = "x$z", value = 1, text = NA_character_, stringsAsFactors = FALSE))
}

test_that("a rule for changed output accepts the lines that were read, and no others", {
  base <- c("fit", "x 1.5", "note", "y 2.5")
  seen <- list(gone = base[-3], changed = sub("1.5", "3.5", base), new = append(base, "is it * ?", 2),
               blank = append(base, "", 1), two = c("fit", "x 3.5", "y 4.5"), nothing = character())
  for (s in names(seen)) {
    rules <- rules_for(changes(base, seen[[s]]))
    expect_equal(vapply(seen, accepts, NA, rules = rules, base = base), names(seen) == s, ignore_attr = TRUE, label = s)
    # nor what was read and a change more, above, below or in another line
    more <- list(c("more", seen[[s]]), c(seen[[s]], "more"), sub("y.*", "y 9.5", seen[[s]]))
    more <- more[!vapply(more, identical, NA, seen[[s]])]
    expect_false(any(vapply(more, accepts, NA, rules = rules, base = base)), label = s)
  }
  # numbers within `tol` are the same, as another computer can print the last digit otherwise
  rules <- rules_for(changes(base, seen$two))
  expect_true(accepts(rules, base, c("fit", "x 3.50001", "y 4.49999")))
  expect_true(accepts(rules, sub("1.5", "1.50001", base), seen$two))
  expect_false(accepts(rules, base, c("fit", "x 3.501", "y 4.5")))
  expect_false(accepts(rules, base, c("fit", "z 3.5", "y 4.5")))
  got <- function(tol) pkgdossier:::apply_accept(changes(base, sub("3.5", "3.7", seen$two)), rules, tol)$diffs$accepted
  expect_equal(c(got(0.01), got(0.1)), c(FALSE, TRUE))
  # a changed line that reads as another change does: gone and new, in two places
  expect_false(accepts(rules_for(changes(c("a", "s", "b"), c("s", "b"))), c("a", "s", "b"), c("a", "s", "b", "a")))
  # the lines in another order, and a line that is gone in place of a new one
  expect_false(accepts(rules_for(changes("a", c("a", "b", "c"))), "a", c("a", "c", "b")))
  expect_false(accepts(rules_for(changes("a", c("a", "b"))), c("a", "b"), "a"))
  # but not where they are: replaced in one comparison, gone and new elsewhere in another
  expect_true(accepts(rules_for(changes(c("a", "b", "s"), c("s", "A", "B"))), c("a", "b", "s"), c("A", "B", "s")))
  # and lines whose numbers differ within `tol` are no part of the change
  d <- changes(c("x 1.5", "a"), c("x 1.50001", "b"))
  expect_equal(c(d$base, d$cand, d$detail, d$lines), c("a", "b", "1 line(s) changed, 0 removed, 0 added", "- a\n+ b"))
})

test_that("a rule for a line of more than a million characters accepts it, and no other", {
  skip_on_cran()
  long <- function(x) strrep(x, 1.1e6)
  d <- changes(long("a"), paste0(long("b"), "c"))
  for (rules in list(rules_for(d), transform(d[names(d) != "lines"], cand = "bb*c"))) {
    expect_equal(c(accept_all(rules, d), accepts(rules, long("a"), long("b"))), c(TRUE, FALSE))
  }
})

test_that("text that is not ASCII is told as it is, and as fast", {
  took <- function(s) c("a", sprintf("Sch\u00e4tzung %s \u20ac, %s s", c(4.1, 4.2), s))
  d <- changes("a", took(0.51), "a", took(0.62))
  expect_equal(d$lines[2L], "+ Sch\u00e4tzung 4.1 \u20ac, <number> s\n+ Sch\u00e4tzung 4.2 \u20ac, <number> s")
  expect_true(accepts(rules_for(d), "a", took(0.33), "a", took(0.44)))
  rows <- pkgdossier:::told_rows(list("a", "a", took(0.51), took(0.62)), 1e-4)
  expect_identical(rows[[1L]][[5L]], "Sch\u00e4tzung 4.1 \u20ac, <number> s")
  skip_on_cran()
  row <- paste0("Z\u00fcrich ", strrep("8.5412, ", 20000L))
  expect_lt(system.time(d <- changes(c(row, "a"), c(row, "b")))[["elapsed"]], 5)
  expect_equal(d$lines, "- a\n+ b")
  # nor does a number of a thousand digits take long, which no unit follows
  row <- strrep("1234567890", 100L)
  expect_lt(system.time(d <- changes(c(row, "a"), c(row, "b")))[["elapsed"]], 5)
  expect_equal(d$lines, "- a\n+ b")
})

test_that("the unit of a time is known beside letters that are not ASCII, and as one itself", {
  told <- function(line, unit = "s") {
    took <- function(s) c("a", sprintf(line, 1:2, s, unit))
    changes("a", took(c("0.51", "0.40")), "a", took(c("0.62", "0.40")))$lines[2L]
  }
  # (both are times then, though the second is the same in both runs)
  for (unit in c("s", "ms", "\u00b5s", "\u03bcs", "min")) {
    expect_equal(told("Sch\u00e4tzung %d: %s %s", unit), sprintf("+ Sch\u00e4tzung 1: <number> %1$s\n+ Sch\u00e4tzung 2: <number> %1$s", unit))
  }
  expect_match(told("Sch\u00e4tzung %d: %s %s", "\u00b5m"), "2: 0.40 \u00b5m", fixed = TRUE)
})

test_that("a number that differs from run to run is no part of a rule, the others in its line are", {
  took <- function(s, n = 10) c("fit", sprintf("%d rows in %s s", n, s))
  for (base in list("fit", c("fit", "10 rows"))) {
    d <- changes(base, took("0.12"), base, took("0.15"))
    expect_equal(d$kind, c("unstable", "output_changed"))
    expect_match(d$lines[2L], "+ 10 rows in <number> s", fixed = TRUE)
    expect_match(d$cand[2L], "0.12", fixed = TRUE)
    for (by in list(rules_for(d), d, read_elsewhere(rules_for(d)))) {
      expect_true(accepts(by, base, took("11.2"), base, took(" 9.3")))
      expect_true(accepts(by, base, took("0.2")))  # runs that agree
      expect_false(accepts(by, base, c(took("0.12"), "more"), base, c(took("0.15"), "more")))
      expect_false(accepts(by, base, sub("rows", "lines", took("0.12")), base, sub("rows", "lines", took("0.15"))))
      # another count beside the time, or one that differs between the runs now
      expect_false(accepts(by, base, took("0.12", 3), base, took("0.15", 3)))
      expect_false(accepts(by, base, took("0.12", 10), base, took("0.15", 3)))
      expect_false(accepts(by, base, took("0.12", 3), base, took("0.15", 10)))
    }
    # rules by hand
    later <- function(by, n = 10) {
      got <- pkgdossier:::apply_accept(changes(base, took("0.3", n), base, took("0.4", n)), by)$diffs
      got$accepted[got$kind == "output_changed"]
    }
    hand <- data.frame(kind = "output_changed", scenario = "", step = "", path = "", cand = "10 rows in * s")
    for (cand in c("10 rows in * s", "10 rows in <number> s", "1? rows in * s")) {
      by <- transform(hand, cand = cand)
      expect_equal(c(later(by), later(by, 3), later(by, 100)), c(TRUE, FALSE, FALSE), label = cand)
    }
    expect_false(later(transform(hand, cand = "10 lines in * s")))
    # a time that both runs showed alike when it was read is a number like any other: shown once more
    expect_false(later(rules_for(changes(base, took("0.12")))))
  }
  # <number> in a rule stands for one number, also by hand; the others have to be the same
  hand$cand <- "<diff>\n+ 10 rows in <number> s"
  expect_true(accepts(hand, "fit", took("5.1")))
  expect_false(accepts(hand, "fit", took("5.1", n = 11)))
  expect_false(accepts(hand, "fit", took("5.1 of 6")))
  # a wildcard that was printed next to such a number is no pattern of the user's
  d <- changes("fit", c("fit", "0.12 s *"), "fit", c("fit", "0.15 s *"))
  expect_false(accepts(rules_for(d), "fit", c("fit", "0.12 s !")))
  expect_true(accepts(rules_for(d), "fit", c("fit", "0.31 s *"), "fit", c("fit", "0.32 s *")))
  # also where the runs print the line at another place
  d <- changes("x", c("3 rows in 0.12 s", "x"), "x", c("x", "3 rows in 0.15 s"))
  expect_equal(d$lines[2L], "+ 3 rows in <number> s")
  # a number that agrees within `tol` is not one that differs, and `#` in a text is no number
  d <- changes("fit", c("fit", "x 1.50000 in 0.12 s"), "fit", c("fit", "x 1.50001 in 0.15 s"))
  expect_equal(d$lines[2L], "+ x 1.50000 in <number> s")
  expect_false(accepts(rules_for(changes("fit", c("fit", "run # 5"))), "fit", c("fit", "run 4 5")))
  # the message of a fixed error, and what is printed in its place
  fails <- function(s, how = "failed", row = 7) {
    list(error = sprintf("%s in row %d after %s s", how, row, s), error_class = "simpleError")
  }
  d <- changes(fails("0.12"), took("0.12"), fails("0.15"), took("0.15"))
  expect_match(d$lines, "- failed in row 7 after <number> s", fixed = TRUE, all = FALSE)
  rules <- rules_for(d)
  expect_true(accepts(rules, fails("0.3"), took("0.3"), fails("0.4"), took("0.4")))
  expect_false(accepts(rules, fails("0.3", "stopped"), took("0.3"), fails("0.4", "stopped"), took("0.4")))
  expect_false(accepts(rules, fails("0.3", row = 8), took("0.3"), fails("0.4", row = 8), took("0.4")))
  expect_false(accepts(rules_for(changes(fails("0.12"), "1")), fails("0.3"), "1"))
})

test_that("nor is it part of the rule for a new error, or for a warning that is new or gone", {
  fails <- function(s, row = 7) list(error = sprintf("failed in row %d after %s s", row, s), error_class = "simpleError")
  warns <- function(s, row = 7) {
    if (length(s)) list(warnings = sprintf("row %d took %s s", row, s), warning_classes = list("simpleWarning"))
    else character()
  }
  only <- function(d) d[d$kind != "unstable", ]
  for (kind in c("error_new", "warning_new", "warning_gone")) {
    step <- if (kind == "error_new") fails else warns
    read <- function(...) {
      two <- list(step(...), character())
      if (kind == "warning_gone") rev(two) else two
    }
    seen <- function(first, second, ...) {
      one <- read(first, ...)
      two <- read(second, ...)
      only(changes(one[[2L]], one[[1L]], two[[2L]], two[[1L]]))
    }
    d <- seen("0.12", "0.15")
    expect_equal(d$kind, kind)
    expect_match(d$lines, "^[-+] .*row 7 .*<number> s$", label = kind)
    for (by in list(rules_for(d), d, read_elsewhere(rules_for(d)))) {
      expect_true(accept_all(by, seen("3.1", "2.9")), label = kind)
      expect_true(accept_all(by, seen("3.1", "3.1")), label = kind)  # runs that agree
      expect_false(accept_all(by, seen("3.1", "2.9", row = 8)), label = kind)
      expect_false(accept_all(by, seen("3.1", "3.1", row = 8)), label = kind)
    }
  }
  # by hand, also as it is written in a rule
  by <- data.frame(kind = "error_new", scenario = "", step = "", path = "", cand = "failed in row 7 after <number> s")
  for (cand in c(by$cand, "failed in row 7 after * s")) {
    expect_true(accept_all(transform(by, cand = cand), only(changes("1", fails("3.1"), "1", fails("2.9")))))
    expect_false(accept_all(transform(by, cand = cand), only(changes("1", fails("3.1", 8), "1", fails("2.9", 8)))))
  }
  # numbers that are the same in every run are compared letter by letter, whatever `tol` is
  rule <- rules_for(changes("1", fails("1.5")))
  expect_equal(c(accepts(rule, "1", fails("1.5")), accepts(rule, "1", fails("1.50001"))), c(TRUE, FALSE))
  rule <- rules_for(changes("1", fails("0.12", 20240101), "1", fails("0.15", 20240101)))
  later <- function(row) accept_all(rule, only(changes("1", fails("3.1", row), "1", fails("2.9", row))))
  expect_equal(c(later(20240101), later(20240102)), c(TRUE, FALSE))
  # and those that differ in their last digits only are other numbers, too
  expect_equal(changes("1", fails("1234.56789"), "1", fails("1234.56791"))$lines[2L], "+ failed in row 7 after <number> s")
  # a message of several lines with a wildcard in it is no pattern of the user's
  chains <- function(s, more = "") {
    list(error = sprintf("Fit failed:\n* %s2 of 4 chains stopped\n* see `?stan` (%s s)", more, s), error_class = "simpleError")
  }
  rule <- rules_for(changes("1", chains("0.12"), "1", chains("0.15")))
  expect_match(utils::read.csv(rule)$cand, "* see `?stan` (<number> s)", fixed = TRUE, all = FALSE)
  later <- function(...) accept_all(rule, only(changes("1", chains(...), "1", chains("0.15", ...))))
  expect_true(accept_all(rule, only(changes("1", chains("0.31"), "1", chains("0.35")))))
  expect_false(accept_all(rule, only(changes("1", chains("0.12", "x\n* "), "1", chains("0.15", "x\n* ")))))
  # by hand, <number> can stand beside a wildcard, for an error and a warning as for printed output
  hand <- function(cand) data.frame(kind = "", scenario = "", step = "", path = "", cand = cand)
  for (made in list(fails, warns, function(s) c("1", fails(s)$error))) {
    d <- only(changes("1", made("3.1"), "1", made("2.9")))[1L, ]
    for (cand in c("*row 7 * <number> s", "*row ? * <number> s", "*row * * s")) expect_true(accept_all(hand(cand), d), label = cand)
    expect_false(accept_all(hand("*row 8 * <number> s"), d))
    # also where the runs agree, so that `lines` has the number itself; and for nothing but a number
    d <- changes("1", made("3.1"))[1L, ]
    expect_true(accept_all(hand("*row 7 * <number> s"), d))
    for (cand in c("*row 8 * <number> s", "*row 7 <number> s", "* <number> 7 * s", "*row 7 * <number>")) {
      expect_false(accept_all(hand(cand), d), label = cand)
    }
  }
  fit <- function(s) list(error = sprintf("Fit failed:\n2 of 4 chains stopped\nafter %s s", s), error_class = "simpleError")
  d <- only(changes("1", fit("3.1"), "1", fit("2.9")))
  expect_true(accept_all(hand("Fit failed:\n2 of ? chains stopped\nafter <number> s"), d))
  expect_false(accept_all(hand("Fit failed:\n3 of ? chains stopped\nafter <number> s"), d))
  # of several rules that fit, the first gives the reason
  expect_equal(pkgdossier:::apply_accept(d, cbind(hand(c("Fit*", "Fit*")), reason = c("one", "two")))$diffs$accepted_reason, "one")
  # a number that was the same in every run and is random now is shown again, also where the first run has the old one
  share <- function(n) list(error = sprintf("%s of 100 iterations failed", n), error_class = "simpleError")
  rule <- rules_for(changes("1", share(3), "1", share(3)))
  expect_true(accept_all(rule, only(changes("1", share(3), "1", share(3)))))
  expect_false(accept_all(rule, only(changes("1", share(3), "1", share(41)))))
  # of a step that fails, the numbers of its warnings are not known to differ from run to run
  fixed <- function(s) c(fails(s), warns(s))
  d <- changes(fixed("0.12"), "1", fixed("0.15"), "1")
  expect_match(d$lines, "\n- row 7 took <number> s", all = FALSE)
  expect_true(accept_all(rules_for(d), changes(fixed("0.31"), "1", fixed("0.35"), "1")))
  # where each version ran once, a number is any if <number> is put in its place in `lines`, or in `cand` where that is NA
  told <- function(d) {
    d$cand <- ifelse(is.na(d$lines), gsub("0.12", "<number>", d$cand, fixed = TRUE), d$cand)
    transform(d, lines = gsub("0.12", "<number>", lines, fixed = TRUE))
  }
  rows <- function(s, n = 7) c("fit", sprintf("%d rows in %s s", n, s), "end")
  for (pair in list(list("1", fails), list("1", warns), list(warns, "1"), list(fails, "1"), list("fit", rows), list(rows, "fit"),
                    list(function(s, ...) rows(s, 10), rows), list("1", chains))) {
    once <- function(...) do.call(changes, lapply(pair, function(x) if (is.function(x)) x(...) else x))
    d <- once("0.12")
    expect_true(accept_all(rules_for(told(d)), once("3.1")))
    expect_false(accept_all(rules_for(d), once("3.1")))
    if (!identical(pair[[2L]], chains)) expect_false(accept_all(rules_for(told(d)), once("3.1", 8)))
  }
})

test_that("the rule for a slower or faster step compares the ratio of its times", {
  timed <- function(s) {
    list(elapsed = s, reps = cbind(elapsed = s * c(0.99, 1, 1.01), cpu = s))
  }
  seen <- function(base, cand) changes(timed(base), timed(cand), timed(base), timed(cand))
  d <- seen(0.1, 0.3)
  expect_equal(d[c("kind", "base", "cand", "lines")],
               data.frame(kind = "slower", base = "0.100 s", cand = "0.300 s", lines = "- 0.1 s\n+ 0.3 s"))
  again <- function(rules, ...) accept_all(rules, seen(...))
  for (by in list(rules_for(d), d, read_elsewhere(rules_for(d)))) {
    # other times, on a faster computer too, and one that is less slow; not one that got slower still
    expect_equal(c(again(by, 0.11, 0.35), again(by, 1, 3.1), again(by, 0.1, 0.2)), c(TRUE, TRUE, TRUE))
    expect_equal(c(again(by, 0.1, 0.37), again(by, 1, 3.7), again(by, 0.3, 0.1)), c(FALSE, FALSE, FALSE))
  }
  by <- rules_for(seen(0.3, 0.1))
  expect_equal(c(again(by, 0.33, 0.1), again(by, 3, 1), again(by, 0.2, 0.1)), c(TRUE, TRUE, TRUE))
  expect_equal(c(again(by, 0.37, 0.1), again(by, 0.1, 0.3)), c(FALSE, FALSE))
  # with the factor the versions were compared with
  accepted <- function(...) pkgdossier:::apply_accept(seen(0.1, 0.4), rules_for(d), ...)$diffs$accepted
  expect_equal(c(accepted(), accepted(min_ratio = 1.5)), c(FALSE, TRUE))
  # which can be less than 1 there: the rule accepts what it was written for all the same
  for (d1 in list(d, seen(0.3, 0.1))) expect_true(pkgdossier:::apply_accept(d1, rules_for(d1), min_ratio = 0.5)$diffs$accepted)
  # a short time has its digits in the rule, and one below a tick of the timer, 10 ms on Windows, counts as that
  expect_equal(seen(0.0014, 0.05)$lines, "- 0.0014 s\n+ 0.05 s")
  by <- rules_for(seen(0, 0.05))
  expect_equal(c(again(by, 0, 0.055), again(by, 0.0004, 0.05), again(by, 0, 0.1)), c(TRUE, TRUE, FALSE))
  by <- rules_for(seen(0.01, 0.05))
  expect_equal(c(again(by, 0, 0.05), again(by, 0.005, 0.05), again(by, 0.01, 0.07)), c(TRUE, TRUE, FALSE))
  fast <- function(from, to) transform(d, lines = sprintf("- %s s\n+ %s s", from, to))
  by <- rules_for(fast(0.002, 0.008))
  expect_equal(vapply(list(fast(0.002, 0.009), fast(0.002, 0.02), fast(0.008, 0.002)), accept_all, NA, rules = by),
               c(TRUE, FALSE, FALSE))
  # the times, and a number that moved, have a point in every session
  comma <- withr::with_options(list(OutDec = ","), list(seen(0.1, 0.45), changes(value(number = 0.5), value(number = 0.62))))
  expect_equal(comma[[1L]]$lines, "- 0.1 s\n+ 0.45 s")
  expect_equal(comma[[2L]]$cand, "0.62")
  # rules by hand, and those of an earlier version, which hold the one time that was read
  hand <- function(cand) data.frame(kind = "slower", scenario = "", step = "", path = "time", cand = cand)
  expect_equal(c(again(hand("*"), 0.1, 0.9), again(hand("0.3* s"), 0.1, 0.35), again(hand("0.3* s"), 0.1, 0.4)),
               c(TRUE, TRUE, FALSE))
  expect_equal(c(again(hand("0.300 s"), 0.1, 0.3), again(hand("0.300 s"), 0.1, 0.301)), c(TRUE, FALSE))
  expect_true(again(rules_for(transform(d, cand = "*")), 0.1, 0.9))
  # a rule that has been cut short accepts nothing
  expect_false(again(hand("<diff>\n+ 0.3 s"), 0.1, 0.3))
})

test_that("a rule holds the line that is the same in every run, not the random one next to it", {
  # both change, and a run of the random one can show the number of the steady one
  fits <- function(a, b) sprintf("converged in %d iterations", c(a, b))
  for (second in c(4, 9)) {
    d <- changes(fits(5, 7), fits(4, second), fits(5, 8), fits(4, 6))
    expect_equal(d$lines[2L], "- converged in 5 iterations\n+ converged in 4 iterations")
    expect_true(accepts(rules_for(d), fits(5, 7), fits(4, second), fits(5, 8), fits(4, 6)))
    expect_false(accepts(rules_for(d), fits(5, 7), fits(40, 9), fits(5, 8), fits(40, 6)))
  }
  # one is new, or gone, above or below the random one; and a run of the other version can print
  # the same by chance
  above <- function(new, random) sprintf("[1] %s", c(new, random))
  below <- function(new, random) sprintf("[1] %s", c(random, new))
  for (put in list(above, below)) {
    for (once in c("[1] 0.51", "[1] 4")) {
      d <- changes(once, put(4, 0.62), "[1] 0.73", put(4, 0.11))
      expect_equal(d$lines[2L], "+ [1] 4", label = once)
      expect_true(accepts(rules_for(d), "[1] 0.5", put(4, 0.44), "[1] 0.7", put(4, 0.45)))
      expect_false(accepts(rules_for(d), "[1] 0.5", put(4000, 0.44), "[1] 0.7", put(4000, 0.45)))
      d <- changes(put(4, 0.62), once, put(4, 0.11), "[1] 0.73")
      expect_equal(d$lines[2L], "- [1] 4", label = once)
      expect_false(accepts(rules_for(d), put(5, 0.62), "[1] 0.5", put(5, 0.11), "[1] 0.7"))
    }
  }
  # of two steady ones, not the one that took the place of a random one
  two <- c("[1] 4", "a", "[1] 5")
  expect_equal(changes(c("a", "[1] 0.51"), two, c("a", "[1] 0.73"), two)$lines[2L], "+ [1] 4")
})

test_that("random lines that agree by chance hide no change, and a line all runs print is not random", {
  # a random count reads as the new steady one: the change (from 3 to 5) is still found
  count <- function(...) sprintf("[1] %d", c(...))
  expect_equal(changes(count(5, 3, 3), count(2, 3, 5), count(7, 3, 3), count(8, 3, 5))$kind, c("unstable", "output_changed"))
  expect_equal(changes(count(5, 4), count(4, 4), count(5, 4), count(4, 5))$kind, c("unstable", "output_changed"))
  # a count that a random line shows as well can be such a one: 2 is 4 now, and 1 is not new
  d <- changes(count(2, 3, 2, 2, 1, 1), count(1, 2, 4, 1, 1, 1), count(3, 2, 2, 2, 1, 1), count(1, 1, 4, 3, 1, 1))
  expect_equal(d$lines[2L], "- [1] 2\n+ [1] 4")
  # which replaces the line that is gone, above or below the random one
  expect_equal(changes(c("a", "[1] 4"), c("[1] 4", "[1] 0.62"), c("a", "[1] 0.73"), c("[1] 4", "[1] 0.11"))$lines[2L],
               "- a\n+ [1] 4")
  expect_equal(changes(c("[1] 4", "a"), c("[1] 4", "[1] 0.62"), c("[1] 0.73", "a"), c("[1] 4", "[1] 0.11"))$lines[2L],
               "- a\n+ [1] 4")
  # so do two times at different places, above and below what changes
  took <- function(t1, random, n, t2) c(paste("T", t1), "done", paste("[1]", random), paste("[1]", n), paste("T", t2))
  d <- changes(took(2, 0.18, 71, 4), took(1, 0.90, 99, 2), took(1, 0.51, 71, 3), took(4, 0.84, 99, 5))
  expect_equal(d$kind, c("unstable", "output_changed"))
  # two times that agree in a version's own runs put a steady line among those that differ between
  # them: it is not the one that is gone, and its number is no random one
  d <- changes(c("T 5", "[1] 3", "T 6", "[1] 0.85"), c("T 2", "[1] 3", "T 4"),
               c("T 7", "[1] 3", "T 9", "[1] 0.44"), c("T 1", "[1] 3", "T 2"))
  expect_equal(d$lines[2L], "- [1] <number>")
  below <- function(n, r, t) paste(c("T", "[1]", "T", "[1]", "T"), c(t[1], r, t[2], n, t[3]))
  above <- function(n, r, t) paste(c("T", "[1]", "T", "[1]", "T"), c(t[1], n, t[2], r, t[3]))
  was <- c("T 5", "[1] 0.3", "T 6", "T 7")
  was_b <- c("T 8", "[1] 0.7", "T 9", "T 8")
  for (put in list(below, above)) {
    now <- function(n) put(n, 0.8, c(1, 2, 3))
    now_b <- function(n) put(n, 0.4, c(4, 1, 2))
    d <- changes(was, now(99), was_b, now_b(99))
    expect_equal(d$lines[2L], "+ [1] 99")
    expect_false(accepts(rules_for(d), was, now(42), was_b, now_b(42)))
    expect_equal(changes(now(99), was, now_b(99), was_b)$lines[2L], "- [1] 99")
  }
  # a steady line that is printed at another place is told as such, and holds its number
  moved <- function(n) changes(c("[1] 71", "a", "b", "[1] 0.85"), c("a", "b", "[1] 0.51", paste("[1]", n)),
                               c("[1] 71", "a", "b", "[1] 0.44"), c("a", "b", "[1] 0.72", paste("[1]", n)))
  expect_equal(moved(71)$lines[2L], "- [1] 71\n\n+ [1] 71")
  expect_equal(accept_all(rules_for(moved(71)), moved(72)), FALSE)
})

test_that("a result that is another now is told beside a time printed like it that is new or gone", {
  out <- function(...) c("Rows read:", sprintf("[1] %s", c(...)))
  # the baseline and the candidate of `n` rows and time `t`: it is new, below the result or above it, gone, or NULL,
  # and new or gone beside another result that says the same
  versions <- list(new = function(n, t) list(out(71), out(n, t)), above = function(n, t) list(out(71), out(t, n)),
                   gone = function(n, t) list(out(71, t), out(n)), null = function(n, t) list(out(71, t), c(out(n), "NULL")),
                   new_twice = function(n, t) list(out(71, 71), out(t, n, 71)),
                   gone_twice = function(n, t) list(out(t, 71, 75), out(n, 75)))
  for (s in names(versions)) {
    runs <- function(n, t) {
      r <- lapply(t, versions[[s]], n = n)
      changes(r[[1L]][[1L]], r[[1L]][[2L]], r[[2L]][[1L]], r[[2L]][[2L]])
    }
    rules <- rules_for(runs(71, c(0.46, 0.52)))
    expect_true(accept_all(rules, runs(71, c(0.33, 0.38))), label = s)
    d <- runs(75, c(0.61, 0.57))
    expect_true(all(c("- [1] 71", "+ [1] 75") %in% strsplit(d$lines[2L], "\n")[[1L]]), label = s)
    expect_false(accept_all(rules, d), label = s)
    expect_false(accept_all(rules_for(d), runs(99, c(0.61, 0.57))), label = s)
  }
  # a steady number that has no such partner can be a time, the same in both runs by chance
  expect_equal(changes(out(0.5), out(0.6, 0.2), out(0.5), out(0.7, 0.3))$lines[2L], "+ [1] <number>")
  # beside a time that both versions print, it is told in the place of the result it was
  d <- changes(out(71, 0.46, 75), out(72, 0.51, 76), out(71, 0.52, 75), out(72, 0.48, 76))
  expect_equal(d$lines[2L], "- [1] 71\n+ [1] 72\n- [1] 75\n+ [1] 76")
  # also where the time says in one run what the result said
  read <- changes(out(0), out(0.02, 0), out(0), out(0.01, 0))
  d <- changes(out(0), out(0, 3), out(0), out(0.02, 3))
  expect_true(all(c("- [1] 0", "+ [1] 3") %in% strsplit(d$lines[2L], "\n")[[1L]]))
  expect_false(accept_all(rules_for(read), d))
})

test_that("a time is known, and no line left out, also where both runs show the same few times", {
  told <- function(...) with(changes(...), lines[kind == "output_changed"])
  none <- c("Fitting", "Done")
  log <- function(lines, top = NULL) c("Fitting", top, lines, "Done")
  fold <- function(rmse, time) sprintf("fold %d: rmse %s (%.2f s)", seq_along(rmse), rmse, time)
  new <- function(rmse) changes(none, log(fold(rmse, c(0.01, 0.02, 0.01))), none, log(fold(rmse, c(0.02, 0.01, 0.01))))
  d <- new(c(2.31, 2.54, 2.47))
  expect_equal(d$detail[2L], "0 line(s) changed, 0 removed, 3 added")
  expect_equal(d$lines[2L], paste0("+ fold ", 1:3, ": rmse ", c(2.31, 2.54, 2.47), " (<number> s)", collapse = "\n"))
  expect_false(accept_all(rules_for(d), new(c(9.99, 8.88, 2.47))))
  # (the rule fits later runs too, in which another time is the same in both)
  later <- function(rmse) changes(none, log(fold(rmse, c(0.03, 0.02, 0.04))), none, log(fold(rmse, c(0.03, 0.03, 0.02))))
  expect_equal(c(accept_all(rules_for(d), later(c(2.31, 2.54, 2.47))), accept_all(rules_for(d), later(c(2.4, 2.54, 2.47)))), c(TRUE, FALSE))
  # but one that is another in each version is a result, as it is without a unit
  half <- function(...) sprintf("half-life %s h", c(...))
  expect_equal(told(half(2), half(3, 0.46), half(2), half(3, 0.51)), "- half-life 2 h\n+ half-life 3 h\n+ half-life <number> h")
  # (also where the time beside it is the same in both runs of one version, and where it is at another place)
  beside <- function(n) changes(c("fit", half(2, 0.4)), c("model", half(n, 0.4)), c("fit", half(2, 0.5)), c("model", half(n, 0.4)))
  expect_equal(beside(3)$lines[2L], "- fit\n+ model\n- half-life 2 h\n+ half-life 3 h")
  expect_false(accept_all(rules_for(beside(3)), beside(4)))
  above <- function(time) c("fit", half(2), "-", half(time), "end")
  below <- c("model", "-", half(0.4), "end", half(3))
  expect_equal(told(above(0.4), below, above(0.5), below), "- fit\n+ model\n- half-life 2 h\n\n+ half-life 3 h")
  # (and where one version prints another time as well, which is the same in both of its runs)
  stage <- function(n) changes(c(half(1.1), "mean", half(4.5)), c(half(0.3, 1.1), "mean", half(n)),
                               c(half(1.2), "mean", half(4.5)), c(half(0.3, 1.3), "mean", half(n)))
  expect_equal(stage(6.2)$lines[2L], "+ half-life 0.3 h\n- half-life 4.5 h\n+ half-life 6.2 h")
  expect_false(accept_all(rules_for(stage(6.2)), stage(9.9)))
  # (and where only a part of the time differs in other lines, with a comma or with two units)
  took <- function(...) sprintf("took %s s", c(...))
  expect_equal(told(took("0,2", "2,0"), took("0,2", "3,5"), took("0,3", "2,0"), took("0,4", "3,5")), "- took 2,0 s\n+ took 3,5 s")
  for (k in c("took %d min %s s", "took %dm %ss")) {
    out <- function(m, s) sprintf(k, m, s)
    expect_equal(told(out(c(1L, 3L), c(5, 20)), out(c(2L, 4L), c(5, 10)), out(c(1L, 3L), c(7, 20)), out(c(2L, 4L), c(8, 10))),
                 paste(c("-", "+", "-", "+"), out(1:4, c("<number>", "<number>", 20, 10)), collapse = "\n"))
  }
  # (not where it is random in the other version)
  expect_equal(told(c("fit", took("3 min 5")), c("model", took("4 min 10")), c("fit", took("3 min 8")), c("model", took("4 min 10"))),
               "- fit\n+ model\n- took 3 min <number> s\n+ took 4 min <number> s")
  # (nor where something else differs as well, but for a number that is random in other lines)
  each <- function(k, time) sprintf("fold %d: %s s", k, time)
  expect_equal(told(each(1:2, c(0.1, 0.4)), each(c(1, 3), c(0.2, 0.3)), each(1:2, c(0.2, 0.4)), each(c(1, 3), c(0.1, 0.3))),
               "- fold 2: <number> s\n+ fold 3: <number> s")
  drawn <- function(n, time) sprintf("n = %d: half-life %s h", n, time)
  expect_equal(told(drawn(c(512, 498), c(2, 0.4)), drawn(c(505, 530, 471), c(0.3, 3, 0.4)),
                    drawn(c(512, 505), c(2, 0.5)), drawn(c(505, 530, 488), c(0.3, 3, 0.6))),
               "- n = 512: half-life 2 h\n+ n = 505: half-life 0.3 h\n+ n = 530: half-life 3 h")
  # and a new one that is far larger than the times is no time
  first <- function(n, a, b) changes("fit", c("fit", half(n, a), "912 draws"), "fit", c("fit", half(n, b), "934 draws"))
  expect_equal(first(75, 0.4, 0.6)$lines[2L], "+ half-life 75 h\n+ half-life <number> h\n+ <number> draws")
  expect_false(accept_all(rules_for(first(75, 0.4, 0.6)), first(99, 0.4, 0.6)))
  expect_equal(first("75,00", "0,41", "0,52")$lines[2L], "+ half-life 75,00 h\n+ half-life 0,<number> h\n+ <number> draws")
  for (k in list(c("5", "0.4", "0.6"), c("0:00:05", "0:00:04", "0:00:06"))) {
    expect_equal(first(k[1L], k[2L], k[3L])$lines[2L], "+ half-life <number> h\n+ half-life <number> h\n+ <number> draws", label = k[1L])
  }
  # (nor are metres a time)
  expect_equal(told("fit", c("fit", "2 m", "0.4 m"), "fit", c("fit", "2 m", "0.5 m")), "+ 2 m\n+ <number> m")
  # (nor is a time that is gone told with its number, where the other version has none)
  expect_equal(told(c("fit", half(5, 0.4)), "fit", c("fit", half(5, 0.6)), "fit"), "- half-life <number> h\n- half-life <number> h")
  # a line that both print is not told, whatever its time was
  times <- list(c(0.01, 0.02, 0.03), c(0.02, 0.03, 0.01), c(0.03, 0.01, 0.02), c(0.01, 0.02, 0.03))
  both <- lapply(times, fold, rmse = c(2.31, 2.54, 2.47))
  two <- "Using 2 threads"
  expect_equal(told(log(both[[1L]]), log(both[[3L]], two), log(both[[2L]]), log(both[[4L]], two)), paste("+", two))
  # the time is the number with a unit behind it, also in lines that come in the order of their times
  task <- function(k, time, form = "task %d: %.2f s") log(sprintf(form, k, time / 100))
  by_time <- function(form) told(none, task(c(8, 7, 9), c(1, 1, 2), form), none, task(c(7, 9, 8), c(1, 1, 2), form))
  expect_equal(by_time("task %d: %.2f s"), paste0("+ task ", 7:9, ": <number> s", collapse = "\n"))
  expect_equal(by_time("%2$fms for task %1$d"), paste("+ <number>ms for task", 7:9, collapse = "\n"))
  expect_equal(by_time("%d: %f minutes in all"), paste0("+ ", 7:9, ": <number> minutes in all", collapse = "\n"))
  expect_equal(by_time("%d: %.2f s\u00e9ries"), "+ 8: 0.01 s\u00e9ries\n+ 7: 0.01 s\u00e9ries\n+ 9: 0.02 s\u00e9ries")
  expect_equal(by_time("%d: %.2f sets"), "+ 8: 0.01 sets\n+ 7: 0.01 sets\n+ 9: 0.02 sets")
  comma <- function(k) gsub(".", ",", task(k, c(99, 102, 102), "task %d: %.2f sec!"), fixed = TRUE)
  expect_equal(told(none, comma(c(8, 7, 9)), none, comma(c(7, 9, 8))),
               paste0("+ task ", 7:9, ": <number>,<number> sec!", collapse = "\n"))
  # (unless it has as many values as another number: a steady one can have a unit as well)
  after <- function(events, s = c(5, 10)) log(sprintf("after %d s: %d events", s, events))
  expect_equal(told(none, after(3:4), none, after(4:3)), "+ after 5 s: 3 events\n+ after 10 s: 4 events")
  # (or it is steady in the runs of the other version)
  s <- c(5, 10, 15)
  expect_equal(told(after(c(3, 4, 3), s), after(c(3, 4, 3, 4), c(s, 20)), after(c(4, 3, 4), s), after(c(3, 4, 3, 4), c(20, s))),
               "+ after 20 s: <number> events")
  # where the order says nothing, it is the time also then
  expect_equal(told(none, task(7:9, 1:3), none, task(c(9, 7, 8), 1:3 %% 3 + 1)), paste0("+ task ", 7:9, ": <number> s", collapse = "\n"))
  # there can be two of them, or some that are known already, as no value of theirs comes twice
  pair <- function(a, b) log(sprintf("fold %d: %d rows, %s s and %.2f s", 1:3, c(40, 50, 60), a, b / 100))
  both <- paste0("+ fold ", 1:3, ": ", c(40, 50, 60), " rows, <number> s and <number> s", collapse = "\n")
  expect_equal(told(none, pair(c("0.01", "0.02", "0.01"), c(2, 2, 1)), none, pair(c("0.02", "0.01", "0.01"), c(1, 2, 2))), both)
  fine <- function(...) paste(c(...), "s,", c(...) + 1)
  expect_equal(told(none, pair(fine(5.12, 6.23, 7.34), c(1, 2, 2)), none, pair(fine(5.21, 6.32, 7.43), c(2, 1, 2))),
               gsub("rows, ", "rows, <number> s, ", both))
  # (also beside a limit in seconds, which is the same in both runs)
  limit <- function(a, b) log(sprintf("limit %d s: %.2f s, %.2f s", c(10, 20, 30), a / 100, b / 100))
  expect_equal(told(none, limit(c(1, 2, 2), c(2, 1, 1)), none, limit(c(1, 2, 1), c(1, 2, 2))),
               paste0("+ limit ", c(10, 20, 30), " s: <number> s, <number> s", collapse = "\n"))
  # or all that have a unit, and with them the only other number that the runs have to leave out
  chain <- function(a, b, c) log(sprintf("chain %d: %.2f s, %.2f s, %.2f s", 1:3, a / 100, b / 100, c / 100))
  expect_equal(told(none, chain(c(2, 1, 1), c(2, 1, 2), c(1, 2, 1)), none, chain(c(1, 2, 2), c(1, 1, 2), c(2, 2, 1))),
               paste0("+ chain ", 1:3, ": <number> s, <number> s, <number> s", collapse = "\n"))
  nth <- function(k, r, time) log(sprintf("[%d] task %d: loss %.1f (%.2f s)", 1:3, k, r, time / 100))
  expect_equal(told(none, nth(7:9, c(.5, .6, .5), c(1, 2, 1)), none, nth(c(9, 7, 8), c(.5, .5, .6), c(1, 2, 1))),
               paste0("+ [<number>] task ", 7:9, ": loss ", c(.5, .6, .5), " (<number> s)", collapse = "\n"))
  # also where one run prints a line more
  expect_equal(told(none, log(fold(c(2.31, 2.54, 2.47), c(0.01, 0.02, 0.01))), none, log(fold(c(2.31, 2.54), c(0.02, 0.01)))),
               "+ fold 1: rmse 2.31 (<number> s)\n+ fold 2: rmse 2.54 (<number> s)")
  again <- function(n, time) log(sprintf("%.2f s, %d iterations", time / 100, n))
  d <- changes(none, again(c(5, 7), c(1, 1)), none, again(c(5, 5, 7), c(1, 1, 2)))
  expect_equal(d$lines[2L], "+ 0.01 s, 5 iterations\n+ 0.01 s, 7 iterations")
  expect_false(accept_all(rules_for(d), changes(none, again(c(5, 90), c(1, 1)), none, again(c(5, 5, 90), c(1, 1, 2)))))
  # a `#` that a line itself has is none of its numbers
  job <- function(...) log(sprintf("job %s took %.2f s", c("#", "4"), c(...)))
  expect_equal(told(none, job(0.01, 0.02), none, job(0.02, 0.01)), "+ job # took <number> s\n+ job 4 took <number> s")
  # (a number that has no unit, or that is steady, is none in lines that only come in another order)
  steady <- sprintf("task %d: loss %.1f, limit 10 s", 7:9, c(0.5, 0.6, 0.5))
  expect_equal(told(none, log(steady), none, log(steady[c(3, 1, 2)])), paste("+", steady, collapse = "\n"))
  # of two that would do, one is taken where it can only be a time
  fit <- function(b) log(sprintf("fit %.2f s, predict %.2f s", c(0.01, 0.02), b / 100))
  expect_equal(told(none, fit(1:2), none, fit(2:1)), "+ fit 0.01 s, predict <number> s\n+ fit 0.02 s, predict <number> s")
  took <- function(...) log(sprintf("took %.2f s", c(...)))
  expect_equal(told(none, took(0.01, 0.02, 0.02), none, took(0.02, 0.01, 0.01)), paste(rep("+ took <number> s", 3), collapse = "\n"))
  # a line more with a time, in one of the runs, does not put the others in another order
  part <- function(k, ...) {
    c(sprintf("Downloading part %d", k), sprintf("Time difference of %s secs", c(...)), sprintf("part %d: %d rows", k, 10 * k))
  }
  once <- told(none, log(c(part(1, 0.31), part(2, 0.42))), none, log(c(part(1, 0.35), part(2, 0.44))))
  expect_match(once, "^[+] Downloading part 1\n[+] Time difference of <number> secs\n[+] part 1: 10 rows\n[+] Downloading part 2")
  expect_equal(told(none, log(c(part(1, 0.31), part(2, 0.42))), none, log(c(part(1, 0.35, 0.29), part(2, 0.44)))), once)
  # nor is the line above a time told, which both versions print, where some of the times are the same by chance
  clock <- function(a, b, top = NULL) log(c(rbind("   user  system elapsed ", sprintf("%7d    0.00 %7d ", a, b))), top)
  seen <- told(clock(c(3, 1), c(3, 2)), clock(c(1, 2), c(3, 1), two), clock(c(3, 1), c(1, 2)), clock(c(1, 3), c(3, 3), two))
  expect_match(seen, paste("+", two), fixed = TRUE)
  expect_false(grepl("elapsed", seen))
})

test_that("without a unit, a number that both runs show the same values of is a time only where no other could be it", {
  told <- function(...) with(changes(...), lines[kind == "output_changed"])
  none <- c("Fitting", "Done")
  row <- function(time, k, form = "%.2f %d") c("Fitting", sprintf(form, time / 100, k), "Done")
  # it is what the runs have to leave out to print the same lines, in the same order if they can
  expect_equal(told(none, row(c(1, 2, 1), 1:3), none, row(c(2, 1, 1), 1:3)), "+ <number> 1\n+ <number> 2\n+ 0.01 3")
  # or in any: the number of the fewest values
  last <- "%2$d %1$.2f"
  expect_equal(told(none, row(c(1, 2, 1, 2), 1:4, last), none, row(c(1, 1, 2, 2), c(2, 4, 1, 3), last)),
               paste("+", 1:4, "<number>", collapse = "\n"))
  # where the two do not agree, as in lines in the order of their times, the lines are told as they are
  as_is <- function(lines) paste("+", lines[2:(length(lines) - 1L)], collapse = "\n")
  expect_equal(told(none, row(c(1, 1, 2), c(8, 7, 9)), none, row(c(1, 1, 2), c(7, 9, 8))), as_is(row(c(1, 1, 2), c(8, 7, 9))))
  expect_equal(told(none, row(1:2, 8:7), none, row(1:2, 7:8)), as_is(row(1:2, 8:7)))
  d <- changes(none, row(1:2, 8:7), none, row(1:2, 7:8))
  expect_false(accept_all(rules_for(d), changes(none, row(1:2, c(90, 7)), none, row(1:2, c(7, 90)))))
  # two of them are it where no other two could be it as well
  two <- function(a, b, n = NULL) c("Fitting", paste0("fold ", 1:3, ": ", n, sprintf("%.2f %.2f", a / 100, b / 100)), "Done")
  a <- list(c(1, 2, 1), c(2, 1, 1))
  b <- list(c(2, 2, 1), c(1, 2, 2))
  rows <- paste(c(40, 50, 60), "rows, ")
  expect_equal(told(none, two(a[[1L]], b[[1L]], rows), none, two(a[[2L]], b[[2L]], rows)),
               paste0("+ fold ", 1:3, ": ", rows, "<number> <number>", collapse = "\n"))
  expect_equal(told(none, two(a[[1L]], b[[1L]]), none, two(a[[2L]], b[[2L]])), as_is(two(a[[1L]], b[[1L]])))
  # (numbers that are known to be times do not count, as no value of theirs comes twice)
  known <- function(x) paste(x, x + 1, x + 2, "")
  fine <- told(none, two(a[[1L]], c(1, 1, 1), known(c(5.12, 6.23, 7.34))), none, two(a[[2L]], c(1, 1, 1), known(c(5.21, 6.32, 7.43))))
  expect_equal(fine, paste0("+ fold ", 1:3, ": <number> <number> <number> <number> 0.01", collapse = "\n"))
  # where nothing else tells the lines apart, they are told as they are, and as many as are new
  print1 <- function(...) c("Fitting", sprintf("[1] %.2f", c(...)), "Done")
  expect_equal(told(none, print1(0.01, 0.02, 0.02), none, print1(0.02, 0.01, 0.01)), "+ [1] 0.01\n+ [1] 0.02\n+ [1] 0.02")
})

test_that("a number with a decimal comma is compared as a whole as well", {
  for (k in list(c("0,7", "0,05", "0,5"), c("0,8", "-0,35", "0,35"), c("2,1", "1,05", "1,5"), c("9,4", "9,004", "9,04"),
                 c("0,3", "2,0e-08", "2,0e-03"), c("0,7", "0,05.", "0,5."), c("7,1", "1.234,05", "1.234,5"),
                 c("0,7", "1.234.567,05", "1.234.567,5"), c(",7", ",05", ",5"), c("[,1; ,9]", "[,02; ,9]", "[,2; ,9]"),
                 c(">,7", ">,05", ">,5"), c("1e+05: ,7", "1e+05: ,05", "1e+05: ,5"), c("0,8", ".....-0,35", "......0,35"),
                 c("0,3", ".....2,0e-08", ".....2,0e-03"), c("0,3", "1,1e-12", "1,0e+00"), c("0,3", "-9,0e-10", "-9,0e-11"))) {
    line <- paste("p =", k)
    changed <- sprintf("- %s\n+ %s", line[2L], line[3L])
    expect_equal(changes(line[2L], line[3L])$lines, changed)
    expect_equal(changes(c("fit", line[2L]), c("model", line[3L]))$lines, paste0("- fit\n+ model\n", changed))
    rules <- rules_for(changes(line[1L], line[2L]))
    expect_equal(c(accepts(rules, line[1L], line[2L]), accepts(rules, line[1L], line[3L])), c(TRUE, FALSE), label = line[3L])
  }
  expect_equal(changes(c(",05", "1e5", "p =,05"), c(",5", "1e6", "p =,5"))$lines, "- ,05\n+ ,5\n- 1e5\n+ 1e6\n- p =,05\n+ p =,5")
  # one that differs from run to run is still no part of the change next to it
  took <- function(word, time) c(word, paste("took", time, "s"), "p = 0,05")
  expect_equal(changes(took("fit", "0,05"), took("model", "0,51"), took("fit", "0,5"), took("model", "0,08"))$lines[2L], "- fit\n+ model")
  # the sign of a zero is no difference, nor is a last digit within `tol` or a zero in front of another number
  same <- list(list("b = -0,00", "b = 0,00"), list("b = -0.00", "b = 0.00"), list("b = 0,123456", "b = 0,123457"),
               list("b = 0,0999998", "b = 0,1000001"), list("sum 1,099.9999", "sum 1,100.0000"), list("b = -0,0e+00", "b = 0,0e+00"),
               list("fold 01: 0,51", "fold 1: 0,51"), list("-0 %, n = 1,050", "0 %, n = 1,050"), list("(1,99999]", "(1,100001]"),
               list(c("0,5 and -0", "1.00001 g"), c("0,5 and 0", "1.00002 g")), list("12,1e-16", "12,0e+00"),
               list("It is 0,0999998.", "It is 0,1000001."))
  for (k in same) expect_equal(nrow(changes(k[[1L]], k[[2L]])), 0L, label = k[[1L]][1L])
  # nor is it for a rule, and a version whose runs print two of these has printed one result
  near <- unlist(same[[4L]])
  expect_true(accepts(rules_for(changes("b = 0,5", near[1L])), "b = 0,5", near[2L]))
  expect_equal(changes(near[1L], "b = 0,25", near[2L], "b = 0,25")$lines, "- b = 0,0999998\n+ b = 0,25")
  # a random number around zero has a random sign, and can be the same in both runs by chance (the star is
  # one that is printed, not one for any text)
  new <- function(line, a, b) changes("Test", c("Test", sprintf(line, a)), "Test", c("Test", sprintf(line, b)))
  expect_true(accept_all(rules_for(new("mean difference: %s", "0,12", "0,23")), new("mean difference: %s", "-0,08", "0,31")))
  fold <- rules_for(new("fold 01: %s s *", "0,01", "0,02"))
  expect_match(utils::read.csv(fold)$cand, "+ fold 01: 0,<number> s *", fixed = TRUE, all = FALSE)
  expect_true(accept_all(fold, new("fold 01: %s s *", "0,03", "0,03")))
  # a comma can also part two numbers, of which one is random
  data <- function(word, line) c(word, line)
  expect_equal(changes(data("fit", "a,0,11"), data("model", "a,1,07"), data("fit", "a,2,11"), data("model", "a,0,07"))$lines[2L],
               "- fit\n+ model\n- a,<number>,11\n+ a,<number>,07")
  expect_equal(changes("fit", data("model", "7,0,05"), "fit", data("model", c("1,0,05", "5,0,05")))$lines[2L],
               "- fit\n+ model\n+ <number>,0,05")
  # (and as decimals where the comma parts two numbers in another line of the form, as in the labels of cut())
  cuts <- function(k, n) c(sprintf(c("1 (-6,%s] 2", "2 (%s,-1] 3"), k), n)
  expect_equal(changes(c("7,0.5", "8,5", "b"), c("7,0.5", "c", "8,5.00001", "d"))$lines, "+ c\n- b\n+ d")
  for (k in list(c("-3,05", "-3,5"), c("-0,5", "0,5"), c("1,05e-05", "1,5e-05"))) {
    expect_equal(changes(cuts(k[1L], "n = 9"), cuts(k[2L], "n = 10"))$lines,
                 paste(c("-", "+", "-", "+", "-", "+"), c(rbind(cuts(k[1L], "n = 9"), cuts(k[2L], "n = 10"))), collapse = "\n"))
  }
  # (and the last digits of a zero are none, whatever is before the comma)
  for (b in c("x", "0", "12")) {
    row <- function(k) paste(b, k, sep = ",")
    expect_equal(changes(c("fit", row("0e+00")), c("model", row("2e-02")), c("fit", row("1e-16")), c("model", row("2e-02")))$lines,
                 sprintf("- fit\n+ model\n- %s\n+ %s", row("0e+00"), row("2e-02")))
    expect_equal(changes(c("a", row("0e+00"), "b"), c("new", "c", row("0.0"), "d"))$lines, "- a\n+ new\n+ c\n- b\n+ d")
  }
  ids <- function(word, zero, k = zero) c(word, paste(c(5, 12), c(k, zero), sep = ","))
  expect_equal(changes(ids("fit", "0e+00"), ids("model", "0e+00", "3e-02"), ids("fit", "1e-16"), ids("model", "1e-16", "3e-02"))$lines[2L],
               "- fit\n+ model\n- 5,0e+00\n+ 5,3e-02")
  for (k in list(c("0e+00", "1e-10", "3e-02"), c("0e+00", "5e-03", "7e-01"), c("00", "07", "12"))) for (n in list(c(-512, 498), c(3, 9))) {
    row <- paste0("%s,", k)
    d <- new(row[1:2], n, c(5, 7))
    expect_equal(d$lines[2L], paste0("+ <number>,", k[1:2], collapse = "\n"))
    fits <- function(k) accept_all(rules_for(d), new(row[k], c(4, 627), c(33, 6)))
    expect_equal(c(fits(1:2), fits(c(1, 3)), fits(3:2)), c(TRUE, FALSE, FALSE), label = k[2L])
  }
})

test_that("the lines that changed are told beside times, last digits and lines in random order", {
  told <- function(...) with(changes(...), lines[kind %in% c("output_changed", "error_fixed")])
  # the numbers of a result stay, also where one run prints a line more
  fold <- function(k, time, result = c(2.31, 2.54, 2.47)[k]) sprintf("fold %d: rmse %s (%s s)", k, result, time)
  first <- function(result = 2.31) c("filling the cache", fold(1, 0.51, result), fold(2, 0.62))
  second <- function(result = 2.31) c(fold(1, 0.55, result), fold(2, 0.64))
  d <- changes("a", c("a", first()), "a", c("a", second()))
  expect_equal(d$lines[2L], "+ fold 1: rmse 2.31 (<number> s)\n+ fold 2: rmse 2.54 (<number> s)")
  expect_true(accepts(rules_for(d), "a", c("a", first()), "a", c("a", second())))
  expect_false(accepts(rules_for(d), "a", c("a", first(2.4)), "a", c("a", second(2.4))))
  size <- function(n, time) sprintf("n = %d: %s s", n, time)
  d <- changes(size(c(100, 1000), c(0.51, 4.1)), size(c(10, 100, 1000), c(0.11, 0.55, 4.2)),
               size(c(100, 1000), c(0.53, 4.4)), size(c(10, 100, 1000), c(0.12, 0.58, 4.3)))
  expect_equal(d$lines[2L], "+ n = 10: <number> s")
  expect_equal(d$cand[2L], "n = 10: 0.11 s")
  expect_equal(told(size(c(100, 1000), c(0.51, 4.1)), size(1000, 4.2), size(c(100, 1000), c(0.53, 4.4)), size(1000, 4.3)),
               "- n = 100: <number> s")
  # a time of day is one number, as its hour is the same in two runs
  log <- function(time) c("a", paste0("INFO [", time, "] fitting 3 groups"))
  d <- changes("a", log("2026-12-25 10:12:31"), "a", log("2026-12-25 10:12:44"))
  expect_equal(d$lines[2L], "+ INFO [<number>] fitting 3 groups")
  expect_true(accepts(rules_for(d), "a", log("2026-12-26 09:01:02"), "a", log("2026-12-26 09:01:15")))
  for (time in list(c("Sat Dec 26 10:12:31 2026", "Sat Dec 26 10:12:40 2026"), c("10:12:31.5", "10:12:32.1"),
                    c("26.12.2026 10:12", "26.12.2026 10:13"), c("2026-12-26T10:12:31", "2026-12-26T10:12:32"))) {
    expect_equal(told("a", c("a", paste("at", time[1L], "x")), "a", c("a", paste("at", time[2L], "x"))), "+ at <number> x")
  }
  # lines whose last digit moved are no part of the change next to them
  fit <- function(x) sprintf("%s %s", c("height", "weight"), c(1.50000, x))
  expect_equal(told(fit("2.50000"), c("Converged in 7 steps", fit("2.50001"))), "+ Converged in 7 steps")
  # nor is what the step printed before an error that is fixed, in random order or with a time
  fails <- function(...) list(transcript = c(...), error = "boom", error_class = "simpleError")
  worker <- function(...) sprintf("worker %d ready", c(...))
  took <- function(time) sprintf("took %s s", time)
  expect_equal(told(fails(took(0.1), worker(1:3)), c(took(0.2), worker(3:1), "ok"), fails(took(0.3), worker(2:1, 3)),
                    c(took(0.4), worker(1:3), "ok")), "- boom\n+ ok")
  # lines that come in random order, or a random number of times, are told only where no run prints as many
  d <- changes(c("rows: 17", worker(1:3)), c("rows: 18", worker(3, 1, 2)), c("rows: 17", worker(2, 1, 3)),
               c("rows: 18", worker(1, 3, 2)))
  expect_equal(d$lines[2L], "- rows: 17\n+ rows: 18")
  expect_equal(told(c("a", rep("retrying", 2)), c("b", rep("retrying", 4)), c("a", "retrying"), c("b", rep("retrying", 3))),
               "- a\n+ b\n+ retrying")
  # their order is no part of a rule: 8 and 9 are gone, 5 and 6 are new, and both versions have 1 to 3
  crew <- function(five, ...) {
    line <- function(k) ifelse(k > 7, sprintf("queue %d closed", k), worker(replace(k, k == 5, five)))
    do.call(changes, lapply(list(...), line))
  }
  rules <- rules_for(crew(5, c(1:3, 8, 9), c(6, 1, 5, 2, 3), c(9, 2, 8, 1, 3), c(3, 5, 2, 6, 1)))
  later <- list(c(8, 3, 9, 1, 2), c(5, 3, 2, 1, 6), c(2, 1, 9, 3, 8), c(1, 6, 5, 2, 3))
  expect_true(accept_all(rules, do.call(crew, c(5, later))))
  expect_false(accept_all(rules, do.call(crew, c(7, later))))
  # also where one version only prints them in random order, or where they are around a line that both print
  expect_equal(told("a", c("a", worker(6:5)), "a", c("a", worker(5:6))), "+ worker 5 ready\n+ worker 6 ready")
  expect_equal(told(c("a", worker(6:5)), "a", c("a", worker(5:6)), "a"), "- worker 5 ready\n- worker 6 ready")
  around <- function(k) c(worker(k[1L]), "a", worker(k[2L]))
  expect_equal(told(around(6:5), "a", around(5:6), "a"), "- worker 5 ready\n- worker 6 ready")
  # another order alone is a change where all runs agree, and where nothing else can be told
  expect_equal(told(c("a", "b"), c("b", "a")), "+ b\n- b")
  random <- function(order, k) c(order, if (k) "now and then")
  expect_equal(changes(random(c("a", "b"), TRUE), random(c("b", "a"), FALSE), random(c("a", "b"), FALSE),
                       random(c("b", "a"), TRUE))$kind, c("unstable", "output_changed"))
})

test_that("the lines of two versions are matched by what they say, as many as can be", {
  told <- function(...) with(changes(...), lines[kind == "output_changed"])
  # gone, replaced and new ones between the lines both print; one at another place is gone and new
  expect_equal(told(c("a", "s", "b"), c("s", "B", "c")), "- a\n- b\n+ B\n+ c")
  expect_equal(told(c("a", "s", "b"), c("s", "b", "a", "c")), "- a\n\n+ a\n+ c")
  # next to random numbers, a steady one is the same line only with the same value
  fits <- function(a, b) sprintf("converged in %d iterations", c(a, b))
  expect_equal(told(c("a", fits(5, 7)), c("b", fits(4, 9)), c("a", fits(5, 8)), c("b", fits(4, 6))),
               "- a\n+ b\n- converged in 5 iterations\n+ converged in 4 iterations")
  expect_equal(told(c("T 1", "[1] 0.84", "[1] 60", "T 6"), c("T 7", "[1] 99", "[1] 0.51", "[1] 60", "T 7"),
                    c("T 5", "[1] 0.75", "[1] 60", "T 9"), c("T 9", "[1] 99", "[1] 0.73", "[1] 60", "T 7")), "+ [1] 99")
  # and those are the same whose number a run more, printed above them, puts at another place
  one <- c("a", "[1] 3", "[1] 4")
  more <- c("a", "[1] 0.7", "[1] 3", "[1] 4")
  expect_equal(told("a", one, "a", more), "+ [1] 3\n+ [1] 4")
  expect_equal(told("a", more, "a", one), "+ [1] 3\n+ [1] 4")
  expect_equal(told("a", c("a", "[1] 0.7", "[1] 71"), "a", c("a", "[1] 0.3", "[1] 0.4", "[1] 71")), "+ [1] <number>\n+ [1] 71")
  # short times: the same in both runs by chance, there or in another line, or of workers in random order
  took <- function(...) sprintf("took %d s", c(...))
  expect_equal(told(c(took(1), "done", took(1, 5)), took(5, 4, 3), c(took(4), "done", took(1, 4)), took(5, 6, 3)), "- done")
  expect_equal(told("a", c("a", took(1, 2)), "a", c("a", took(2, 3))), "+ took <number> s\n+ took <number> s")
  expect_equal(told(took(0, 0, 0), took(0, 1), took(0, 0, 0), took(0, 0)), "- took <number> s")
  fold <- function(k, time) sprintf("fold %d: %d s", k, time)
  expect_equal(told(c("a", fold(1:2, 1:2)), c("b", fold(2:1, 3:4)), c("a", fold(2:1, 5:6)), c("b", fold(2:1, c(3, 7)))),
               "- a\n+ b")
  # which number is the time is seen as well where one run prints a line more
  expect_equal(told("a", c("a", fold(1:2, 1:2)), "a", c("a", fold(1, 3))), "+ fold 1: <number> s")
  expect_equal(told("a", c("a", fold(1, 3)), "a", c("a", fold(1:2, 1:2))), "+ fold 1: <number> s")
  # a number that needs other blanks before it, as summary() of a data frame puts them
  expect_equal(told(c(" Min.   :1.000  ", " Max.   :9.990  "), c(" Min.   : 1.00  ", " Max.   :10.01  ")),
               "-  Max.   :9.990  \n+  Max.   :10.01  ")
  # numbers are the same within `tol` of the smallest, and lines within `tol` of each other
  codes <- pkgdossier:::number_codes
  expect_equal(codes(c(1, 1, 1, 2), c("1.00008", "1.00000", "1.00016", "1.00000"), 1e-4), c(2, 2, 3, 4))
  expect_equal(codes(c(1, 1, 1), c("10:12:31", "10:12:31", "10:12:32"), 1e-4), c(1, 1, 3))
  expect_equal(told(c("x 1.00000", "x 1.00008", "a"), c("x 1.00000", "x 1.00016", "b")), "- a\n+ b")
  # only shared ends are matched where there are too many lines
  lines <- function(...) list(key = c(...), loose = c(...), random = rep(FALSE, ...length()))
  match_lines <- function(...) paste(pkgdossier:::match_lines(lines(1, 2, 3, 4, 5), lines(1, 6, 3, 7, 5), ...), collapse = "")
  expect_equal(match_lines(), "=+-=+-=")
  expect_equal(match_lines(max_cells = 8), "=---+++=")
})

test_that("a drawn line that got longer, and a blank more beside a colon, are changes", {
  bar <- function(n) c("Share", paste0("|", strrep("=", n), strrep(" ", 10 - n), "|"))
  expect_equal(changes(bar(2), bar(4))$lines, "- |==        |\n+ |====      |")
  expect_false(accepts(rules_for(changes("Share", bar(2))), "Share", bar(4)))
  expect_equal(changes("Number of obs : 5", "Number of obs: 5")$kind, "output_changed")
  expect_equal(nrow(changes("x  1.50000", "x 1.50001")), 0L)
})

test_that("a rule for a warning, an error or a value accepts no other that takes its place", {
  warn <- function(...) list(warnings = c(...))
  fails <- list(error = "boom", error_class = "simpleError")
  classes <- function(a, b) list(warnings = c("A", "B"), warning_classes = list(a, b))
  two <- "Is x * y\nfine?"
  cases <- list(  # the baseline, what was read, and what comes later
    "gone, one of two" = list(warn("A", "B"), warn("B"), warn("A")),
    "new, of two lines" = list(warn(), warn(two), warn("Is x + y\nfine!")),
    "gone, with a wildcard" = list(warn(two, "Is x + y\nfine!"), warn("Is x + y\nfine!"), warn(two)),
    "a class" = list(classes("old", "old"), classes("new", "old"), classes("old", "new")),
    "an error fixed, output" = list(fails, "1", "2"),
    "an error fixed, a line more" = list(fails, "1", c("1", "2")),
    "an error fixed, a warning" = list(fails, "1", list(transcript = "1", warnings = "A")),
    "an error fixed, nothing printed" = list(fails, character(), "1"),
    "an error fixed, a warning gone" = list(c(fails, warn("A", "B")), warn("A"), warn("B")),
    "an error fixed, a warning that was there" = list(c(fails, warn("A")), warn("A"), warn()),
    "an error fixed, a plot" = list(fails, list(files = "a.png", plot_md5 = "a"), character()),
    "a wildcard" = list(value("ok"), value("*"), value("**")),
    "a text with one" = list(value("ok"), value("ok?"), value("okay")),
    "no text" = list(value("ok"), value(""), value("wrong")),
    "NA" = list(value("ok"), value("NA"), value("wrong")),
    "text like a rule" = list(value("ok"), value("<diff>\n+ *"), value("<diff>\n+ a")),
    "text like a rule, no wildcard" = list(value("ok"), value("<diff>\n+ b"), value("<diff>\n+ a")),
    "numbers in a text" = list(value("ok"), value("n = 100000 ?"), value("n = 100001 ?")),
    "a number" = list(value(number = 1.5), value(number = 1.6), value(number = 1.601)),
    "texts, which one is gone" = list(texts("a", "b", "c"), texts("a", "c"), texts("a", "b")),
    "texts, a new one" = list(texts("a"), texts("a", "b"), texts("a", "c")),
    "texts, the first one" = list(texts(), texts("a"), texts("b")),
    "texts, the only one left" = list(texts("a", "b"), texts("a"), texts("b")),
    "names" = list(sized("3", "a,b,c"), sized("3", "a,b,d"), sized("3", "a,b,e")),
    "more names than are shown, one with a wildcard" =
      list(sized("0", ""), sized("0", "a*,b,c,d,e,f"), sized("0", "a*,b,c,d,e,g")),
    "a size, and which names are gone" = list(sized("3", "a,b,c"), sized("2", "a,b"), sized("2", "b,c")),
    "a class, and which names are gone" = list(sized("3", "a,b,c"), sized("3", "a,b,d", "new"), sized("3", "a,b,e", "new")),
    "a class only" = list(sized("3", "a,b,c"), sized("3", "a,b,c", "new"), sized("3", "a,b,d", "new")),
    "a class and a size" = list(sized("3", ""), sized("4", "", "new"), sized("5", "", "new")),
    "what had no size" = list(sized(NA, "", "NULL"), sized("2", ""), sized("0", "")),
    "a size only" = list(sized("3", ""), sized("4", ""), sized("4", "a,b,c,d")))
  for (s in names(cases)) {
    case <- cases[[s]]
    d <- changes(case[[1]], case[[2]])
    later <- changes(case[[1]], case[[3]])
    rules <- rules_for(d)
    # from the file, from the file as others read it, and from the table itself
    for (by in list(rules, utils::read.csv(rules), read_elsewhere(rules), d)) {
      expect_equal(c(accept_all(by, d), accept_all(by, later)), c(TRUE, FALSE), label = s)
    }
    accept_differences(d, rules)  # again: no rule more
    expect_equal(nrow(pkgdossier:::read_accept(rules)), nrow(d), label = s)
  }
  number <- rules_for(changes(value(number = 1.5), value(number = 1.6)))
  expect_true(accepts(number, value(number = 1.5), value(number = 1.60001)))  # within `tol`
  expect_false(accepts(number, value("1.5"), value("1.60001")))  # but not in a text
  fixed <- rules_for(changes(fails, "x 1.5"))
  expect_true(accepts(fixed, fails, "x 1.50001"))
  expect_false(accepts(fixed, fails, "x 1.51"))
  expect_false(accepts(fixed, list(error = "bang", error_class = "simpleError"), "x 1.5"))
  # with a small `tol`, a rule has as many digits as it takes
  small <- function(x) {
    data.frame(kind = "value_moved", scenario = "a", step = "s", path = "x$a", cand = pkgdossier:::fmt_num(x, 1e-9),
               stringsAsFactors = FALSE)
  }
  got <- function(x) pkgdossier:::apply_accept(small(x), small(0.123456789012), 1e-9)$diffs$accepted
  expect_equal(c(got(0.123456789012), got(0.12345678902), got(0.1234567899)), c(TRUE, TRUE, FALSE))
  # the default of an argument is compared letter by letter
  api <- function(default) list(f = list(type = "function", args = "x", defaults = c(x = default)))
  rules <- rules_for(pkgdossier:::api_diff(api("1"), api("100000")))
  shown <- function(default) !pkgdossier:::apply_accept(pkgdossier:::api_diff(api("1"), api(default)), rules)$diffs$accepted
  expect_equal(c(shown("100000"), shown("100001")), c(FALSE, TRUE))
  rules <- rules_for(pkgdossier:::api_diff(api("1"), api("n * 2")))
  expect_equal(c(shown("n * 2"), shown("n * 3 * 2")), c(FALSE, TRUE))
  # a warning whose numbers differ between runs is none that comes or goes with an error that is fixed
  before <- c(fails, warn("grad 0.1"))
  expect_equal(changes(before, warn("grad 0.3"), before, warn("grad 0.4"))$lines, c(NA, "- boom"))
  # an error of several strings, as a run of an earlier version holds it
  several <- function(class) list(error = c("a", "b"), error_class = class)
  expect_equal(changes("1", several("e"), "1", several("e"))$cand, "a\nb")
  expect_equal(changes(several("e"), "1", several("e"), "1")$lines, "- a\n- b\n+ 1")
  expect_equal(changes(several("e"), several("f"))$kind, "condition_class_changed")
  # or one without any
  none <- list(error = character(), error_class = "e")
  expect_equal(changes("1", none)$kind, "error_new")
  expect_equal(changes(none, "1")$kind, "error_fixed")
  # nor is a number of images that differs between runs
  drawn <- function(n) list(files = paste0(seq_len(n), ".png"), plot_md5 = letters[seq_len(n)])
  expect_equal(changes(fails, drawn(1L))$lines, "- boom\n+ 1 image(s)")
  expect_equal(changes(fails, drawn(1L), fails, drawn(2L))$lines, c(NA, "- boom"))
})

test_that("beside a wildcard <number> is one number, and what a wildcard stands for can be one that varies", {
  fails <- function(text) list(error = text, error_class = "simpleError")
  # whether the rule accepts a new error with the texts of the candidate's two runs
  fits <- function(cand, first, second = first) {
    d <- changes("1", fails(first), "1", fails(second))
    accept_all(data.frame(kind = "error_new", scenario = "", step = "", path = "", cand = cand), d[d$kind == "error_new", ])
  }
  # the number that the rule names is the one that is compared, whatever follows
  chains <- function(n, s = c(0.51, 0.42)) sprintf("chain 1: %s s, %d divergent\n\nchain 2: %s s, 0 divergent", s[1L], n, s[2L])
  for (by in c("chain 1: <number> s, 0 divergent*", "chain ?: <number> s, 0 *")) {
    expect_equal(c(fits(by, chains(0)), fits(by, chains(57))), c(TRUE, FALSE), label = by)
    expect_equal(c(fits(by, chains(0), chains(0, 3:4)), fits(by, chains(57), chains(57, 3:4))), c(TRUE, FALSE), label = by)
  }
  expect_false(fits("took <number> s, 5 failed*", "took 1 s, 90 failed; then took 2 s, 5 failed"))
  expect_false(fits("<number>1 left*", "0.51 left"))
  row <- function(x) accept_all(data.frame(kind = "output_changed", scenario = "", step = "", path = "", cand = "b <number> 5 *"), changes("a", x))
  expect_equal(c(row("b 0.51 5 7 0.2"), row("b 0.51 7 5 0.2")), c(TRUE, FALSE))
  # a hyphen or a point before a number, and a point behind it, are part of it: a rule can name them all the same
  for (by in c("job-* failed", "job* failed", "job-???? failed", "job-<number> failed", "job<number> failed", "*-<number> *")) {
    expect_true(fits(by, "job-4821 failed", "job-5177 failed"), label = by)
    expect_true(fits(by, "job-4821 failed"), label = by)
    expect_false(fits(sub("^[*j]", "k", by), "job-4821 failed", "job-5177 failed"), label = by)
  }
  for (by in c("gave up after *.", "gave up after *", "gave up after <number>.", "gave up after <number>", "gave up* <number>.")) {
    expect_true(fits(by, "gave up after 57.", "gave up after 61."), label = by)
    expect_true(fits(by, "gave up after 57."), label = by)
  }
  # so of printed output, too
  line <- function(cand, first, second) {
    accept_all(data.frame(kind = "output_changed", scenario = "", step = "", path = "", cand = cand), changes("a", first, "a", second)[-1L, ])
  }
  for (by in c("job-* failed", "job* failed", "job-<number> *")) expect_true(line(by, "job-4821 failed", "job-5177 failed"), label = by)
  for (by in c("stop at *.", "stop at *", "s* at *.")) expect_true(line(by, "stop at 57.", "stop at 61."), label = by)
  expect_false(line("job-* failed", "job 4821 left", "job 5177 left"))
  expect_false(line("run-* of 5: job-* failed", "run 3 of 6: job-4821 failed", "run 3 of 6: job-5177 failed"))
  expect_false(line("took 0.* s", "took 0.51 s", "took 0.63 s"))
  # a number without them has none that a rule could name
  expect_true(line("*-*", "job-4821", "job-5177") && line("temp -*", "temp -12", "temp -15") && line("*.*", "at 0.51", "at 0.63"))
  for (by in c("*-*", "*.*", "*.", "temp -*", "temp *.", "temp *..", "--*", "*--*", "*-.*", "+*")) {
    expect_false(line(by, "temp 123", "temp 456"), label = by)
    expect_false(fits(by, "temp 123", "temp 456"), label = by)
  }
  later <- function(by) line(by, c("job-4821 up", "job-22 failed"), c("job-5177 up", "job-34 failed"))
  expect_equal(vapply(c("job-*", "job-* failed", "*-*", "*--*", "run-*"), later, NA, USE.NAMES = FALSE), c(TRUE, FALSE, FALSE, FALSE, FALSE))
  ip <- function(by) fits(by, "no reply from 10.0.0.57", "no reply from 10.0.0.83")
  expect_equal(c(ip("no reply from 10.0.0.*"), ip("no reply from 10.0.1.*")), c(TRUE, FALSE))
  # but no digit of a number that differs from run to run, and the others only where they are the same
  expect_equal(c(fits("took 0.* s", "took 0.51 s"), fits("took 0.* s", "took 0.51 s", "took 0.63 s")), c(TRUE, FALSE))
  expect_true(fits("took * s", "took 0.51 s", "took 0.63 s"))
  expect_false(fits("after 3 of 5: job-* failed", "after 4 of 5: job-4821 failed", "after 4 of 5: job-5177 failed"))
  # characters that mean something in a regular expression are themselves
  expect_true(fits("(<number>) [*] ^$.|\\d{2}+", "(3) [a] ^$.|\\d{2}+"))
})

test_that("rules made by hand or by an earlier version accept no more than they say", {
  base <- c("fit", "x 1.5", "note", "df: 18")
  one <- sub("18", "17", base)
  two <- sub("1.5", "3.5", one)
  gone <- base[-3]
  by <- function(cand, edit = changes(base, one)) {
    edit$cand <- cand
    c(one = accepts(edit, base, one), two = accepts(edit, base, two), gone = accepts(edit, base, gone))
  }
  hand <- data.frame(kind = "output_changed", scenario = "*", step = "", path = NA, cand = NA, stringsAsFactors = FALSE)
  # `cand` stands for each changed line, an empty one for a line that is gone, `*` for all
  expect_equal(by("*", hand), c(one = TRUE, two = TRUE, gone = TRUE))
  expect_equal(by("", hand), c(one = FALSE, two = FALSE, gone = TRUE))
  expect_equal(by(NA, hand), c(one = FALSE, two = FALSE, gone = TRUE))  # an empty column, as read.csv() reads it
  expect_equal(by("df: 17", hand), c(one = TRUE, two = FALSE, gone = FALSE))
  expect_equal(by("df: *", hand), c(one = TRUE, two = FALSE, gone = FALSE))
  expect_equal(by("*: *", hand), c(one = TRUE, two = FALSE, gone = FALSE))
  expect_equal(by("?*", hand), c(one = TRUE, two = TRUE, gone = FALSE))
  expect_equal(by("x 3.5", hand), c(one = FALSE, two = FALSE, gone = FALSE))  # the first of two
  # a pattern put into a row of differences() is kept, and other text is not taken for one
  expect_equal(by("*"), c(one = TRUE, two = TRUE, gone = TRUE))
  expect_equal(by("df: *"), c(one = TRUE, two = FALSE, gone = FALSE))
  expect_equal(by("df: 17"), c(one = TRUE, two = FALSE, gone = FALSE))
  part <- transform(changes(value("ok"), value("a*b")), cand = "a*")
  expect_true(accepts(part, value("ok"), value("ac")))
  # a rule for a new line does not speak for one that is gone elsewhere
  new <- transform(hand, cand = "new")
  expect_true(accepts(new, base, c(base, "new")))
  expect_false(accepts(new, base, c(base[-1], "new")))
  # a column of the user's own is not taken for `lines` or `reason`
  own <- transform(hand, cand = "df: 17", lines_n = "+ 1", reason_by = "me")
  expect_equal(pkgdossier:::apply_accept(changes(base, one), own)$diffs$accepted_reason, "accepted")
  own <- changes(base, one)[c("kind", "scenario", "step", "path", "cand")]
  expect_equal(utils::read.csv(rules_for(transform(own, lines_n = "+ 1")))$cand, "df: 17")
  # but it is kept in a file that gets more rules, also two of a name; rules that are there already are not added
  mine <- tempfile(fileext = ".csv")
  writeLines(enc2utf8(c("who,kind,scenario,step,path,cand,reason,\"when, by date\",who",
                        "Ann,output_changed,a,s,console,df: 17,\"said \"\"yes\"\"\",May,J\u00fcrgen",
                        ",plot_changed,a,s,,*,,,\"two\nlines\"")), mine, useBytes = TRUE)
  for (again in 1:2) accept_differences(rbind(changes(base, two), changes(value("ok"), value("no"))), mine, reason = "new")
  got <- utils::read.csv(mine, check.names = FALSE, encoding = "UTF-8", na.strings = character())
  expect_equal(names(got), c("kind", "scenario", "step", "path", "cand", "reason", "who", "when, by date", "who"))
  expect_equal(got$reason, c("said \"yes\"", "", "new", "new"))
  expect_equal(unname(as.list(got[7:9])), list(c("Ann", "", "", ""), c("May", "", "", ""), c("J\u00fcrgen", "two\nlines", "", "")))
  expect_true(accepts(mine, base, one))
  # as are one with a name that pkgdossier uses, `lines` or a second `reason`, and one in a saved table of differences()
  bar <- "10%\r20%"
  writeLines(c("kind,scenario,step,path,cand,reason,lines,reason", "output_changed,a,s,,10%<U+000D>20%,read,12-15,by Ann"), mine)
  expect_true(accepts(mine, "a", bar))
  accept_differences(changes(base, one), mine)
  got <- utils::read.csv(mine, check.names = FALSE)
  expect_equal(names(got)[-(1:5)], c("reason", "lines", "reason"))
  expect_equal(unname(as.list(got[1L, -(1:4)])), list("10%<U+000D>20%", "read", "12-15", "by Ann"))
  expect_true(accepts(mine, "a", bar) && accepts(mine, base, one))
  writeLines(c("kind,scenario,step,path,cand,reason,lines", "output_changed,a,s,,df: 17,read,-3"), mine)
  expect_true(accepts(mine, base, one))
  utils::write.csv(cbind(changes(base, one), owner = "Ann"), mine, na = "")
  accept_differences(changes(value("ok"), value("no")), mine)
  got <- utils::read.csv(mine)
  expect_equal(names(got)[-(1:5)], c("reason", "owner"))
  expect_equal(got$owner, c("Ann", ""))
  expect_true(accepts(mine, base, one))
  # a row of missing values is no rule, as a row of empty cells is none
  hand[] <- NA
  expect_false(accepts(hand, base, one))
  # the table of differences saved as a file: its column `lines` is mostly empty
  file <- tempfile(fileext = ".csv")
  utils::write.csv(changes(value(number = 1.5), value(number = 1.6)), file, row.names = FALSE, na = "")
  for (by in list(file, utils::read.csv(file), transform(utils::read.csv(file), lines = ""))) {
    expect_true(accepts(by, value(number = 1.5), value(number = 1.6)))
    expect_false(accepts(by, value(number = 1.5), value(number = 1.7)))
  }
  # where it is not, it says what a rule accepts, also of the codes of to_csv() that a package prints
  code <- c(base, "<U+000D>")
  utils::write.csv(changes(base[-3], code), file, row.names = FALSE, na = "")
  expect_true(accepts(file, base[-3], code))
  expect_false(accepts(file, base[-3], c(code, "more")))
  # a reason in any encoding is shown as UTF-8
  bytes <- "gr\u00fcn"
  Encoding(bytes) <- "bytes"
  reason <- pkgdossier:::apply_accept(changes(base, one), transform(hand, cand = "*", reason = bytes))$diffs$accepted_reason
  expect_equal(c(reason, Encoding(reason)), c("gr\u00fcn", "UTF-8"))
})

test_that("a name with a wildcard in it is meant alone as long as it is there", {
  exports <- function(...) sapply(c(...), function(f) list(type = "function", args = character(), defaults = character()),
                                  simplify = FALSE)
  gone <- function(...) pkgdossier:::api_diff(exports("%*%", "%+%", "%in%", "f"), exports(...))
  rules <- rules_for(gone("%+%", "%in%", "f"))
  later <- pkgdossier:::apply_accept(gone("f"), rules)$diffs
  expect_equal(later$path[later$accepted], "%*%")
  expect_equal(utils::read.csv(rules)$cand, "*")  # the path says it all, and the file says so
  # and a grouped row names an object by `*`
  d <- data.frame(kind = "field_added", severity = 4L, scenario = "a", step = c("s", "t"), label = "s",
                  path = c("m1$se", "m2$se"), base = NA_character_, cand = NA_character_, rel_change = NA_real_,
                  detail = NA_character_, lines = NA_character_, news = NA_character_, no_news = NA, accepted = FALSE,
                  stringsAsFactors = FALSE)
  rules <- rules_for(pkgdossier:::group_differences(d))
  expect_equal(pkgdossier:::apply_accept(d, rules)$diffs$accepted, c(TRUE, FALSE))
})

test_that("an accepted unstable step is shown again when the candidate's runs end otherwise", {
  fails <- list(error = "boom", error_class = "simpleError")
  later <- list(steady = list("x 3", "x 3"), random = list("x 3", "x 4"), once = list("x 3", fails),
                always = list(fails, fails), skipped = list("x 3", list(not_run = TRUE)),
                cut = list(fails, list(error = "timed out", error_class = "pkgdossier_timeout")))
  # whether the rule for each (the columns) accepts the others (the rows), after a baseline with the runs `a` and `b`
  accepted <- function(a, b) {
    rows <- lapply(later, function(y) subset(changes(a, y[[1]], b, y[[2]]), kind == "unstable"))
    sapply(rows, function(r) vapply(rows, function(d) pkgdossier:::apply_accept(d, rules_for(r))$diffs$accepted, NA))
  }
  own <- diag(length(later)) == 1
  expect_equal(accepted("x 1", fails), own, ignore_attr = TRUE)
  # where only the numbers of the baseline differ, the step is compared, and a new error has a row of its own
  compared <- names(later) %in% c("steady", "always")
  expect_equal(accepted("x 1", "x 2"), own | outer(compared, compared), ignore_attr = TRUE)
  expect_equal(changes("x 1", fails, "x 2", fails)$kind, c("unstable", "error_new"))
  # nor has who accepts random numbers accepted that nothing is compared
  numbers <- rules_for(changes("x 1", "x 3", "x 2", "x 3"))
  expect_false(accepts(numbers, "x 1", "x 3", fails, "x 3"))
})

test_that("a message that R marks as bytes can be accepted and does not disturb other rules", {
  bytes <- "caf\u00e9"
  Encoding(bytes) <- "bytes"
  d <- data.frame(kind = "warning_new", scenario = "s", step = "t", path = "warning",
                  cand = c(bytes, "\r\u00e9", paste("Can\u2019t open", 1:9)), stringsAsFactors = FALSE)
  accepted <- function(by) which(pkgdossier:::apply_accept(d, by)$diffs$accepted)
  expect_equal(accepted(d[1L, ]), 1L)
  expect_equal(accepted(d[-1L, ]), 2:11)
  expect_equal(accepted(transform(d[1L, ], cand = "Can*")), 3:11)
  # a table of rules made by hand: no path, and the text in another encoding
  expect_equal(accepted(transform(d[1L, ], path = NA, cand = iconv("caf\u00e9", "UTF-8", "latin1"))), 1L)
  rules <- tempfile(fileext = ".csv")
  accept_differences(d[-1L, ], rules)
  for (again in 1:2) accept_differences(d, rules, reason = bytes)
  expect_equal(accepted(rules), 1:11)
  expect_equal(nrow(pkgdossier:::read_accept(rules)), nrow(d))
  # nor do bytes that are no text, as a run of an earlier version can hold, in a text or in a reason
  byte <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xe9)))
  d <- d[c(1L, 2L), ]
  d$cand[2L] <- byte
  for (by in list(rules_for(d), d)) expect_equal(accepted(by), 1:2)
  # (in a session of one byte for each letter, the byte is the letter)
  same <- pkgdossier:::as_utf8(bytes) == pkgdossier:::as_utf8(byte)
  for (one in 1:2) expect_equal(accepted(rules_for(d[one, ])), if (same) 1:2 else one)
  rules <- tempfile(fileext = ".csv")
  accept_differences(d[1L, ], rules, reason = byte)
  expect_equal(accepted(rules), if (same) 1:2 else 1L)
})

# Besides this session's: ASCII, Latin-1 and Japanese, as far as the computer has them.
session <- function(s) suppressWarnings(Sys.setlocale("LC_CTYPE", s))
other_sessions <- function(here) {
  Filter(function(s) nzchar(session(s)),
         c(here, "C", "German_Germany.1252", "de_DE.ISO8859-1", "Japanese_Japan.932", "ja_JP.SJIS"))
}

test_that("a rule written in one session accepts the same text, and no other, in another", {
  here <- Sys.getlocale("LC_CTYPE")
  withr::defer(session(here))
  sessions <- other_sessions(here)
  text <- c("limit \u221e", "p \u2264 0.05", "a \u2217 b", "caf\u00e9", "\u201cno\u201d\u2026", "\u65e5\u672c", "<U+221E>",
            "\ufeffa\n\ufeffb")
  other <- c("limit 8", "p = 0.05", "a c b", "cafe", "\"no\"...", "??", "\u221e", "a\nb")  # what is easily taken for it
  d <- data.frame(kind = "warning_new", scenario = "s", step = letters[seq_along(text)], path = "warning",
                  cand = text, stringsAsFactors = FALSE)
  for (from in sessions) {
    rules <- tempfile(fileext = ".csv")
    session(from)
    accept_differences(d[1:3, ], rules, reason = "gr\u00fcn, ja")
    accept_differences(d, rules)
    for (to in sessions) {
      session(to)
      got <- pkgdossier:::apply_accept(d, rules)
      expect_true(all(got$diffs$accepted), label = paste("written in", from, "and read in", to))
      expect_equal(got$info$rules, nrow(d))
      expect_identical(utf8ToInt(got$diffs$accepted_reason[1L]), utf8ToInt("gr\u00fcn, ja"))
      expect_false(any(pkgdossier:::apply_accept(transform(d, cand = other), rules)$diffs$accepted))
    }
  }
})

test_that("a rules file is read as editors and earlier versions leave it, also emptied", {
  d <- data.frame(kind = "plot_changed", scenario = "s", step = "t", path = NA_character_, cand = "gr\u00fcn",
                  stringsAsFactors = FALSE)
  rules <- tempfile(fileext = ".csv")
  applied <- function(...) {
    writeBin(c(..., recursive = TRUE), rules)
    pkgdossier:::apply_accept(d, rules)
  }
  head <- charToRaw("kind,scenario,step,path,cand,reason")
  end <- charToRaw("\r\n")
  green <- function(...) c(charToRaw("gr"), as.raw(c(...)), charToRaw("n"))
  utf8 <- green(0xc3, 0xbc)
  latin1 <- green(0xfc)
  rule <- function(cand, reason) c(charToRaw("plot_changed,s,t,,"), cand, charToRaw(","), reason, end)
  mark <- as.raw(c(0xef, 0xbb, 0xbf))
  here <- Sys.getlocale("LC_CTYPE")
  withr::defer(session(here))
  for (s in other_sessions(here)) {
    session(s)
    # a reason in Latin-1 does not stop a comparison, whatever the session's encoding
    expect_true(applied(head, end, rule(charToRaw("gr*"), latin1))$diffs$accepted, label = s)
    # nor does the mark that says UTF-8, an empty line, or a space before a name
    expect_true(applied(mark, head, end, end, rule(utf8, utf8), end)$diffs$accepted, label = s)
    expect_length(pkgdossier:::read_accept(rules)$cand, 1L)
    expect_true(applied(mark, end, end, head, end, rule(utf8, utf8))$diffs$accepted, label = s)
    expect_true(applied(charToRaw("kind, scenario, step, path, cand, reason"), end, rule(utf8, utf8))$diffs$accepted)
    if (isTRUE(l10n_info()[["UTF-8"]]) || isTRUE(l10n_info()[["Latin-1"]])) {
      expect_equal(applied(head, end, rule(latin1, latin1))$diffs$accepted_reason, "gr\u00fcn", label = s)
      expect_equal(applied(head, end, rule(latin1, latin1), rule(utf8, utf8))$diffs$accepted_reason, "gr\u00fcn", label = s)
      expect_length(pkgdossier:::read_accept(rules)$cand, 2L)
    }
    if (isTRUE(l10n_info()[["UTF-8"]])) {  # a letter Windows-1252 has and Latin-1 has not
      expect_equal(applied(head, end, rule(charToRaw("gr*"), as.raw(0x8a)))$diffs$accepted_reason, "\u0160")
    }
  }
  session(here)
  # UTF-16, all of it or lines that PowerShell has added, cannot be read
  wide <- function(x) as.vector(rbind(x, as.raw(0)))
  expect_error(applied(as.raw(c(0xff, 0xfe)), wide(c(head, end, rule(utf8, utf8)))), "Save it as UTF-8", fixed = TRUE)
  expect_error(applied(head, end, rule(utf8, utf8), wide(rule(utf8, utf8))), "Save it as UTF-8", fixed = TRUE)
  # nor does a column more whose name goes over two lines
  more <- charToRaw("kind,scenario,step,path,cand,\"who\nand when\"")
  expect_true(applied(more, end, rule(utf8, utf8))$diffs$accepted)
  expect_length(pkgdossier:::read_accept(rules)$cand, 1L)
  expect_error(applied(more, end, charToRaw("plot_changed,s,t,,*,me,now")), "more fields", fixed = TRUE)
  # without a rule nothing is accepted, and the first one can be added
  for (left in list(raw(), end, c(head, end), charToRaw("kind,scenario,step,path,cand"))) {
    none <- applied(left)
    expect_false(none$diffs$accepted)
    expect_equal(none$info$rules, 0L)
    accept_differences(d, rules)
    expect_true(pkgdossier:::apply_accept(d, rules)$diffs$accepted)
  }
})

test_that("a slip in a rules file does not accept what no rule names", {
  d <- data.frame(kind = c("plot_changed", "error_new"), scenario = "s", step = c("a", "b"), path = c(NA, "error"),
                  cand = c("1 image(s)", "wrong"), stringsAsFactors = FALSE)
  rules <- tempfile(fileext = ".csv")
  accepted <- function(...) {
    writeLines(c("kind,scenario,step,path,cand,reason", ...), rules)
    pkgdossier:::apply_accept(d, rules)$diffs$accepted
  }
  rule <- "plot_changed,s,a,,*,red"
  others <- rep("plot_changed,s,c,,*,red", 5)
  # a row of empty cells, as spreadsheet programs leave behind, also with a reason; `*` says "any"
  expect_equal(accepted(rule, ",,,,,"), c(TRUE, FALSE))
  expect_equal(accepted(rule, '"","","","","",""', ",,,,,old"), c(TRUE, FALSE))
  expect_equal(accepted("*,,,,,all"), c(TRUE, TRUE))
  # `NA` is a text
  expect_equal(accepted("plot_changed,s,a,,NA,red"), c(FALSE, FALSE))
  # one comma too many, near the start and further down, where read.csv() makes a row of its own of it
  for (before in list(character(), others)) {
    expect_error(accepted(before, paste0(rule, ",*")), "more fields than the first line has names", fixed = TRUE)
    expect_error(accepted(before, paste0(rule, ", as NEWS says")), "Text with a comma in it needs a double quote", fixed = TRUE)
  }
  expect_error(accepted(paste0('"1",', rule)), "a column of row names a name", fixed = TRUE)
  expect_error(pkgdossier:::check_compare_args(list(accept = rules)), "more fields", fixed = TRUE)  # before anything runs
  # a quote that is not closed; with a second one further down, the rules between them would be lost
  open <- 'plot_changed,s,a,,*,"red'
  inch <- 'plot_changed,s,a,,*,5" wide'
  for (slip in c(open, inch)) {
    for (before in list(character(), others)) expect_error(accepted(before, slip, rule), basename(rules), fixed = TRUE)
    expect_error(accepted(slip, rule, inch), "a double quote is not closed", fixed = TRUE)
  }
  # semicolons for commas, as some programs write them, also of a rule that has several lines
  for (r in list(rule, c('output_changed,s,c,console,"<diff>', "- a", '+ b",red'))) {
    writeLines(chartr(",", ";", c("kind,scenario,step,path,cand,reason", r)), rules)
    expect_error(pkgdossier:::apply_accept(d, rules), paste0(basename(rules), " lack the column.*commas between them"))
  }
  expect_equal(accepted('plot_changed,s,c,,*,"said ""no"",\nthen\n\n""yes"""', rule), c(TRUE, FALSE))
  expect_equal(accepted('plot_changed,s,c,,*,said "no"', rule), c(TRUE, FALSE))
  # a reason ends neither the file, as Ctrl-Z does on Windows, nor changes on the way
  unlink(rules)
  accept_differences(d[1L, ], rules, reason = "a\032b \r <U+000D>")
  accept_differences(d[2L, ], rules)
  expect_equal(pkgdossier:::apply_accept(d, rules)$diffs$accepted_reason, c("a\032b \r <U+000D>", "accepted"))
})

test_that("accepted differences are marked, left out of counts, and checked", {
  skip_if_installs()
  cmp <- get_res()$cmp
  d <- get_res()$d
  rules <- tempfile(fileext = ".csv")
  accept_differences(differences(cmp, kind = "plot_changed"), rules, reason = "new colour")
  accept_differences(differences(cmp, kind = "field_removed"), rules)
  accept_differences(data.frame(kind = "value_moved", scenario = "*", step = "nope", path = "",
                                cand = "*", stringsAsFactors = FALSE), rules)
  expect_equal(nrow(utils::read.csv(rules)), 3L)
  accept_differences(differences(cmp, kind = "plot_changed"), rules)  # duplicates are dropped
  expect_equal(nrow(utils::read.csv(rules)), 3L)

  acc <- compare_runs(d, accept = rules)
  a <- differences(acc, accepted = TRUE)
  expect_setequal(a$kind, c("plot_changed", "field_removed"))
  expect_equal(a$accepted_reason[a$kind == "plot_changed"], "new colour")
  expect_equal(a$accepted_reason[a$kind == "field_removed"], "accepted")
  expect_equal(nrow(differences(acc, accepted = FALSE)), nrow(differences(cmp)) - 2L)
  expect_equal(nrow(acc$meta$accept$unused), 1L)  # the rule for step "nope"
  out <- capture.output(print(acc))
  expect_true(any(grepl("2 difference(s) accepted by 3 rule(s)", out, fixed = TRUE)))
  expect_true(any(grepl("1 rule(s) match nothing now", out, fixed = TRUE)))
  expect_false(any(grepl("^  field_removed ", out)))
  expect_match(write_dossier_md(acc), "2 difference(s) accepted", fixed = TRUE)

  # whatever its kind, a difference that was accepted is accepted again
  every <- differences(cmp)
  expect_gt(length(unique(every$kind)), 5L)
  expect_gt(sum(!is.na(every$lines)), 0L)
  rules <- tempfile(fileext = ".csv")
  accept_differences(every, rules)
  expect_equal(every$kind[!differences(compare_runs(d, accept = rules))$accepted], character())

  # a value accepted at 0.6 shows up again if the candidate's value changes
  rule <- data.frame(kind = "value_moved", scenario = "intro", step = "estimate", path = "est$main",
                     cand = "0.7", stringsAsFactors = FALSE)
  expect_false(any(differences(compare_runs(d, accept = rule))$accepted))
  rule$cand <- "0.6"
  expect_equal(sum(differences(compare_runs(d, accept = rule))$accepted), 1L)
  # by more than the `tol` of the comparison
  rule$cand <- "0.601"
  expect_equal(sum(differences(compare_runs(d, tol = 0.01, accept = rule))$accepted), 1L)

  expect_error(check_differences(acc, max_severity = 1), "not accepted")
  expect_error(check_differences(cmp, max_severity = 1), "field_removed api/result res\\$b")
  expect_true(check_differences(acc, kind = c("plot_changed", "field_removed"), max_severity = 4))
  # a kind named is checked whatever its severity
  expect_error(check_differences(cmp, "output_changed"), "of kind output_changed are not accepted")
  expect_error(check_differences(cmp), "of severity 1 or more severe are not accepted")
  expect_error(compare_runs(d, accept = data.frame(kind = "x")), "lack the column")
  # the rules for slower and faster steps are given the `min_ratio` of the comparison
  given <- NULL
  local_mocked_bindings(apply_accept = function(diffs, accept, tol, min_ratio = NULL) {
    given <<- min_ratio
    stop("no more is needed")
  }, .package = "pkgdossier")
  expect_error(compare_runs(d, min_ratio = 1.5, accept = rule), "no more is needed")
  expect_equal(given, 1.5)
})

test_that("without a NEWS file, no_news = TRUE checks every difference", {
  cmp <- example_comparison()
  severe <- nrow(differences(cmp, max_severity = 1))
  cmp$differences$no_news <- NA
  cmp$meta$news <- list(file = NA_character_, note = "the candidate has no NEWS file", bullets = NULL)
  expect_equal(nrow(differences(cmp, no_news = TRUE)), nrow(cmp$differences))
  expect_equal(nrow(differences(cmp, no_news = FALSE)), 0L)
  expect_error(check_differences(cmp, max_severity = 1, no_news = TRUE),
               sprintf("^%d difference\\(s\\) .*the candidate has no NEWS file", severe))
})
