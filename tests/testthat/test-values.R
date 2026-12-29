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
  # also of a column that is a matrix or a list of texts, or of a table with one row
  pairs <- function(rows, make) {
    d <- data.frame(n = rep(1, length(rows)))
    d$k <- make(rows)
    d
  }
  for (make in list(function(i) cbind(a = letters[i], b = LETTERS[i]), function(i) matrix(c(letters[i], LETTERS[i]), ncol = 2L),
                    function(i) as.list(letters[i]))) {
    expect_equal(found(pairs(2:4, make), pairs(1:4, make)), "x: 3 rows -> 4 rows (size)")
    expect_equal(found(pairs(2:4, make), pairs(1:4, make), name = ""), "(value): 3 rows -> 4 rows (size)")
    expect_equal(found(pairs(1:2, make), pairs(2, make)), "x: 2 rows -> 1 row (size)")
    replaced <- found(pairs(2:5, make), pairs(c(1:2, 9, 4:5), make))
    expect_match(replaced[1L], "^x[$]k\\[+2.*: c -> i [(]text[)]$")
    expect_equal(replaced[length(replaced)], "x: 4 rows -> 5 rows (size)")
  }
  # (`make` is the last one here, with a list)
  expect_match(compare_values(pairs(2:4, make), pairs(1:4, make))$diffs$lines, "4 rows.*\n[+] a$")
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
  # and one is not taken for what a steady text has become
  expect_equal(moved(c("a", "b", "c"), c("a", "r1", "c", "d"), cand_b = c("a", "r2", "c", "d")), "x size")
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
  # where there are as many, they are matched by their places, and a replaced one has a row
  lines <- function(...) compare_values(...)$diffs$lines
  names_only <- "x: %s -> %s (names)"
  expect_equal(found(c(u = "a", v = "b"), c("a", "c")), c("x[v]: b -> c (text)", sprintf(names_only, "u, v", "no names")))
  expect_equal(lines(c(u = "a", v = "b"), c("a", "c")), c(NA, "- u, v\n+ no names"))
  expect_equal(found(c("a", "b"), c(u = "a", v = "c")), c("x[2]: b -> c (text)", sprintf(names_only, "no names", "u, v")))
  expect_equal(found(c(u = "a", u = "b"), c("a", "c")),
               c("x[u]#2: b -> c (text)", sprintf(names_only, "u, u#2", "no names")))
  same <- data.frame(term = c("age", "sex"), sig = "yes")
  expect_equal(found(same, transform(same, term = "age")),
               c("x$term[sex]: sex -> age (text)", sprintf(names_only, "age, sex", "1, 2")))
  expect_equal(found(transform(same, term = "age"), same),
               c("x$term[2]: age -> sex (text)", sprintf(names_only, "1, 2", "age, sex")))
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
  # (a path counts as it is recorded, without the folder that differs between versions or runs)
  folder <- strrep("long", 25L)
  long <- function(name) file.path(tempdir(), folder, name)
  expect_equal(found(long("a.csv"), long("b.csv")), sprintf("x: <tempdir>/%1$s/a.csv -> <tempdir>/%1$s/b.csv (text)", folder))
  # months and quarters of zoo and clock times of data.table, of which one is not far from the next as a number
  month <- function(v) structure(2020 + v / 12, class = "yearmon")
  expect_equal(found(month(c(0, 11, NA)), month(c(1, 12, NA))),
               c("x[1]: 2020-01 -> 2020-02 (text)", "x[2]: 2020-12 -> 2021-01 (text)"))
  expect_equal(found(month(NA), month(0)), "x: NA -> 2020-01 (text)")
  expect_equal(found(month(c(0, 1)), month(c(0, 0, 1))), "x: length 2 -> length 3 (size)")
  quarter <- function(v) structure(2020 + v / 4, class = "yearqtr")
  expect_equal(found(quarter(0), quarter(3)), "x: 2020 Q1 -> 2020 Q4 (text)")
  clock <- function(s) structure(36000L + s, class = "ITime")
  expect_equal(found(clock(0L), clock(61L)), "x: 10:00:00 -> 10:01:01 (text)")
  # a class of strings that does not make text of them
  registerS3method("as.character", "ud_code", function(x, ...) stop("no conversion"))
  code <- function(s) structure(c("a", s), class = "ud_code")
  expect_equal(found(code("b"), code("c")), "x[2]: b -> c (text)")
  coded <- function(s) {
    d <- data.frame(n = c(1, 1))
    d$k <- code(s)
    d
  }
  expect_equal(found(coded("b"), coded("c")), "x: b -> c (names)")
  # the runner and the comparison use the same words for a long string
  expect_equal(pkgdossier:::long_string(), runner$long_string())
})

