# The line diff fills its table by anti-diagonals and pairs its runs of changes by
# position; its rows must stay exactly those of the cell-by-cell version of 0.1.0,
# whose choices accepted-difference rules depend on (the `cand` of an output_changed
# row is the first changed line).

reference_pair_ops <- function(ops) {
  out <- list()
  k <- 1L
  while (k <= length(ops)) {
    if (ops[[k]][1] %in% c("-", "+")) {
      dels <- character()
      ins <- character()
      while (k <= length(ops) && ops[[k]][1] %in% c("-", "+")) {
        if (ops[[k]][1] == "-") dels <- c(dels, ops[[k]][2]) else ins <- c(ins, ops[[k]][3])
        k <- k + 1L
      }
      for (p in seq_len(max(length(dels), length(ins)))) {
        l <- if (p <= length(dels)) dels[p] else NA_character_
        r <- if (p <= length(ins)) ins[p] else NA_character_
        op <- if (!is.na(l) && !is.na(r)) "~" else if (!is.na(l)) "-" else "+"
        out[[length(out) + 1L]] <- list(op, if (is.na(l)) "" else l, if (is.na(r)) "" else r)
      }
    } else {
      out[[length(out) + 1L]] <- list("=", ops[[k]][2], ops[[k]][3])
      k <- k + 1L
    }
  }
  out
}

reference_lcs_rows <- function(a, b, max_cells) {
  n <- length(a)
  m <- length(b)
  if (as.numeric(n) * m > max_cells) {
    ops <- c(lapply(a, function(x) c("-", x, "")), lapply(b, function(x) c("+", "", x)))
    return(reference_pair_ops(ops))
  }
  L <- matrix(0L, n + 1L, m + 1L)
  if (n > 0L && m > 0L) {
    for (i in n:1) for (j in m:1) {
      L[i, j] <- if (identical(a[i], b[j])) L[i + 1L, j + 1L] + 1L else max(L[i + 1L, j], L[i, j + 1L])
    }
  }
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
  reference_pair_ops(ops)
}

test_that("the line diff gives the same rows as the cell-by-cell table", {
  set.seed(42)
  lines <- c("a", "b", "c", NA, "", "été", "<ff>", "x  y")
  for (trial in 1:400) {
    k <- sample(c(1L, 2L, 3L, length(lines)), 1L)  # few distinct lines force ties
    a <- sample(lines[seq_len(k)], sample(0:10, 1L), replace = TRUE)
    b <- sample(lines[seq_len(k)], sample(0:10, 1L), replace = TRUE)
    expect_identical(pkgdossier:::lcs_rows(a, b, 4e6), reference_lcs_rows(a, b, 4e6))
  }
  a <- sprintf("line %d", sample(1:30, 150, replace = TRUE))
  b <- a
  b[c(3, 70, 140)] <- "changed"
  b <- b[-c(10, 11)]
  expect_identical(pkgdossier:::lcs_rows(a, b, 4e6), reference_lcs_rows(a, b, 4e6))
  expect_identical(pkgdossier:::lcs_rows(letters, LETTERS, 10), reference_lcs_rows(letters, LETTERS, 10))
})

test_that("runs of changes are paired as before", {
  set.seed(7)
  for (trial in 1:300) {
    ops <- lapply(seq_len(sample(0:15, 1L)), function(i) {
      x <- sample(c("a", "b", "", NA, "z z"), 1L)
      switch(sample(c("=", "-", "+"), 1L), "=" = c("=", x, x), "-" = c("-", x, ""), "+" = c("+", "", x))
    })
    expect_identical(pkgdossier:::pair_ops(ops), reference_pair_ops(ops))
  }
})

test_that("long outputs are diffed at least 5 times faster than by the code of 0.1.0", {
  skip_on_cran()
  # timed against the reference implementations above, on the same machine at the same
  # moment; each is called once before, so that both run byte-compiled, and the new code,
  # which takes a fraction of a second, is timed twice and its faster time kept
  invisible(reference_lcs_rows(letters, LETTERS, 4e6))
  invisible(pkgdossier:::line_diff(letters, LETTERS))
  timed <- function(expr) system.time(expr)[["elapsed"]]
  # changed at both ends, so the shared start and end do not shorten the table
  a <- sprintf("line %d value %.3f", 1:2000, (1:2000) / 7)
  b <- a
  b[1] <- "first"
  b[2000] <- "last"
  took <- min(timed(d <- pkgdossier:::line_diff(a, b)), timed(pkgdossier:::line_diff(a, b)))
  ref <- timed(d0 <- reference_lcs_rows(a, b, 4e6))
  expect_identical(d, d0)
  expect_equal(vapply(d, `[[`, "", 1L)[c(1, 2, 2000)], c("~", "=", "~"))
  expect_lt(5 * took, ref)  # the cell-by-cell table
  # wholly replaced, past the table's cap
  a <- paste("a", 1:16000)
  b <- paste("b", 1:16000)
  took <- min(timed(d <- pkgdossier:::line_diff(a, b)), timed(pkgdossier:::line_diff(a, b)))
  ref <- timed(d0 <- reference_lcs_rows(a, b, 4e6))
  expect_identical(d, d0)
  expect_length(d, 16000L)
  expect_lt(5 * took, ref)  # growing the runs of changes one line at a time
})
