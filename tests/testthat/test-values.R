# What a step's values are compared by: numbers, short strings, dates and times one by
# one, and the class, size and names of every object. A step that only assigns its
# result shows nothing else.

runner <- new.env(parent = globalenv())
sys.source(system.file("runner", "runner.R", package = "pkgdossier"), envir = runner)
walk_settings <- list(skip_classes = default_skip_classes(), max_rows = 200L, max_length = 200L, max_cells = 400L)

# The record of a step `x <- value`, as the runner makes it, or with `name = ""` of a
# step that shows the value.
assigned <- function(value, name = "x") {
  f <- runner$flatten_values(value, name, 6L, walk_settings)
  list(id = "s", kind = "run", label = "s", code = "x <- f()", transcript = character(), printed = character(),
       warnings = character(), warning_classes = list(), shown_errors = character(),
       shown_error_classes = list(), elapsed = 0.01, cpu = 0.01, values = f$values, shapes = f$shapes,
       struct = runner$struct_paths(value, name, walk_settings$skip_classes), capped = f$capped,
       plot_md5 = character(), files = character(), w = 7, h = 7)
}
compare_values <- function(base, cand, base_b = base, cand_b = cand, name = "x") {
  opts <- list(tol = 1e-4, min_time = 0.03, min_ratio = 1.2, min_timings = 5, plot_tol = 0, png = FALSE,
               plots_base = tempdir(), plots_cand = tempdir())
  pkgdossier:::compare_step(assigned(base, name), assigned(base_b, name), assigned(cand, name),
                            assigned(cand_b, name), opts)
}
# "path: baseline -> candidate (detail)" for each difference
found <- function(base, cand, ...) {
  d <- compare_values(base, cand, ...)$diffs
  if (!nrow(d)) return(character())
  expect_true(all(d$kind == "value_moved"))
  sprintf("%s: %s -> %s (%s)", d$path, d$base, d$cand, d$detail)
}

test_that("a vector or table that got longer or shorter is one difference", {
  df <- data.frame(id = c("a", "b", "c"), v = c(1, 2, 3))
  expect_equal(found(c(1, 2, 3), c(1, 2)), "x: length 3 -> length 2 (size)")
  expect_equal(found(1, c(1, 2)), "x: length 1 -> length 2 (size)")
  expect_equal(found(c("a", "b"), "a"), "x: length 2 -> length 1 (size)")
  expect_equal(found(df, df[1, ]), "x: 3 rows -> 1 row (size)")
  expect_equal(found(df, df[0, ]), "x: 3 rows -> 0 rows (size)")
  expect_equal(found(matrix(1:4, 2), matrix(1:6, 2)), "x: 2 x 2 -> 2 x 3 (size)")
  expect_equal(found(list(1, 2), list(1)), "x: length 2 -> length 1 (size)")
  # the first number is compared all the same, also where it is the only one
  expect_equal(found(c(2, 3.5), 7), c("x[1]: 2 -> 7 (NA)", "x: length 2 -> length 1 (size)"))
  expect_equal(found(100, c(7, 5), name = ""), c("[1]: 100 -> 7 (NA)", "(value): length 1 -> length 2 (size)"))
  expect_equal(found(list(k = c(2, 3.5)), list(k = 2.00001)), "x$k: length 2 -> length 1 (size)")
  expect_equal(found(c(a = 2, b = 3.5), 7), "x: length 2 -> length 1 (size)")  # (by its name, if it has one)
  expect_equal(compare_values(c(2, 3.5), 7, c(4, 3.5), 7)$diffs$path, c(NA, "x"))  # (nor where it is random)
  expect_equal(compare_values(c(2, 3.5), 7, c(2, 3.5), 9)$diffs$path, c(NA, "x"))
  # also where the values themselves are over a cap, or of a class that is not walked
  expect_equal(found(1:300, 1:250), "x: length 300 -> length 250 (size)")
  expect_equal(found(data.frame(v = 1:300), data.frame(v = 1:250)), "x: 300 rows -> 250 rows (size)")
  skip_if_not_installed("data.table")
  expect_equal(found(data.table::data.table(v = 1:3), data.table::data.table(v = 1:2)), "x: 3 rows -> 2 rows (size)")
})