test_that("a column with several values in each row is compared value by value", {
  df <- data.frame(id = c("a", "b"))
  moved <- function(from, to, ...) {
    table <- function(k) {
      df$k <- k
      df
    }
    found(table(from), table(to), ...)
  }
  # a matrix, with and without names, as aggregate() makes one
  m <- cbind(mean = c(1, 2), sd = c(3, 4))
  expect_equal(moved(m, m), character())
  expect_equal(moved(m, replace(m, 4L, 5)), "x$k[b,sd]: 4 -> 5 (NA)")
  expect_equal(moved(unname(m), unname(replace(m, 2L, 5))), "x$k[b,1]: 2 -> 5 (NA)")
  expect_equal(moved(m, replace(m, 3L, 5), name = ""), "k[a,sd]: 3 -> 5 (NA)")
  expect_equal(moved(matrix(c("p", "q", "r", "s"), 2L), matrix(c("p", "q", "r", "z"), 2L)), "x$k[b,2]: s -> z (text)")
  expect_equal(moved(matrix(1:2), matrix(c(1, 5))), "x$k[b]: 2 -> 5 (NA)")  # as scale() makes one
  expect_equal(moved(m, cbind(m, n = 1)), "x$k: 2 columns -> 3 columns (size)")
  expect_equal(moved(m, stats::setNames(m, NULL)[, 1L]), "x$k: matrix/array -> numeric (class)")
  expect_equal(moved(m, cbind(mean = c(1, 2), se = c(3, 4))), "x$k: [,sd] -> [,se] (names)")
  # a list
  expect_equal(moved(list(c(1, 2), "u"), list(c(1, 3), "v")), c("x$k[[a]][2]: 2 -> 3 (NA)", "x$k[[b]]: u -> v (text)"))
  expect_equal(moved(list(1, 2:3), list(1, 2:4)), "x$k[[b]]: length 2 -> length 3 (size)")
  expect_equal(moved(list(1, df), list(1, data.frame(id = c("a", "c")))), "x$k[[b]]: b -> c (names)")
  # a table, which has the rows of the one it is in
  nested <- function(v, w) {
    d <- data.frame(v = c(1, v))
    d$n <- data.frame(w = c("p", w))
    d
  }
  expect_equal(moved(nested(2, "q"), nested(5, "z")), c("x$k$v[b]: 2 -> 5 (NA)", "x$k$n$w[b]: q -> z (text)"))
  # a survival time, a time that is stored as a list, and a record of vctrs
  survival <- function(status) structure(cbind(time = c(5, 6), status = c(1, status)), class = "Surv", type = "right")
  expect_equal(moved(survival(0), survival(1)), "x$k[b,status]: 0 -> 1 (NA)")
  expect_equal(found(survival(0), survival(1)), "x[2,status]: 0 -> 1 (NA)")
  at <- function(h) as.POSIXlt(paste("2020-01-01", c("10:00:00", h)), tz = "UTC")
  expect_equal(moved(at("11:00:00"), at("12:00:00")), "x$k[b]: 2020-01-01 11:00:00 UTC -> 2020-01-01 12:00:00 UTC (text)")
  range <- function(to) structure(list(from = c(1, 2), to = c(3, to)), class = c("ud_range", "vctrs_rcrd", "vctrs_vctr"))
  expect_equal(moved(range(4), range(5)), "x$k$to[b]: 4 -> 5 (NA)")
  expect_equal(found(range(4), range(5)), "x$to[2]: 4 -> 5 (NA)")
  # also one whose first field is a table, or that is of another package or class, stored as a list of its fields
  first <- function(to) structure(list(d = data.frame(v = 1:2), to = c(3, to)), class = c("ud_range", "vctrs_rcrd", "vctrs_vctr"))
  expect_equal(found(first(4), first(5)), "x$to[2]: 4 -> 5 (NA)")
  registerS3method("length", "ud_fields", function(x) length(unclass(x)[[1L]]))
  registerS3method("[", "ud_fields", function(x, i, ...) structure(lapply(unclass(x), `[`, i), class = class(x)))
  for (class in list("ud_fields", c("ud_fields", "wk_rcrd"))) {
    point <- function(y, rows = 1:2) {
      d <- structure(list(id = c("a", "b")[rows]), class = "data.frame", row.names = seq_along(rows))
      d$k <- structure(list(x = c(1, 2)[rows], y = c(3, y)[rows]), class = class)
      d
    }
    expect_equal(found(point(4), point(5)), "x$k$y[b]: 4 -> 5 (NA)")
    expect_equal(found(point(4), point(4, 2:1)), character())
  }
  # (one field in a table of two rows is no list of the rows)
  field <- function(v) structure(list(v = c(1, v)), class = "ud_fields")
  expect_equal(moved(field(2), field(5)), "x$k$v[b]: 2 -> 5 (NA)")
  expect_equal(assigned(structure(list(x = 1:2, y = 3:4), class = "wk_rcrd"))$shapes$size[1L], "2 rows")
  expect_equal(moved(array(1:8, c(2, 2, 2)), array(c(1:7, 9), c(2, 2, 2))), "x$k[b,4]: 8 -> 9 (NA)")
  # a matrix of dates holds text, one of time differences is not compared
  of_class <- function(v, class) structure(matrix(v, 2L), class = class)
  expect_equal(moved(of_class(0:3, "Date"), of_class(c(0:2, 4), "Date")), "x$k[b,2]: 1970-01-04 -> 1970-01-05 (text)")
  expect_equal(found(of_class(0:3, "Date"), of_class(c(0:2, 4), "Date")), "x[2,2]: 1970-01-04 -> 1970-01-05 (text)")
  expect_equal(moved(of_class(0:3, "difftime"), of_class(c(0:2, 4), "difftime")), character())
  # nor is the time zone lost that the times of one are in
  at <- function(s) structure(matrix(c(0, 60, 120, s), 2L), class = c("POSIXct", "POSIXt"), tzone = "UTC")
  local <- withr::with_timezone("Asia/Tokyo", found(at(180), at(240)))
  expect_equal(local, "x[2,2]: 1970-01-01 00:03:00 UTC -> 1970-01-01 00:04:00 UTC (text)")
  # an attribute that is called much like the dimensions, of a vector that is longer now
  expect_equal(found(structure(1:6, dimension = 2:3), structure(1:7, dimension = 2:3)), "x: length 6 -> length 7 (size)")
  # an attribute that is not the dimensions, though its name starts like them
  expect_equal(moved(structure(1:2, dims = "a"), structure(c(1, 5), dims = "a")), "x$k[b]: 2 -> 5 (NA)")
  expect_equal(found(structure(1:6, dims = c(3, 2)), structure(c(1:5, 9), dims = c(3, 2))), "x[6]: 6 -> 9 (NA)")
  # the column that names the rows can be behind another
  behind <- function(v) data.frame(estimate = c(v, 2), term = c("age", "sex"))
  expect_equal(found(behind(1), behind(5)), "x$estimate[age]: 1 -> 5 (NA)")
  # beside which the rows are still known by their names, and the other columns compared
  other <- transform(df, v = 1:2)
  other$k <- m
  expect_equal(found(other, transform(other, v = c(1, 3))), "x$v[b]: 2 -> 3 (NA)")
  # one that says the same as the column that names the rows, in one version only
  expect_equal(moved(c("a", "b"), c("a", "B")), "x$k[b]: b -> B (text)")
  # a matrix of texts names no rows, nor do columns without names keep theirs from being read
  texts <- function(v) {
    d <- data.frame(v = v)
    d$k <- cbind(c("p", "q"), c("r", "s"))
    d
  }
  expect_equal(found(texts(c(1, 2)), texts(c(1, 5))), "x$v[2]: 2 -> 5 (NA)")
  expect_equal(found(unname(data.frame(1:2, 3:4)), unname(data.frame(1:2, c(3, 9)))), "x$(no name)[2]#2: 4 -> 9 (NA)")
  # a real one
  means <- function(d) stats::aggregate(mpg ~ cyl, d, function(v) c(mean = mean(v), n = length(v)))
  expect_equal(found(means(mtcars), means(mtcars[-1, ])), c("x$mpg[2,mean]: 19.74286 -> 19.53333 (NA)", "x$mpg[2,n]: 7 -> 6 (NA)"))
})

