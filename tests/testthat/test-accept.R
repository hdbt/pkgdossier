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
  d <- data.frame(kind = "output_changed", scenario = "s", step = letters[seq_along(text)],
                  path = c(paste0(strrep("list(", 600L), "\r"), rep("console", length(text) - 1L)),
                  cand = text, stringsAsFactors = FALSE)
  rules <- tempfile(fileext = ".csv")
  accept_differences(d, rules, reason = "read")
  accepted <- function(cand, by = rules) {
    d$cand <- cand
    pkgdossier:::apply_accept(d, by)$diffs$accepted
  }
  expect_true(all(accepted(text)))
  expect_true(all(accepted(text, by = utils::read.csv(rules))))
  accept_differences(d, rules)  # the same differences again add no rule
  expect_equal(nrow(utils::read.csv(rules)), nrow(d))
  accept_differences(transform(d[2L, ], cand = "50%"), rules)  # another text of a step adds one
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
  if (isTRUE(l10n_info()[["UTF-8"]])) {  # some other sessions cannot write these letters
    rules <- tempfile(fileext = ".csv")
    accept_differences(d[-1L, ], rules)
    for (again in 1:2) accept_differences(d, rules, reason = bytes)
    expect_equal(accepted(rules), 1:11)
    expect_equal(nrow(utils::read.csv(rules)), nrow(d))
  }
})

test_that("a reason in another encoding than the session's does not stop a comparison", {
  rules <- tempfile(fileext = ".csv")
  writeBin(c(charToRaw("kind,scenario,step,path,cand,reason\nplot_changed,s,t,,*,gr"),
             as.raw(0xfc), charToRaw("n\n")), rules)
  d <- data.frame(kind = "plot_changed", scenario = "s", step = "t", path = NA_character_, cand = "",
                  stringsAsFactors = FALSE)
  expect_true(pkgdossier:::apply_accept(d, rules)$diffs$accepted)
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

  # a value accepted at 0.6 shows up again if the candidate's value changes
  rule <- data.frame(kind = "value_moved", scenario = "intro", step = "estimate", path = "est$main",
                     cand = "0.7", stringsAsFactors = FALSE)
  expect_false(any(differences(compare_runs(d, accept = rule))$accepted))
  rule$cand <- "0.6"
  expect_equal(sum(differences(compare_runs(d, accept = rule))$accepted), 1L)

  expect_error(check_differences(acc, max_severity = 1), "not accepted")
  expect_error(check_differences(cmp, max_severity = 1), "field_removed api/result res\\$b")
  expect_true(check_differences(acc, kind = c("plot_changed", "field_removed"), max_severity = 4))
  # a kind named is checked whatever its severity
  expect_error(check_differences(cmp, "output_changed"), "of kind output_changed are not accepted")
  expect_error(check_differences(cmp), "of severity 1 or more severe are not accepted")
  expect_error(compare_runs(d, accept = data.frame(kind = "x")), "lack the column")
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