test_that("text that only moved up or down in a longer or shorter vector is no difference", {
  size <- function(n, m) sprintf("x: length %d -> length %d (size)", n, m)
  expect_equal(found(letters[1:5], c("new", letters[1:5])), size(5, 6))
  expect_equal(found(letters[1:5], letters[c(1, 4, 5)]), size(5, 3))
  expect_equal(found(factor(letters[1:3]), factor(c("new", letters[1:3]))), size(3, 4))
  expect_equal(found(c("a", NA, "b"), c("new", "a", NA, "b")), size(3, 4))
  day <- as.Date("2020-01-01")
  expect_equal(found(day + 1:3, day + 0:3), size(3, 4))
  # what was replaced is still reported, by its place in the baseline
  expect_equal(found(c("a", "b", "c", "d"), c("new", "a", "b", "C", "d")), c("x[3]: c -> C (text)", size(4, 5)))
  expect_equal(found("a", c("c", "d")), c("x: a -> c (text)", size(1, 2)))
  expect_equal(found(c("a", "b"), "b"), size(2, 1))
  # the report shows what only one version has, each by its own place
  v <- compare_values(c("a", "b", "c", "d"), c("new", "a", "c", "d", "e"))$values
  expect_equal(v$text_changed, list())
  expect_equal(v$only_base, list(list("x[2]", NA_real_, "b")))
  expect_equal(v$only_cand, list(list("x[1]", NA_real_, "new"), list("x[5]", NA_real_, "e")))
  # the columns of a table whose rows have no names, and a value that is not assigned
  df <- data.frame(s = c("u", "u", "v"), t = c("p", "q", "q"), n = 1)
  df <- df[c(1, 1:3), ]
  rownames(df) <- NULL
  longer <- rbind(data.frame(s = "w", t = "p", n = 1), df)
  expect_equal(found(df, longer), "x: 4 rows -> 5 rows (size)")
  expect_equal(found(df, longer, name = ""), "(value): 4 rows -> 5 rows (size)")
  expect_equal(found(letters[1:3], letters[2:3], name = ""), "(value): length 3 -> length 2 (size)")
  # elements with names are matched by them, and vectors of one length place by place
  codes <- stats::setNames(c("low", "high"), 1:2)
  expect_equal(found(codes, stats::setNames(c("low", "mid", "high"), 1:3)), c("x[2]: high -> mid (text)", size(2, 3)))
  expect_length(found(c("a", "b", "c"), c("b", "c", "a")), 3L)
})

test_that("text that differs between a version's runs is left out of longer vectors too", {
  moved <- function(...) with(compare_values(...)$diffs, paste(path, detail)[kind == "value_moved"])
  base <- function(r) c("a", "b", r, "c")
  cand <- function(r, b = "b") c("new", "a", b, r, "c")
  expect_equal(moved(base("r1"), cand("r3"), base("r2"), cand("r4")), "x size")
  expect_equal(moved(base("r1"), cand("r3", "B"), base("r2"), cand("r4", "B")), c("x[2] text", "x size"))
  # a change between some runs only
  expect_equal(moved(base("r"), cand("r", "B"), base("r"), cand("r")), "x size")
  # the runs of one version disagree on the length: only what has the same place is compared
  expect_equal(moved(letters[1:3], c("y", "z", letters[1:3]), c("z", letters[1:3])), character())
})