test_that("a column of an S4 or S7 class is compared row by row, too", {
  where <- new.env()
  setClass("UdSpan", contains = "numeric", representation(start = "numeric", unit = "character"), where = where)
  setClass("UdDays", contains = "numeric", where = where)
  setClass("UdRows", representation(m = "matrix"), where = where)
  on.exit(for (class in c("UdSpan", "UdDays", "UdRows")) removeClass(class, where = where))
  # (made as data.frame() makes them with the methods that such classes have)
  table <- function(k, id = c("a", "b")) structure(list(id = id, k = k), class = "data.frame", row.names = seq_along(id))
  span <- function(v, start = c(1, 2), unit = "days") new("UdSpan", v, start = start, unit = unit)
  expect_equal(found(table(span(c(1, 2))), table(span(c(1, 5)))), "x$k@.Data[b]: 2 -> 5 (NA)")
  expect_equal(found(table(span(c(1, 2))), table(span(c(1, 2), c(1, 6)))), "x$k@start[b]: 2 -> 6 (NA)")
  # what has not a value for each row, and the class itself, are told once
  expect_equal(found(table(span(c(1, 2))), table(span(c(1, 2), unit = "weeks"))), "x$k@unit: days -> weeks (text)")
  expect_equal(found(table(span(c(1, 2))), table(new("UdDays", c(1, 2))))[[1L]], "x$k: UdSpan -> UdDays (class)")
  # a slot that is a matrix with a row for each row of the table
  registerS3method("length", "UdRows", function(x) nrow(x@m))
  wide <- function(rows, last = 4) new("UdRows", m = matrix(c(1, 2, 3, last), 2L)[rows, ])
  expect_equal(found(table(wide(1:2)), table(wide(2:1), c("b", "a"))), character())
  expect_equal(found(table(wide(1:2)), table(wide(1:2, 9))), "x$k@m[b,2]: 4 -> 9 (NA)")
  # rows in another order, one more, one put in where no column names them, and none at all
  expect_equal(found(table(span(c(1, 2))), table(span(c(2, 1), c(2, 1)), c("b", "a"))), character())
  expect_equal(found(table(span(c(1, 2))), table(span(c(3, 1, 2), c(0, 1, 2)), c("n", "a", "b"))), "x: 2 rows -> 3 rows (size)")
  expect_equal(found(table(span(c(1, 2))), table(span(numeric(), numeric()), character())), "x: 2 rows -> 0 rows (size)")
  # also where nothing else of the table is read any more
  deep <- function(d) list(p = list(q = list(d = d)))
  at_depth <- function(value) runner$flatten_values(value, "x", 3L, walk_settings)
  expect_true("x$p$q$d$k@start[b]" %in% at_depth(deep(table(span(c(1, 2)))))$values$path)
  expect_equal(at_depth(deep(table(span(c(1, 2)))))$capped, character())
  gone <- compare_values(list(table(span(c(1, 2)))), list(table(1:2)["id"]))$diffs
  expect_equal(paste(gone$kind, gone$path), "field_removed x[[1]]$k")

  # S7: the data of a class that extends another, beside its properties. (The attributes that such an object
  # has; S7 itself needs a newer R than this package, so the tests do not depend on it.)
  base <- structure(list(), class = "S7_base_class")
  s7 <- function(x, ..., parent = base, class = "double") {
    of <- structure(list(), class = c("S7_class", "S7_object"), parent = parent, properties = list(...))
    attributes(x) <- c(attributes(x)[setdiff(names(attributes(x)), "class")],
                       list(class = c("ud_money", class, "S7_object"), S7_class = of), list(...))
    x
  }
  expect_equal(found(s7(c(1, 2), cur = "EUR"), s7(c(1, 5), cur = "EUR")), "x@.data[2]: 2 -> 5 (NA)")
  expect_equal(found(s7(c(1, 2), cur = "EUR"), s7(c(1, 2), cur = "USD")), "x@cur: EUR -> USD (text)")
  expect_equal(found(table(s7(c(1, 2), cur = "EUR")), table(s7(c(5, 1), cur = "EUR"), c("b", "a"))), "x$k@.data[b]: 2 -> 5 (NA)")
  expect_equal(found(s7(list(a = 1, b = 2)), s7(list(a = 1, b = 5))), "x@.data$b: 2 -> 5 (NA)")
  s3 <- function(class) structure(list(class = class), class = "S7_S3_class")
  frame <- function(v) s7(data.frame(id = c("a", "b"), v = v), note = 1, parent = s3("data.frame"), class = "data.frame")
  expect_equal(found(frame(c(1, 2)), frame(c(1, 5))), "x@.data$v[b]: 2 -> 5 (NA)")
  level <- function(l) s7(factor(c("u", l)), parent = s3("factor"), class = "factor")
  expect_equal(found(level("v"), level("w")), "x@.data[2]: v -> w (text)")
  # (one that extends another S7 class has the parent of that)
  child <- s7(factor("u"), parent = attr(level("v"), "S7_class"), class = c("ud_level", "factor"))
  expect_equal(assigned(child)$values$text, "u")
  # an object of a class with nothing but properties has no more, as one that extends a function
  expect_equal(names(runner$parts_of(s7(mean, a = 1, class = "function"))), "a")
  limited <- function(v) s7(mean, limit = v, class = "function")
  expect_equal(found(limited(10), limited(20)), "x@limit: 10 -> 20 (NA)")
  # but the class itself, which is a function as well, is compared by its class only
  expect_equal(assigned(structure(mean, class = c("S7_class", "S7_object"), properties = list(a = 1)))$shapes$path, "x")
  # a property that is NULL is one, but not one that is computed and has no value
  expect_equal(found(s7(1, se = NULL), s7(1, se = 0.5)), "x@se: NULL -> numeric (class)")
  expect_equal(found(s7(1, se = 0.5), s7(1, se = NULL)), "x@se: numeric -> NULL (class)")
  computed <- s7(1, half = NULL)
  attr(attr(computed, "S7_class"), "properties")$half <- list(name = "half", getter = function(self) 2)
  expect_equal(assigned(computed)$shapes$path, c("x", "x@.data"))
  # one that is gone, and one that is a matrix with a row for each row; none of a table with too many rows
  expect_equal(found(table(s7(c(1, 2), cur = "EUR", note = 1)), table(s7(c(1, 2), cur = "EUR"))), "x$k: note -> no such names (names)")
  expect_equal(found(table(s7(c(1, 2), m = matrix(1:4, 2L))), table(s7(c(1, 2), m = matrix(c(1:3, 9), 2L)))), "x$k@m[b,2]: 4 -> 9 (NA)")
  expect_equal(assigned(table(s7(as.numeric(1:201)), as.character(1:201)))$capped, "x: data frame with 201 rows (cap 200)")
  gone <- compare_values(list(table(s7(c(1, 2)))), list(table(1:2)["id"]))$diffs
  expect_equal(paste(gone$kind, gone$path), "field_removed x[[1]]$k")
})

test_that("an object is read as it is stored, whatever the methods of its class give", {
  expect_equal(found(utils::person("Ada", "Lee"), utils::person("Ada", "Low")), "x[[1]]$family: Lee -> Low (text)")
  registerS3method("names", "ud_square", function(x) c("p", "q"))
  registerS3method("dim", "ud_square", function(x) c(3L, 3L))
  registerS3method("as.double", "ud_strict", function(x, ...) stop("no conversion"))
  for (class in c("ud_square", "ud_strict")) {
    expect_equal(found(structure(c(1, 2, 3), class = class), structure(c(1, 5, 3), class = class)), "x[2]: 2 -> 5 (NA)")
  }
  expect_equal(assigned(structure(c(1, 2, 3), class = "ud_square"))$shapes$size, "length 3")
  # but how large it is says its class, as of a list of the neighbours that each row has among the columns
  registerS3method("dim", "ud_sparse", function(x) c(length(x), attr(x, "n")))
  sparse <- function(n) structure(list(1, 2), n = n, class = "ud_sparse")
  expect_equal(found(sparse(50), sparse(51)), "x: 2 x 50 -> 2 x 51 (size)")
  registerS3method("length", "ud_strict", function(x) stop("no length"))
  expect_equal(assigned(structure(list(1, 2), class = "ud_strict"))$shapes$size[1L], "length 2")
  # the definition of a class has slots of its own, not those that its objects have
  where <- new.env()
  setClass("UdPoint", representation(x = "numeric"), where = where)
  on.exit(removeClass("UdPoint", where = where))
  definition <- getClass("UdPoint", where = where)
  expect_true(all(c("x@className", "x@virtual") %in% assigned(definition)$struct))
  expect_equal(found(definition, definition), character())
})

test_that("what an S4 object extends is compared by the names in it", {
  where <- new.env()
  setClass("UdFrame", contains = "data.frame", representation(note = "character"), where = where)
  setClass("UdList", contains = "list", where = where)
  setClass("UdNumbers", contains = "numeric", where = where)
  setClass("UdOld", representation(coef = "numeric"), where = where)
  on.exit(for (class in c("UdFrame", "UdList", "UdNumbers", "UdOld")) removeClass(class, where = where))
  frame <- function(rows, depth = c(10, 20, 30)) {
    d <- data.frame(depth = depth, site = c("u", "v", "u"), row.names = c("s1", "s2", "s3"))
    new("UdFrame", d[rows, ], note = "n")
  }
  expect_equal(found(frame(1:3), frame(3:1)), character())
  expect_equal(found(frame(1:3), frame(1:3, c(10, 25, 30))), "x@.Data$depth[s2]: 20 -> 25 (NA)")
  expect_equal(found(frame(2:3), frame(1:3)), "x@.Data: 2 rows -> 3 rows (size)")
  expect_equal(assigned(frame(1:3))$shapes$path, c("x", "x@.Data", "x@.Data$depth", "x@.Data$site", "x@note"))
  for (class in c("UdList", "UdNumbers")) {
    held <- function(...) new(class, if (class == "UdList") list(...) else c(...))
    sep <- if (class == "UdList") "$beta" else "[beta]"
    expect_equal(found(held(alpha = 1, beta = 2), held(beta = 3, alpha = 1)), sprintf("x@.Data%s: 2 -> 3 (NA)", sep))
    expect_equal(found(held(alpha = 1, beta = 2), held(alpha = 1, gamma = 2)), "x@.Data: beta -> gamma (names)")
    expect_equal(assigned(held(1, 2))$shapes$path[1:2], c("x", "x@.Data"))
  }
  # where that is a class of S3 there is no such slot, and a function can have others beside it
  setOldClass("ud_fit", where = where)
  setClass("UdDay", contains = "Date", representation(note = "character"), where = where)
  setClass("UdFit", contains = "ud_fit", representation(note = "character"), where = where)
  setClass("UdKernel", contains = "function", representation(par = "list"), where = where)
  on.exit(for (class in c("UdDay", "UdFit", "UdKernel", "ud_fit")) removeClass(class, where = where), add = TRUE)
  day <- function(d) new("UdDay", as.Date(d), note = "n")
  expect_equal(found(day("2020-01-01"), day("2021-01-01")), "x@.Data: 2020-01-01 -> 2021-01-01 (text)")
  fit <- function(a) new("UdFit", structure(list(coef = c(a = a)), class = "ud_fit"), note = "n")
  expect_equal(found(fit(1), fit(5)), "x@.Data$coef[a]: 1 -> 5 (NA)")
  kernel <- function(sigma) new("UdKernel", mean, par = list(sigma = sigma))
  expect_equal(found(kernel(0.1), kernel(0.2)), "x@par$sigma: 0.1 -> 0.2 (NA)")
  # those that generics and what makes objects have are not looked into
  expect_equal(assigned(getGeneric("show"))$shapes$path, "x")
  expect_equal(assigned(setClass("UdDay", contains = "Date", representation(note = "character"), where = where))$shapes$path, "x")
  # an object from a file can lack a slot that its class has got since
  old <- new("UdOld", coef = c(1, 2))
  setClass("UdOld", representation(coef = "numeric", se = "numeric"), where = where)
  expect_equal(assigned(old)$shapes$path, c("x", "x@coef"))
  expect_equal(assigned(new("UdOld", coef = 1, se = 2))$shapes$path, c("x", "x@coef", "x@se"))
})