test_that("the texts that are gone or new are told for a rule, as a size does not say which", {
  told <- function(...) {
    d <- compare_values(...)$diffs
    sub("^- (length )?[0-9]+( rows)?\n[+] (length )?[0-9]+( rows)?", "", d$lines[d$detail %in% "size"])
  }
  expect_equal(told(c("hp", "wt", "cyl"), c("hp", "cyl")), "\n- wt")
  expect_equal(told(c("a", "b"), c("new", "b", NA, "")), "\n+ NA\n+")  # (new in place of a has a row of its own)
  expect_equal(told(character(), c("a", "b")), "\n+ a\n+ b")
  # (an only element has no number)
  expect_equal(told("a", character()), "\n- a")
  expect_equal(told(c("a", "b"), "b"), "\n- a")
  expect_equal(told(c("a", "b"), "b", name = ""), "\n- a")
  expect_equal(told("b", c("b", "a"), name = ""), "\n+ a")
  # with names, those are told, and of numbers nothing
  expect_equal(told(c(u = "a", v = "b"), c(u = "a", w = "c", v = "b")), "\n- no such names\n+ w")
  expect_equal(told(1:2, 1:3), "")
  # with names in one version only, no element has a row of its own: the replaced ones are told, too
  expect_equal(told(c("a", "b"), c(u = "new", v = "b", w = "c")), "\n- no names\n+ u, v, w\n- a\n+ new\n+ c")
  terms <- data.frame(term = c("age", "sex"), sig = c("yes", "no"))  # (its rows are known by their terms)
  twice <- `rownames<-`(terms[c(1L, 2L, 2L), ], NULL)
  expect_equal(told(terms, twice), "\n- age, sex\n+ 1, 2, 3\n+ sex\n+ no")
  expect_equal(told(twice, terms), "\n- 1, 2, 3\n+ age, sex\n- sex\n- no")
  # also where there are as many
  lines <- function(...) compare_values(...)$diffs$lines
  expect_equal(lines(c(u = "a", v = "b"), c("a", "c")), "- u, v\n+ no names\n- b\n+ c")
  expect_equal(lines(c("a", "b"), c(u = "a", v = "c")), "- no names\n+ u, v\n- b\n+ c")
  expect_equal(lines(c(u = "a", u = "b"), c("a", "c")), "- u, u#2\n+ no names\n- b\n+ c")
  same <- data.frame(term = c("age", "sex"), sig = "yes")
  expect_equal(lines(same, transform(same, term = "age")), "- age, sex\n+ 1, 2\n- sex\n+ age")
  # rows whose names are other numbers than their places, in one version and in both
  picked <- function(s, rows) data.frame(s = s, row.names = rows)
  expect_equal(told(picked(c("u", "u"), 1:2), picked(c("u", "v", "u"), c(1L, 21L, 3L))), "\n- 2\n+ 21, 3\n+ v")
  expect_equal(told(picked(c("u", "v", "u"), c(1L, 21L, 3L)), picked(c("u", "u"), c(1L, 3L))), "\n- 21\n+ no such names")
  # where a version has more than the caps allow, its texts are not known: none is told
  many <- function(n) data.frame(id = rep(c("ann", "bob"), length.out = n), arm = "A")
  expect_equal(told(rep(letters, 10), letters[1:5]), "")
  expect_equal(told(letters[1:5], rep(letters, 10)), "")
  expect_equal(told(many(201), many(199)), "")
  # the columns of a table whose rows have no names, in each of two tables and in a value that is not assigned
  df <- data.frame(s = c("u", "u", "v", "v"), t = c("p", "q", "q", "q"))
  without <- function(row) `rownames<-`(df[-row, ], NULL)
  last <- "\n- 4\n+ no such names"
  expect_equal(told(df, without(1L)), paste0(last, "\n- u\n- p"))
  expect_equal(told(df, without(1L), name = ""), paste0(last, "\n- u\n- p"))
  expect_equal(told(list(k = df, kk = df), list(k = without(1L), kk = without(2L))), paste0(last, c("\n- u\n- p", "\n- u\n- q")))
  # column after column, whatever order the session sorts letters in
  mixed <- data.frame(b = c("u", "u", "v"), A = "w", a = "k")
  expect_equal(told(mixed, `rownames<-`(mixed[c(1L, 1:3), ], NULL)), "\n- no such names\n+ 4\n+ u\n+ w\n+ k")
  # the columns of a table that is assigned are not taken for those of one that is shown (`s[1]`)
  joined <- function(...) {
    r <- list(...)
    r[[1L]]$values <- do.call(rbind, lapply(r, `[[`, "values"))
    r[[1L]]$shapes <- runner$join_shapes(lapply(r, `[[`, "shapes"))
    r[[1L]]
  }
  two <- function(shown, x) joined(assigned(shown, ""), assigned(x))
  opts <- list(tol = 1e-4, min_time = 0.03, min_ratio = 1.2, min_timings = 5, png = FALSE)
  d <- pkgdossier:::compare_step(two(df, df), NULL, two(without(2L), without(1L)), NULL, opts)$diffs
  expect_equal(d$path, c("(value)", "x"))
  expect_match(d$lines, "names\n- u\n- [pq]$")
  expect_equal(substring(d$lines, nchar(d$lines)), c("q", "p"))
  # nor the column of a table that is shown for an object of its name, assigned before
  for (x in list("a", 1, list(b = 2))) {
    shown <- function(...) joined(assigned(x), assigned(data.frame(x = c(...), k = 1), ""))
    d <- pkgdossier:::compare_step(shown("b", "b"), NULL, shown("c", "b", "b"), NULL, opts)$diffs
    expect_equal(d$lines, "- 2 rows\n+ 3 rows\n- no such names\n+ 3\n+ c")
  }
  # nor those of a table, or the elements of a vector, that have not changed
  arm <- function(n) data.frame(arm = c("low", "low", "high"))[seq_len(n), , drop = FALSE]
  for (same in list(df, list(data = df, n = 1), c("p", "q", "r", "s"))) {
    d <- pkgdossier:::compare_step(two(arm(2L), same), NULL, two(arm(3L), same), NULL, opts)$diffs
    expect_equal(d$lines, "- 2 rows\n+ 3 rows\n- no such names\n+ 3\n+ high")
  }
  # not what differs between a version's runs, and nothing of it is in the report's record
  expect_equal(told("a", c("a", "b", "r1"), "a", c("a", "b", "r2")), "\n+ b")
  # but a steady one next to it, whichever comes first
  expect_equal(told("r0", c("b", "r1"), "r9", c("b", "r2")), "\n+ b")
  expect_equal(told("r0", c("r1", "b"), "r9", c("r2", "b")), "\n+ b")
  expect_equal(told(c("b", "r1"), "r0", c("b", "r2"), "r9"), "\n- b")
  expect_null(compare_values("a", c("a", "b"))$values$texts)
})

test_that("a data.table of differences can be accepted, too", {
  # (here, as the tests of what is repeated, which come before, need data.table not to be loaded)
  skip_if_not_installed("data.table")
  d <- cbind(scenario = "a", step = "s", compare_values(list(a = 1, b = c("p", "q")), list(a = 2, b = "p"))$diffs)
  rules <- tempfile(fileext = ".csv")
  accept_differences(data.table::as.data.table(d), rules)
  for (by in list(rules, data.table::as.data.table(d))) expect_true(all(pkgdossier:::apply_accept(d, by)$diffs$accepted))
})

test_that("text, dates and times are compared, in vectors and in columns", {
  expect_equal(found(c("p", "q"), c("p", "r")), "x[2]: q -> r (text)")
  expect_equal(found(c("a", NA), c("a", "b")), "x[2]: NA -> b (text)")
  expect_equal(found(factor(c("u", "v")), factor(c("u", "w"))), "x[2]: v -> w (text)")
  expect_equal(found(as.Date("2020-01-01"), as.Date("2020-02-01")), "x: 2020-01-01 -> 2020-02-01 (text)")
  at <- function(h) as.POSIXct(paste("2020-01-01", h), tz = "UTC")
  expect_equal(found(at("10:00:00"), at("11:00:00")), "x: 2020-01-01 10:00:00 UTC -> 2020-01-01 11:00:00 UTC (text)")
  df <- data.frame(id = c("a", "b"), s = c("low", "low"), d = as.Date("2020-01-01"))
  expect_equal(found(df, transform(df, s = c("low", "high"))), "x$s[b]: low -> high (text)")
  expect_equal(found(df, transform(df, d = as.Date(c("2020-01-01", "2021-01-01")))),
               "x$d[b]: 2020-01-01 -> 2021-01-01 (text)")
  expect_equal(found("ok", strrep("z", 300)), "x: ok -> <more than 120 characters> (text)")
  expect_match(assigned(strrep("z", 300))$capped, "x: 1 string\\(s\\) of more than 120 characters")
  # the runner and the comparison use the same words for a long string
  expect_equal(pkgdossier:::long_string(), runner$long_string())
})