test_that("a matrix whose class counts its rows, as a survival object does, is compared up to `max_cells` of them", {
  registerS3method("length", "pkgdossier_times", function(x) nrow(x))
  walked <- function(n) {
    x <- structure(cbind(time = seq_len(n), status = 1), class = "pkgdossier_times")
    runner$flatten_values(x, "x", 6L, walk_settings)
  }
  expect_equal(walked(2)$values$path, c("x[1,time]", "x[1,status]", "x[2,time]", "x[2,status]"))
  expect_equal(nrow(walked(400)$values), 800L)
  expect_equal(walked(401)$capped, "x: 401 x 2 matrix (cap 400 cells)")
})

test_that("numbers of any class and package versions are compared", {
  # (a class can say that its numbers are none, as `yearmon` of zoo does)
  registerS3method("is.numeric", "ud_month", function(x) FALSE)
  month <- function(v) structure(v, class = "ud_month")
  expect_equal(found(month(c(1, 2)), month(c(1, 3))), "x[2]: 2 -> 3 (NA)")
  expect_equal(found(numeric_version("1.2.3"), numeric_version("1.3")), "x: 1.2.3 -> 1.3 (version)")
  expect_equal(found(list(v = package_version(c("1.0", "2.0"))), list(v = package_version(c("1.0", "2.1")))),
               "x$v[2]: 2.0 -> 2.1 (version)")
  expect_equal(found(package_version("1.0"), package_version("1.1"), name = ""), "(value): 1.0 -> 1.1 (version)")
  # the package's own is no difference, wherever it is
  rows <- data.frame(kind = "value_moved", path = c("(value)", "x$v", "x$k"), base = "0.1.0",
                     cand = c("0.2.0", "0.2.0", "0.3.0"), detail = "version", stringsAsFactors = FALSE)
  own <- function(rows) pkgdossier:::own_metadata(rows, list(Version = "0.1.0"), list(Version = "0.2.0"))
  expect_equal(own(rows), c(TRUE, TRUE, FALSE))
  expect_false(any(own(transform(rows, detail = "text"))))
  # nor is a field of its DESCRIPTION, also where that is the only value the step shows
  field <- data.frame(kind = "value_moved", path = c("x$Version", "Version", "#2$Version", "Versions", NA), base = "0.1.0",
                      cand = "0.2.0", detail = "text", stringsAsFactors = FALSE)
  expect_equal(own(field), c(TRUE, TRUE, TRUE, FALSE, FALSE))
  # one that only one version has is a field if it holds what is in that version's DESCRIPTION
  desc <- list(Version = "1.0", Type = "Package", Date = "2020-01-01", Imports = paste(rep("knitr", 40), collapse = ", "))
  lone <- function(x, name = "x") {
    runs <- list(assigned(x, name), assigned(x[setdiff(names(x), names(desc)[-1L])], name))
    opts <- list(tol = 1e-4, min_time = 0.03, png = FALSE)
    left_out <- function(runs, desc_base, desc_cand) {
      d <- pkgdossier:::compare_step(runs[[1L]], NULL, runs[[2L]], NULL, opts)$diffs
      pkgdossier:::own_metadata(d, desc_base, desc_cand, runs)
    }
    c(left_out(runs, desc, desc["Version"]), left_out(rev(runs), desc["Version"], desc))
  }
  for (name in c("x", "")) {
    expect_equal(lone(c(desc, n = "1"), name), rep(TRUE, 6L))
    expect_equal(lone(list(Type = "III", n = "1"), name), c(FALSE, FALSE))
    expect_false(any(lone(data.frame(Date = c("2020-01-01", "2020-01-02"), n = 1:2), name)))
  }
  # (DESCRIPTION can have it with a dash)
  rows <- transform(rows, base = "3.5.7", cand = c("1.2.3", "3.5.8", "4.0"))
  own <- function(rows, to) pkgdossier:::own_metadata(rows, list(Version = "3.5-7"), list(Version = to))
  expect_equal(own(rows, "1.02-3"), c(TRUE, FALSE, FALSE))
  expect_equal(own(rows, "3.5-8"), c(FALSE, TRUE, FALSE))
  expect_equal(own(rows, NULL), c(FALSE, FALSE, FALSE))
})