test_that("a changed class is a difference, storage and NA are not", {
  s3 <- function(class) structure(list(a = 1), class = class)
  expect_equal(found(s3("old"), s3(c("new", "old"))), "x: old -> new/old (class)")
  df <- data.frame(v = 1)
  expect_equal(found(df, structure(df, class = c("tbl_df", "tbl", "data.frame"))),
               "x: data.frame -> tbl_df/tbl/data.frame (class)")
  expect_equal(found(data.frame(v = factor("a")), data.frame(v = "a")), "x$v: factor -> character (class)")
  fit <- lm(mpg ~ wt, mtcars)  # a class that is not walked
  expect_equal(found(fit, structure(fit, class = c("mine", "lm"))), "x: lm -> mine/lm (class)")
  expect_equal(found(5, NULL), "x: numeric -> NULL (class)")
  expect_equal(found(list(a = NA), list(a = NULL)), "x$a: logical -> NULL (class)")
  # a number that became a string saying the same number changed its class only
  expect_equal(found(1.5, "1.5"), "x: numeric -> character (class)")
  expect_setequal(found(1, "high"), c("x: 1 -> high (text)", "x: numeric -> character (class)"))
  expect_setequal(found(Inf, "5"), c("x: Inf -> 5 (text)", "x: numeric -> character (class)"))
  # as many texts are compared one by one, by their places
  mine <- function(x) structure(x, class = "mine")
  expect_equal(found("a", mine("b")), c("x: a -> b (text)", "x: character -> mine (class)"))
  expect_equal(found(c("a", "b"), mine(c("b", "a"))),
               c("x[1]: a -> b (text)", "x[2]: b -> a (text)", "x: character -> mine (class)"))
  expect_equal(found(1:3, c(1, 2, 3)), character())
  expect_equal(found(NA, 2), "x: NA -> 2 (NA)")  # one difference: no class changed
})

test_that("changed names are a difference, their order is not", {
  expect_equal(found(c(a = 1, b = 2), c(a = 1, c = 2)), "x: b -> c (names)")
  expect_equal(found(c(a = 1, b = 2), c(1, 2)), "x: a, b -> no names (names)")
  df <- data.frame(id = c("a", "b"), v = 1:2)
  expect_equal(found(df, transform(df, id = c("a", "c"))), "x: b -> c (names)")
  expect_equal(found(c(a = 1, b = 2), c(b = 2, a = 1)), character())
  expect_equal(found(df, df[2:1, ]), character())
  many <- stats::setNames(1:8, letters[1:8])
  other <- stats::setNames(1:8, LETTERS[1:8])
  expect_equal(found(many, other), "x: a, b, c, d, e and 3 more -> A, B, C, D, E and 3 more (names)")
  # a rule for them needs them all, which the rows of the report do not have
  r <- compare_values(many, other)
  expect_equal(r$diffs$lines, "- a, b, c, d, e, f, g, h\n+ A, B, C, D, E, F, G, H")
  expect_equal(lengths(r$values$shape_changed), 4L)
  # in the same order in every session, whatever way it sorts letters
  expect_equal(found(c(b = 1, C = 2, a = 3), c(y = 1, Z = 2, x = 3)), "x: C, a, b -> Z, x, y (names)")
  # also where a size or a class has changed with them, unless the elements have rows of their own
  lines <- function(...) compare_values(...)$diffs$lines
  expect_equal(lines(c(a = 1, b = 2), c(b = 2)), "- length 2\n+ length 1\n- a\n+ no such names")
  expect_equal(lines(c(a = 1, b = 2), c(b = 2, d = 3, e = 1)), "- length 2\n+ length 3\n- a\n+ d, e")
  s3 <- function(names, class) structure(stats::setNames(1:2, names), class = class)
  expect_equal(lines(s3(c("a", "b"), "old"), s3(c("a", "c"), "new")), "- old\n+ new\n- b\n+ c")
  expect_equal(lines(s3(c("a", "b"), "old"), s3(c("a", "b"), "new")), "- old\n+ new")
  expect_equal(lines(list(a = 1, b = 2), structure(list(a = 1), class = "new")), c("- list\n+ new", NA))
  # which do not say how many there are now if those have no names
  expect_equal(lines(list(a = 1, b = 2), list(1, 2)), c("- a, b\n+ no names", NA, NA))
  expect_equal(lines(list(a = 1, b = 2), c(1, 2)), c("- list\n+ numeric\n- a, b\n+ no names", NA, NA))
  expect_equal(lines(list(a = 1), list()), c("- length 1\n+ length 0\n- a\n+ no names", NA))
  expect_equal(lines(list(), list(a = 1)), NA_character_)
  # nor are the names of a list those of a vector's elements
  expect_equal(lines(list(a = 1, b = 2), c(a = 1)), c("- list\n+ numeric\n- b\n+ no such names",
                                                      "- length 2\n+ length 1\n- b\n+ no such names", NA, NA))
  # names that one version has not recorded, for a size cap or a skipped class, are not said to be gone or new
  named <- function(n) stats::setNames(seq_len(n), paste0("k", seq_len(n)))
  expect_equal(lines(named(201), named(3)), "- length 201\n+ length 3")
  expect_equal(lines(named(3), named(201)), "- length 3\n+ length 201")
  rows <- function(n) data.frame(v = seq_len(n), row.names = paste0("r", seq_len(n)))
  expect_equal(lines(rows(201), rows(3)), "- 201 rows\n+ 3 rows")
  cells <- function(n) matrix(1, n, 2L, dimnames = list(paste0("r", seq_len(n)), c("a", "b")))
  expect_equal(lines(cells(201), cells(3)), "- 201 x 2\n+ 3 x 2")
  # nor is a size that has no other to be compared with, which stands beside the class
  expect_equal(lines(s3(c("a", "b"), "lm"), s3(c("a", "b"), "new")), "- lm\n+ new\n+ length 2")
  expect_equal(lines(list(a = NULL), list(a = c("p", "q"))), "- NULL\n+ character\n+ length 2")
  expect_equal(lines(c(1, 2), matrix(1:4, 2L)), "- numeric\n+ matrix/array\n- length 2\n+ 2 x 2")
})

test_that("the defaults of a function are recorded, also of an argument without one", {
  fit <- function(f) list(defaults = formals(f), n = 2)
  one <- fit(function(x, tol = 1) NULL)
  expect_equal(runner$struct_paths(one, "x", character()), c("x$defaults", "x$defaults$x", "x$defaults$tol", "x$n"))
  expect_equal(found(one, fit(function(x, tol = 3) NULL)), "x$defaults$tol: 1 -> 3 (NA)")
})

test_that("names and elements are read as the class of an object gives them", {
  # more names than elements, and no element by its place
  registerS3method("names", "ud_groups", function(x) c("a", "b", "more"))
  registerS3method("length", "ud_groups", function(x) 1L)
  registerS3method("[[", "ud_groups", function(x, i) if (i %in% c("a", "b")) unclass(x)[[i]] else stop("no such group"))
  groups <- structure(list(a = 1, b = list(n = 2)), class = "ud_groups")
  expect_equal(runner$struct_paths(groups, "x", character()), c("x$a", "x$b", "x$b$n", "x$more"))
  # columns without a name, or with that of an argument of paste()
  df <- data.frame(c("a", "a", "b"), c("c", "d", "d"), v = 1:3)
  names(df) <- c("", "collapse", "v")
  expect_equal(runner$row_keys(df), c("a|c", "a|d", "b|d"))
  other <- df
  other$v[3L] <- 5L
  expect_equal(found(df, other), "x$v[b|d]: 3 -> 5 (NA)")
  # a column named NA, as a cross table that counts missing values has, also of a table that is only shown
  cross <- function(n) as.data.frame.matrix(matrix(c(1, 2, 3, n), 2L, dimnames = list(NULL, c("a", NA))))
  expect_equal(found(cross(4), cross(4), name = ""), character())
  expect_equal(found(cross(4), cross(5), name = ""), "NA[2]: 4 -> 5 (NA)")
  expect_equal(runner$struct_paths(cross(4), "", character()), c("a", "NA"))
})