test_that("a column that is gone or new is reported wherever its table is", {
  labels <- function(...) with(compare_values(...)$diffs, paste(kind, path))
  df <- data.frame(id = c("a", "b"), v = 1:2)
  expect_equal(labels(df, df["id"]), "field_removed x$v")
  expect_equal(labels(list(df), list(df["id"])), "field_removed x[[1]]$v")
  expect_equal(labels(list(1, df["id"]), list(1, df), name = ""), "field_added [[2]]$v")
  deep <- function(d) list(p = list(q = list(r = list(s = d))))
  expect_equal(labels(deep(df), deep(df["id"])), "field_removed x$p$q$r$s$v")
  # in a column that is a table
  within <- function(d) {
    df$d <- d
    df
  }
  expect_equal(labels(within(df), within(df["id"])), "field_removed x$d$v")
  expect_equal(labels(within(df["id"]), within(df), name = ""), "field_added d$v")
  # the column itself, a table or of a class that is skipped, is told, and nothing of what was in it
  expect_equal(labels(list(within(df)), list(df)), "field_removed x[[1]]$d")
  expect_equal(labels(list(within(I(structure(df, class = c("data.table", "data.frame"))))), list(df)), "field_removed x[[1]]$d")
  # of a table that is gone itself, the size says it
  expect_equal(labels(list(df), list()), "value_moved x")
  expect_equal(labels(list(df, df), list(df)), "value_moved x")
  # of two columns of one name, or without any, the second
  twice <- function(name) stats::setNames(df[c(1L, 2L, 2L)], c("id", name, name))
  expect_equal(labels(twice("v"), twice("v")[1:2]), "field_removed x$v#2")
  expect_equal(labels(twice(""), twice("")[1:2]), "field_removed x$(no name)#2")
  expect_equal(labels(twice(""), twice("")[1:2], name = ""), "field_removed (no name)#2")
  # not one that not every run of a version has
  r <- compare_values(list(df, 1), list(df, 2), base_b = list(df["id"], 1))
  expect_equal(paste(r$diffs$kind, r$diffs$path), c("unstable NA", "value_moved x[[2]]"))
  r <- compare_values(list(df["id"], 1), list(df, 1), base_b = list(df, 1))
  expect_equal(r$diffs$kind, "unstable")
  # as in a list with names, where the table is no table any more, or has too many rows to be compared
  for (x in list(list(df), list(k = df))) {
    expect_equal(sub(".*[]k]", "", labels(x, replace(x, 1L, 1))), c("", "$id", "$v"))
  }
  large <- data.frame(id = 1:300, v = 1)
  expect_equal(labels(list(large), list(large["id"])), "field_removed x[[1]]$v")
  # where a step has several objects, its columns are those of the same table
  step <- function(x) {
    r <- list(assigned(list(z = 1, y = 2), "a"), assigned(x))
    r[[1L]]$shapes <- runner$join_shapes(lapply(r, `[[`, "shapes"))
    r[[1L]]$struct <- unlist(lapply(r, `[[`, "struct"))
    r[[1L]]
  }
  opts <- list(tol = 1e-4, min_time = 0.03, min_ratio = 1.2, min_timings = 5, png = FALSE)
  several <- function(from, to) {
    d <- pkgdossier:::compare_step(step(from), NULL, step(to), NULL, opts)$diffs
    paste(d$kind, d$path)
  }
  expect_equal(several(list(df), list(df["id"])), "field_removed x[[1]]$v")
  expect_equal(several(list(df), list()), "value_moved x")
  # a run of an earlier version has not recorded which table a column is in
  old <- function(value) {
    r <- assigned(value)
    r$shapes$table <- NULL
    r
  }
  d <- pkgdossier:::compare_step(old(large), NULL, old(large["id"]), NULL, opts)$diffs
  expect_equal(paste(d$kind, d$path), "field_removed x$v")
  # the names of several are listed when changes are grouped, also of a value that is shown
  grouped <- function(...) {
    d <- compare_values(...)$diffs
    d[c("scenario", "step", "label", "news")] <- "s"
    pkgdossier:::group_differences(cbind(d, no_news = NA, accepted = FALSE))$path
  }
  expect_setequal(grouped(cbind(df, w = 1), df["id"], name = ""), c("v", "w"))
  expect_equal(grouped(list(p = cbind(df, w = 1), q = df), list(p = df["id"], q = df["id"])), c("x$p$v", "x$p$w", "x$q$v"))
})

test_that("what is in an object whose class is skipped is not said to be gone or new", {
  df <- data.frame(id = c("a", "b"), v = 1:2)
  dt <- structure(df, class = c("data.table", "data.frame"))
  fit <- structure(list(id = 1), class = "lm")
  changed <- function(path) sprintf("%s: data.frame -> data.table/data.frame (class)", path)
  expect_equal(found(df, dt), changed("x"))
  expect_equal(found(df, dt, name = ""), changed("(value)"))
  expect_equal(found(dt, df), "x: data.table/data.frame -> data.frame (class)")
  expect_equal(found(list(list(df)), list(list(dt))), changed("x[[1]][[1]]"))
  expect_equal(found(cbind(df, k = I(df)), cbind(df, k = I(dt)))[[1L]], "x$k: AsIs/data.frame -> AsIs/data.table/data.frame (class)")
  expect_equal(found(list(id = 1, k = list(n = 2)), fit), "x: list -> lm (class)")
  # nor what an environment has, which is not looked into, as the objects of R6 are
  parts <- list(coef = 1, sigma = list(n = 2))
  open <- structure(parts, class = "fit")
  closed <- structure(list2env(parts), class = c("fit", "R6"))
  expect_equal(found(open, closed), "x: fit -> fit/R6 (class)")
  expect_equal(found(list(closed), list(open)), "x[[1]]: fit/R6 -> fit (class)")
  # but what is in another one is
  labels <- function(...) with(compare_values(...)$diffs, paste(kind, path))
  expect_equal(labels(list(k = list(n = 1), kk = df), list(k = fit, kk = df["id"])), c("value_moved x$k", "field_removed x$kk$v"))
  # as is what is in one that has more than the caps allow, or is a function now
  expect_equal(labels(stats::setNames(1:300, 1:300), list(a = 1)), c("value_moved x", "value_moved x", "field_added x$a"))
  expect_equal(labels(list(f = list(a = 1)), list(f = mean)), c("value_moved x$f", "field_removed x$f$a"))
})

test_that("values that do not fit the length their class has are said not to be compared", {
  registerS3method("length", "pkgdossier_short", function(x) 1L)
  registerS3method("as.character", "pkgdossier_joined", function(x, ...) "abc")
  capped <- function(x) runner$flatten_values(x, "x", 6L, walk_settings)$capped
  expect_equal(capped(structure(1:3, class = "pkgdossier_short")), "x: 3 values in an object of length 1")
  expect_equal(capped(structure(letters[1:3], class = "pkgdossier_joined")), "x: 1 value in an object of length 3")
  # nothing is said of the types that are compared by their shape only
  for (x in list(1:3, letters, 1i, as.raw(1), as.difftime(1, units = "mins"), numeric(), NULL)) expect_length(capped(x), 0L)
})