test_that("an added or removed element is labelled once, S7 properties too", {
  labels <- function(...) with(compare_values(...)$diffs, paste(kind, path))
  expect_equal(labels(list(a = 1, b = 2), list(a = 1)), "field_removed x$b")
  expect_equal(labels(list(a = 1), list(a = 1, b = list(2))), "field_added x$b")
  # a second element of a name has no label of its own, so the list's names say it
  expect_equal(labels(list(a = 1, a = 2), list(a = 1, b = 2)), c("value_moved x", "field_added x$b"))
  # nor has a column without one in a table that is shown: a rule without a path would accept any column
  unnamed <- stats::setNames(data.frame(term = c("age", "sex"), estimate = c(0.5, 0.7)), c("term", ""))
  expect_equal(labels(unnamed, unnamed["term"], name = ""), "field_removed (no name)")
  expect_equal(labels(unnamed["term"], unnamed), "field_added x$")
  # below the depth element names are read to, the list's size says it
  deep <- function(...) list(p = list(q = list(r = list(...))))
  expect_equal(labels(deep(s = 1, t = 2), deep(s = 1)), "value_moved x$p$q$r")
  # The attributes the runner reads from an S7 object: its class and its properties. S7
  # itself needs a newer R than this package, so the tests do not depend on it.
  pt <- function(...) {
    structure(list(), class = c("pt", "S7_object"), S7_class = structure(list(), properties = list(...)), ...)
  }
  expect_equal(labels(pt(a = 1, b = 2), pt(a = 1)), "field_removed x@b")
  expect_equal(labels(pt(a = 1, b = 2), pt(a = 1, b = 3)), "value_moved x@b")
})

test_that("what the clock says and how long something took are no differences", {
  now <- Sys.time()
  expect_equal(found(list(now, as.Date(now)), list(now + 0.5, Sys.Date())), character())
  expect_equal(assigned(list(Sys.time(), Sys.Date()))$values$text, c("<now>", "<today>"))
  expect_equal(found(as.difftime(1, units = "secs"), as.difftime(2, units = "secs")), character())
})

test_that("a size or class that differs between a version's two runs is not compared", {
  r <- compare_values(list(n = 1:5, k = 1), list(n = 1:3, k = 2), base_b = list(n = 1:4, k = 1))
  expect_equal(r$status, "changed")
  expect_equal(paste(r$diffs$kind, r$diffs$path), c("unstable NA", "value_moved x$k"))
  expect_equal(r$noise$base$shapes, "x$n")
  expect_match(r$diffs$detail[1], "1 object's class, size or names", fixed = TRUE)
})

test_that("runs made before shapes were recorded are still compared", {
  old <- function(value) assigned(value)[setdiff(names(assigned(value)), "shapes")]
  opts <- list(tol = 1e-4, min_time = 0.03, min_ratio = 1.2, min_timings = 5, plot_tol = 0, png = FALSE,
               plots_base = tempdir(), plots_cand = tempdir())
  r <- pkgdossier:::compare_step(old(c(1, 2)), NULL, old(c(1, 3)), NULL, opts)
  expect_equal(r$diffs$path, "x[2]")
  expect_null(r$values$shape_changed)
})

test_that("a package's own long DESCRIPTION fields are still left out", {
  rows <- data.frame(kind = "value_moved", path = "info$Imports", base = "knitr",
                     cand = pkgdossier:::long_string(), stringsAsFactors = FALSE)
  long <- list(Imports = paste(rep("knitr", 40), collapse = ", "))
  expect_true(pkgdossier:::own_metadata(rows, list(Imports = "knitr"), long))
  expect_false(pkgdossier:::own_metadata(rows, list(Imports = "knitr"), list(Imports = "callr")))
})

# End to end: two versions of a package without a NEWS file, every step only assigning
# its result, and the check the workflow template makes.
test_that("assigned results are compared in real runs, and no NEWS file passes nothing", {
  skip_if_installs()
  root <- tempfile("ud-values-")
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  make <- function(version, body) {
    src <- file.path(root, version, "udvalues")
    dir.create(file.path(src, "R"), recursive = TRUE)
    writeLines(c("Package: udvalues", paste("Version:", version), "Title: Values Fixture",
                 "Description: A package without a NEWS file.",
                 "Authors@R: person('Test', 'Fixture', role = c('aut', 'cre'), email = 'fixture@example.org')",
                 "License: MIT", "Encoding: UTF-8"), file.path(src, "DESCRIPTION"))
    writeLines("export(items, table_of, day, kind, stays, breaks)", file.path(src, "NAMESPACE"))
    writeLines(body, file.path(src, "R", "f.R"))
    local_path(src)
  }
  dir.create(root)
  scen <- file.path(root, "scenarios.R")
  writeLines(c(
    "scenario('assigned',",
    "  step('items', 'run', x <- items(), values = TRUE),",
    "  step('table', 'run', x <- table_of(), values = TRUE),",
    "  step('day', 'run', x <- day(), values = TRUE),",
    "  step('kind', 'run', x <- kind(), values = TRUE),",
    "  step('stays', 'run', x <- stays(), values = TRUE),",
    "  step('breaks', 'run', x <- breaks()))"), scen)
  # what the clock says, a temporary file and the library folder, each version's own
  stays <- c("stays <- function() list(at = Sys.time(), on = Sys.Date(), took = Sys.time() - Sys.time(), f = tempfile(),",
             "                         lib = system.file('DESCRIPTION', package = 'udvalues'))")
  d <- dossier("udvalues",
    base = make("0.1.0", c(
      "items <- function() c('a', 'b', 'c')", "table_of <- function() data.frame(v = 1:3)",
      "day <- function() as.Date('2020-01-01')", "kind <- function() structure(list(a = 1), class = 'one')",
      stays, "breaks <- function() 1")),
    candidate = make("0.2.0", c(
      "items <- function() c('a', 'B')", "table_of <- function() data.frame(v = 1:2)",
      "day <- function() as.Date('2021-01-01')", "kind <- function() structure(list(a = 1), class = 'two')",
      stays, "breaks <- function() stop('broken')")),
    scenarios = scenario_file(scen), reps = 0L, work = file.path(root, "work"))
  cmp <- run_dossier(d, html = NULL, json = file.path(root, "dossier.json"), open = FALSE, ask = FALSE, quiet = TRUE)
  got <- differences(cmp)
  expect_setequal(paste(got$step, got$kind, got$path, got$base, got$cand), c(
    "items value_moved x length 3 length 2", "items value_moved x[2] b B",
    "table value_moved x 3 rows 2 rows", "day value_moved x 2020-01-01 2021-01-01",
    "kind value_moved x one two", "breaks error_new error NA broken"))
  expect_equal(validate_json(jsonlite::fromJSON(file.path(root, "dossier.json"), simplifyVector = FALSE),
                             dossier_schema()), character())

  # no NEWS file: no bullet names anything, so nothing passes for being announced
  expect_true(all(is.na(got$no_news)))
  expect_equal(nrow(differences(cmp, no_news = TRUE)), nrow(got))
  expect_equal(nrow(differences(cmp, no_news = FALSE)), 0L)
  expect_error(check_differences(cmp, max_severity = 1, no_news = TRUE),
               "that no NEWS bullet names \\(the candidate has no NEWS file\\) are not accepted:\n  error_new assigned/breaks")
})