test_that("what is nested deeper than the caps allow is said, not left out silently", {
  capped <- function(x, depth) runner$flatten_values(x, "x", depth, walk_settings)$capped
  x <- list(a = 1, b = list(c = list(d = 1, e = list(f = 1, g = 2))))
  expect_equal(capped(x, 4L), character())
  expect_equal(capped(x, 3L), "x: 2 elements nested deeper than 3 levels")
  expect_equal(capped(x["b"], 1L), "x: 1 element nested deeper than 1 level")
  # what has no values anyway is not counted
  expect_equal(capped(list(a = list(NULL, mean, lm(mpg ~ wt, mtcars))), 1L), character())
  # the columns of a table within a table are one level deeper, and so are the elements of a list in one
  df <- data.frame(id = 1:2)
  df$d <- data.frame(v = 1:2)
  df$l <- list(1, 2)
  expect_equal(capped(df, 1L), character())
  expect_equal(capped(df, 0L), "x: 3 elements nested deeper than 0 levels")
  df <- data.frame(id = 1:2)
  df$d <- data.frame(v = 1:2)
  df$d$e <- data.frame(w = 1:2)
  expect_equal(capped(df, 1L), "x: 1 element nested deeper than 1 level")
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
  # a group without a name, as a count of a column with missing values has, is a row like the others
  count <- function(g, n = 1:3) data.frame(g = g, n = n, stringsAsFactors = FALSE)
  expect_equal(found(count(c("a", "b", NA)), count(c(NA, "a", "b"), c(3, 1, 2))), character())
  expect_equal(found(count(c("a", "b", NA)), count(c(NA, "a", "b"))), sprintf("x$n[%s]: %s (NA)", c("a", "b", "<NA>"), c("1 -> 2", "2 -> 3", "3 -> 1")))
  expect_equal(found(count(c("a", "b", NA)), count(c("a", "b", "NA"))), "x: <NA> -> NA (names)")
  expect_equal(found(count(c("a", NA, NA)), count(c("a", NA, NA), c(1, 5, 3))), "x$n[2]: 2 -> 5 (NA)")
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
  expect_equal(labels(unnamed["term"], unnamed), "field_added x$(no name)")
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

test_that("rows and elements with another name are compared all the same", {
  names_of <- function(path, base, cand) sprintf("%s: %s -> %s (names)", path, base, cand)
  terms <- data.frame(term = c("(Intercept)", "x", "z"), est = c(1.5, 2, 3), p = c(0.1, 0.2, 0.3), n = 100)
  as_rows <- function(labels, est = terms$est, p = terms$p) data.frame(term = labels, est = est, p = p, n = 100)
  labels <- c("Intercept", "x", "z")
  renamed <- names_of("x", "(Intercept)", "Intercept")
  expect_equal(found(terms, as_rows(labels)), renamed)
  expect_equal(found(terms, as_rows(labels, c(9, 2, 3))), c("x$est[(Intercept)]: 1.5 -> 9 (NA)", renamed))
  expect_equal(found(terms, as_rows(labels, c(9, 2, 3))[3:1, ]), c("x$est[(Intercept)]: 1.5 -> 9 (NA)", renamed))
  # another term in its place is no other label: what every row has does not count
  expect_equal(found(terms, as_rows(c("w", "x", "z"), c(9, 2, 3), p = c(0.7, 0.2, 0.3))),
               names_of("x", "(Intercept)", "w"))
  # elements of a vector, and rows and columns of a matrix
  expect_equal(found(c(a = 1, b = 2, c = 3), c(A = 1, B = 2, C = 4)),
               c("x[c]: 3 -> 4 (NA)", names_of("x", "a, b, c", "A, B, C")))
  m <- matrix(c(1.5, 2, 3, 4, 5, 6), 3L, dimnames = list(terms$term, c("est", "se")))
  other <- m
  dimnames(other) <- list(labels, c("est", "SE"))
  other[1L, 2L] <- 7
  expect_equal(found(m, other), c("x[(Intercept),se]: 4 -> 7 (NA)",
                                  names_of("x", "[(Intercept),], [,se]", "[,SE], [Intercept,]")))
  expect_equal(found(unname(m), other)[1L], "x[1,2]: 4 -> 7 (NA)")
  expect_equal(found(m[, 2L, drop = FALSE], unname(other[, 2L, drop = FALSE]))[1L], "x[(Intercept),se]: 4 -> 7 (NA)")
  with_matrix <- function(m) {
    d <- data.frame(id = c("a", "b", "c"))
    d$m <- m
    d
  }
  expect_equal(found(with_matrix(m), with_matrix(other)), c("x$m[a,se]: 4 -> 7 (NA)", names_of("x$m", "[,se]", "[,SE]")))
  # names in one version only: by their places
  expect_equal(found(c(a = 1, b = 2), c(1, 5)), c("x[b]: 2 -> 5 (NA)", names_of("x", "a, b", "no names")))
  expect_equal(found(c(1, 2), c(a = 1, b = 5)), c("x[2]: 2 -> 5 (NA)", names_of("x", "no names", "a, b")))
  expect_equal(found(2, c(a = 5), name = ""), c("(value): 2 -> 5 (NA)", names_of("(value)", "no names", "a")))
  # row names that are numbers: by these or by their places, by which more is the same
  numbered <- function(v, rows) data.frame(v = v, row.names = rows)
  expect_equal(found(numbered(c(5, 6, 7), c(3, 7, 9)), numbered(c(5, 6, 8), 1:3))[1L], "x$v[9]: 7 -> 8 (NA)")
  expect_equal(found(numbered(c(5, 6, 7), 1:3), numbered(c(7, 5, 6), c(3, 1, 2))), character())
  # but names that are numbers, as years, are names: what moved to another one is a difference
  years <- function(v, y) stats::setNames(v, y)
  v <- c(1.5, 2.5, 3.5)
  moved <- c("x[2019]: 1.5 -> 2.5 (NA)", "x[2020]: 2.5 -> 1.5 (NA)")
  expect_equal(found(years(v, 2019:2021), years(v, c(2020, 2019, 2021))), moved)
  expect_equal(found(years(v, 1:3), years(v, 2:4))[1:2], c("x[2]: 2.5 -> 1.5 (NA)", "x[3]: 3.5 -> 2.5 (NA)"))
  for (id in list(as.character, factor)) {
    expect_equal(found(data.frame(id = id(1:3), v = v), data.frame(id = id(c(2, 1, 3)), v = v)),
                 c("x$v[1]: 1.5 -> 2.5 (NA)", "x$v[2]: 2.5 -> 1.5 (NA)"))
  }
  expect_length(found(numbered(v, c(2, 1, 3)), numbered(v, 1:3)), 2L)
  sides <- function(cols) matrix(1:4 + 0.5, 2L, dimnames = list(c("a", "b"), cols))
  expect_length(found(sides(c("4", "6")), sides(c("6", "4"))), 4L)
  # names that differ between the runs of a version are not matched
  r <- compare_values(c(a = 1, r1 = 2), c(a = 1, z = 5), c(a = 1, r2 = 2))
  expect_equal(r$diffs$kind, "unstable")
})

test_that("rows named by several columns are matched by those that both versions have", {
  d <- data.frame(group = c("a", "a", "b"), term = c("u", "v", "u"), stars = c("*", "**", ""), est = c(1.5, 2.5, 3.5))
  # (the baseline's rows are named by the stars alone, the candidate's by all three)
  expect_equal(found(d, transform(d, stars = c("*", "", ""), est = c(1.5, 9, 3.5))),
               c("x$est[a|v]: 2.5 -> 9 (NA)", "x$stars[a|v]: ** ->  (text)"))
  expect_equal(found(d[-3L], d[-3L][3:1, ]), character())
  # a column of text that only one version has
  r <- compare_values(d[-3L], transform(d[-3L], note = c("p", "q", "r"), est = c(1.5, 9, 3.5)))
  expect_equal(paste(r$diffs$kind, r$diffs$path), c("value_moved x$est[a|v]", "field_added x$note"))
  # what is in a row goes with it, at any depth
  deep <- function(stars, sd = 0.2, fit = 3) {
    d$stars <- stars
    d$m <- cbind(sd = c(0.1, sd, 0.3), mean = 4:6)
    d$fit <- list(list(k = 1), list(k = 2), list(k = fit, t = data.frame(v = 1:2)))
    d$when <- as.POSIXlt(as.Date("2020-01-01") + 0:2)
    d
  }
  expect_equal(found(deep(c("p", "q", "r")), deep(c("p", "q", ""), 0.5, 8)),
               c("x$m[a|v,sd]: 0.2 -> 0.5 (NA)", "x$fit[[b|u]]$k: 3 -> 8 (NA)", "x$stars[b|u]: r ->  (text)"))
  # by a column of labels, where the terms have changed
  labelled <- data.frame(term = c("t1", "t2"), label = c("Age", "Sex"), v = c(1.5, 2.5))
  expect_equal(found(labelled, transform(labelled, term = c("1", "2"), v = c(1.5, 9))),
               c("x$v[Sex]: 2.5 -> 9 (NA)", "x$term[Age]: t1 -> 1 (text)", "x$term[Sex]: t2 -> 2 (text)"))
  same_text <- transform(labelled, term = label)
  terms <- c("x$term[Age]: t1 -> Age (text)", "x$term[Sex]: t2 -> Sex (text)")
  expect_equal(found(labelled, same_text), terms)
  expect_equal(found(labelled, same_text, name = ""), sub("x$", "", terms, fixed = TRUE))
  expect_length(found(same_text, labelled), 2L)
  # also where the two columns had the same text
  expect_equal(found(same_text, transform(same_text, term = "Age")), "x$term[Sex]: Sex -> Age (text)")
  # by the one that names every row alike rather than by several that do not
  coded <- data.frame(id = c("a", "b", "c"), lab = c("x", "y", "z"), v = 1:3 + 0.5)
  expect_setequal(compare_values(coded, transform(coded, id = c("a", "b", "b"), v = c(1.5, 2.5, 9)))$diffs$path,
                  c("x$id[z]", "x$v[z]"))
  # and by two of them, where each names the rows of one version by itself
  one <- data.frame(term = c("a", "b", "c", "d"), lab = c("x", "y", "y", "z"), v = 1:4 + 0.5)
  two <- transform(one, term = c("a", "a", "c", "d"), lab = c("x", "y", "y2", "z"))
  r <- compare_values(one, two)
  expect_setequal(with(r$diffs, paste(path, base, cand))[-nrow(r$diffs)], c("x$term[b|y] b a", "x$lab[c|y] y y2"))
  expect_equal(c(r$values$only_base, r$values$only_cand), list())
  # not by one that only numbers the rows, by which other values would be compared
  ranked <- data.frame(term = c("a", "b", "c", "d"), rank = c("1st", "2nd", "3rd", "4th"), v = 1:4 + 0.5)
  turned <- found(ranked, transform(ranked[4:1, ], term = c("D", "c", "b", "a"), rank = ranked$rank))
  expect_equal(grep("[$]rank", turned, value = TRUE, invert = TRUE), "x: d -> D (names)")
  ties <- transform(ranked[c(2, 1, 3, 4), ], rank = ranked$rank)
  r <- compare_values(ranked, transform(ranked, term = c("a", "b", "c", "D"), v = c(9, 2:4 + 0.5)), ties)
  expect_true("x$v[a]" %in% r$diffs$path)
  # not where the columns that both have do not tell the rows apart
  twice <- data.frame(term = c("u", "u", "v"), v = c(1, 2, 3))
  expect_equal(found(twice[2:3, ], `rownames<-`(twice, NULL))[1L], "x: 2 rows -> 3 rows (size)")
})
