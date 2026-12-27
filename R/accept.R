#' Accept known differences
#'
#' Once a difference has been read and found intended (a fixed bug, a new default
#' that NEWS announces), it can be accepted, so that later comparisons, the
#' pull-request summary and [check_differences()] report only differences nobody has
#' looked at yet. `accept_differences()` appends rows of [differences()] to a CSV
#' file of rules; pass that file to [compare_runs()] (or [run_dossier()]) as
#' `accept`.
#'
#' A rule has the columns `kind`, `scenario`, `step`, `path`, `cand` and `reason`, and a
#' difference is accepted when it matches each of the first five. `cand` is the
#' candidate's side, so a number accepted at its new value shows up again if it moves
#' further. Where that side does not say what changed, as for printed output or a warning
#' that is gone, `cand` is `<diff>` and the changed lines (the column `lines` of
#' [differences()], which `x` should keep), and the difference shows up again when any of
#' them is another. In printed output, numeric values and fixed errors, numbers within the
#' `tol` of [compare_runs()] are the same here too, and a number that differs from run to
#' run, as a time does, is `<number>`, which stands for any. The order of lines that come in
#' another one in each run, as those of parallel workers do, is no part of a rule either.
#'
#' What is random can also be the same in both runs of a version by chance, as short times
#' or the order of a few lines. It then counts as part of the change, when the rule is
#' written as well as later, and the difference can show up again although nothing else has
#' changed. Accept it again then, or widen the rule by hand. (A time with its unit, as
#' `0.01 s`, counts as random all the same if it differs in another line like it, unless it
#' is far longer than there or each version shows another one.)
#'
#' Some rules say less than they could. One for printed output does not say where in it the
#' lines are, one for something new in a result, as a field, a row or a number, not what its
#' value is, and one for an object over the size caps, for a list or a matrix without names,
#' for an array with more than two dimensions, or for one that was `NULL` or had numbers
#' before, only its class and size. One for a changed plot accepts every later drawing, as
#' only the number of images is part of it, one for an unstable step whatever differs between
#' its runs, one for a new error whatever the step prints before it, and one for a fixed error
#' what the step then draws, or assigns and does not print.
#'
#' Rules can also be written or widened by hand. An empty field or `*` matches anything,
#' and `*` and `?` work as wildcards inside a field (`step = "fit_*"`), unless a difference
#' has that very name, as one of `%*%` does. They do not work behind `<diff>`: to widen such
#' a rule, replace the whole `cand`. For changed output, a `cand` without `<diff>` has to
#' match each of the changed lines, and an empty one stands for lines that are gone. Where a
#' number in them differs from run to run, a wildcard has to stand for the whole of it:
#' `took * s`, not `took 0.* s`. The rule for a new error, or for a slower or faster step,
#' has such a number as it was: put `*` in its place in the `cand` of `x` before the rule is
#' written, or the next runs show the difference again. A row whose first five fields are
#' all empty is no rule.
#'
#' The file is UTF-8 whatever the session's encoding, so that a rule written on one computer
#' accepts the same text on another. A carriage return (progress bars print it) is written
#' as `<U+000D>`, because `read.csv()` reads it as a newline. Pass the path to
#' [compare_runs()], not a table read from it: `read.csv()` takes `NA` for a missing value
#' and `1.50` for a number, unless told otherwise.
#'
#' @param x A data frame of differences to accept, from [differences()].
#' @param path The CSV file of rules; created if needed, appended to otherwise.
#' @param reason Why these differences are accepted, kept with the rules.
#' @return `path`, invisibly.
#' @examples
#' cmp <- example_comparison()
#' rules <- file.path(tempdir(), "accepted.csv")
#' accept_differences(differences(cmp, kind = "plot_changed"), rules,
#'                    reason = "points are red now, as NEWS says")
#' read.csv(rules, encoding = "UTF-8")
#' \dontrun{
#' # comparing again marks them; the runs it reads are made by prepare_versions()
#' # and run_scenarios(), which install both versions of udfixture into tempdir()
#' d <- cmp$dossier
#' prepare_versions(d)
#' run_scenarios(d)
#' cmp <- compare_runs(d, accept = rules)
#' differences(cmp, accepted = TRUE)
#' }
#' unlink(rules)
#' @export
accept_differences <- function(x, path, reason = NA_character_) {
  stopifnot(is.data.frame(x), all(c("kind", "scenario", "step", "path", "cand") %in% names(x)),
            is.character(path), length(path) == 1L)
  if (!length(reason)) reason <- NA_character_
  new <- as_rules(x)
  new$reason <- rep_len(as_utf8(reason), nrow(x))
  rules <- if (file.exists(path)) rbind(read_accept(path), new) else new
  rules <- rules[!duplicated(rules[rule_fields]), , drop = FALSE]
  rules[] <- lapply(rules, to_csv)
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  write_rules(rules, path)
  invisible(path)
}

# The file is UTF-8 in every session, as what one session accepts is read by another, on
# another computer. In an encoding that lacks a letter, write.csv() puts another in its
# place (`limit 8` for an infinity sign), and in one of two bytes for a letter, as Japanese
# has, reading the file with read.csv() can lose a quote.
write_rules <- function(rules, path) {
  quoted <- function(x) ifelse(is.na(x), "", paste0("\"", gsub("\"", "\"\"", x, fixed = TRUE), "\""))
  lines <- c(paste(quoted(names(rules)), collapse = ","), do.call(paste, c(unname(lapply(rules, quoted)), sep = ",")))
  con <- file(path, "w", encoding = "native.enc")  # that is, not converted
  on.exit(close(con))
  writeLines(enc2utf8(lines), con, useBytes = TRUE)
}

# A line that is not valid UTF-8, from an earlier version or an editor, is read in the
# session's encoding, or as Windows-1252 (Latin-1 and more) where that is UTF-8. A comma too many
# or a quote that is not closed stops the comparison: what is read wrongly can accept what nobody
# has read. (Fewer fields are no error, as some leave the last ones out: those are empty.)
read_rules <- function(path) {
  bad <- function(why, how = "Text with a comma in it needs a double quote at each end.") {
    stop("The rules in ", path, " cannot be read: ", why, ". ", how, call. = FALSE)
  }
  if (any(readBin(path, "raw", file.size(path)) == 0L)) {
    bad("the file, or a part of it, is not UTF-8 but looks like UTF-16", "Save it as UTF-8.")
  }
  con <- file(path, "r", encoding = "native.enc")
  on.exit(close(con))
  lines <- readLines(con, warn = FALSE)
  other <- !validUTF8(lines)
  lines[other] <- iconv(lines[other], if (l10n_info()[["UTF-8"]]) "CP1252" else "", "UTF-8", sub = "byte")
  Encoding(lines) <- "UTF-8"
  if (length(lines)) lines[1L] <- sub("^\ufeff", "", lines[1L])  # the mark some editors put at the start
  lines <- lines[cumsum(nzchar(lines)) > 0L]
  if (!length(lines)) lines <- paste(c(rule_fields, "reason"), collapse = ",")  # emptied: no rules
  # (semicolons or tabs in place of commas: read_accept() says which columns the first line lacks)
  if (!grepl(",", lines[1L], fixed = TRUE)) return(list2DF(stats::setNames(list(character()), lines[1L])))
  # A quote that is not closed takes the rules up to the next one for a part of its text. One
  # that goes over lines and is right has its two quotes at the ends of a field.
  ch <- c(10L, utf8ToInt(paste(lines, collapse = "\n")), 10L)
  quotes <- which(ch == 34L)
  if (length(quotes) %% 2L) bad("a double quote is not closed")
  first <- quotes[seq_along(quotes) %% 2L == 1L]
  last <- quotes[seq_along(quotes) %% 2L == 0L]
  line <- cumsum(ch == 10L)
  ends <- c(10L, 34L, 44L)  # a line end, a second quote, which stands for one in the text, or a comma
  if (any(line[first] < line[last] & !(ch[first - 1L] %in% ends & ch[last + 1L] %in% ends))) {
    bad("a double quote is not closed, or is in the middle of a text")
  }
  text <- textConnection(lines, encoding = "UTF-8")
  on.exit(close(text), add = TRUE)
  # (NA for a line that ends within quotes; the names go up to the first that does not)
  n <- utils::count.fields(text, sep = ",", quote = "\"", comment.char = "", blank.lines.skip = FALSE)
  names <- seq_len(which(!is.na(n))[1L])
  if (any(n > n[length(names)], na.rm = TRUE)) {
    bad("a rule has more fields than the first line has names",
        "Text with a comma in it needs a double quote at each end, and a column of row names a name.")
  }
  # (as read.csv() does it, which is slow with long texts)
  fields <- function(x, what, ...) {
    scan(text = x, what = what, sep = ",", quote = "\"", na.strings = character(), quiet = TRUE, ...)
  }
  header <- fields(lines[names], "", strip.white = TRUE)
  rules <- fields(lines[-names], rep(list(""), length(header)), fill = TRUE)
  names(rules) <- header
  list2DF(rules)
}

# The columns of a rule that a difference has to match.
rule_fields <- c("kind", "scenario", "step", "path", "cand")

# What `cand` starts with in a rule that holds the change as a small diff (small_diff()).
diff_mark <- "<diff>\n"

# The rules for the rows of differences(): `cand` is the candidate's text, the change as a
# small diff where compare_runs() has given one (`lines`), and `*` where the path says it
# all. (Of changed output, a missing text is an empty one, which stands for a line that is
# gone: read.csv() makes a column of empty texts one of missing values.)
as_rules <- function(x) {
  rules <- as.data.frame(lapply(unclass(x)[rule_fields], as_utf8), stringsAsFactors = FALSE)
  if (!is.null(x[["lines"]])) {
    lines <- as_utf8(x[["lines"]])
    # a `cand` with a wildcard that is not in `lines` is a pattern the user has put there
    # (names_text() cuts a long list of names short, and a number can be <number> in `lines`)
    theirs <- function(l, cand) {
      if (!grepl("[*?]", cand) || grepl(" and [0-9]+ more$", cand)) return(FALSE)
      text <- small_diff(NA, cand)
      if (grepl(paste0(text, "\n"), paste0(l, "\n"), fixed = TRUE)) return(FALSE)
      l <- strsplit(l, "\n", fixed = TRUE)[[1L]]
      !any(same_lines(l, rep(text, length(l)), TRUE, 0))
    }
    k <- grep("^[-+]", lines)
    k <- k[!as.logical(mapply(theirs, lines[k], rules$cand[k]))]
    rules$cand[k] <- paste0(diff_mark, lines[k])
  }
  rules$cand[is.na(rules$cand) & !rules$kind %in% "output_changed"] <- "*"
  rules[is.na(rules)] <- ""
  rules
}

# Whether a rule accepts each of the differences `d` by its `cand` (`rule`).
cand_match <- function(rule, d, tol) {
  if (rule == "*" || !nrow(d)) return(rep(TRUE, nrow(d)))
  none <- rep(NA_character_, nrow(d))
  # (a line end of Windows is one like any other: from_csv() makes it one)
  utf8 <- function(x) gsub("\r\n", "\n", as_utf8(x), fixed = TRUE)
  rule <- utf8(rule)
  lines <- utf8(d[["lines"]] %||% none)
  # numbers within `tol` are the same where they are so when the versions are compared
  near <- d$kind %in% c("output_changed", "error_fixed") | d$kind == "value_moved" & is.na(d$detail %||% none)
  if (startsWith(rule, diff_mark)) return(same_diff(sub(diff_mark, "", rule, fixed = TRUE), lines, near, tol))
  # of changed output, `cand` is only the first line: a rule has to fit every changed line
  output <- d$kind == "output_changed" & !is.na(lines)
  texts <- as.list(utf8(d$cand))
  texts[output] <- lapply(lines[output], new_sides)
  row <- rep(seq_along(texts), lengths(texts))
  text <- unlist(texts)
  # (an empty one, which earlier versions wrote for a line that is gone, fits only that)
  fits <- if (nzchar(rule)) glob_match(rule, text) else !output[row] | !nzchar(text)
  k <- if (nzchar(rule)) which(!fits & near[row] & !is.na(text))
  fits[k] <- same_lines(rep(rule, length(k)), text[k], TRUE, tol)
  !seq_along(texts) %in% row[!fits]
}

# Which of the small diffs `lines` say what the one in a rule says: the same lines are gone and
# the same are new, each in the same order.
same_diff <- function(rule, lines, near, tol) {
  parts <- lapply(strsplit(c(rule, lines), "\n", fixed = TRUE), function(l) {
    l <- l[nzchar(l)]  # (an empty line only parts two others, see changed_text())
    gone <- startsWith(l, "-")
    c(l[gone], l[!gone])
  })
  rule <- parts[[1L]]
  parts <- parts[-1L]
  k <- which(!is.na(lines) & lengths(parts) == length(rule))
  row <- rep(k, each = length(rule))
  same <- same_lines(rep(rule, length(k)), as.character(unlist(parts[k])), near[row], tol)
  seq_along(lines) %in% setdiff(k, row[!same])
}

# Whether the lines `rule` of a rule and `line` of a difference are the same, pair by pair.
# Where `near`, numbers within `tol` are, and <number> in the rule stands for any. In the
# difference it does not: a number that was the same in every run when the rule was read, and
# differs from run to run now, is another result.
same_lines <- function(rule, line, near, tol) {
  same <- rule == line
  k <- which(near & !same)
  a <- line_parts(rule[k])
  b <- line_parts(line[k])
  alike <- a$form == b$form & lengths(a$numbers) == lengths(b$numbers)
  k <- k[alike]
  pair <- rep(k, lengths(a$numbers[alike]))
  x <- as.character(unlist(a$numbers[alike]))
  y <- as.character(unlist(b$numbers[alike]))
  whole <- whole_pairs(whole_numbers(rule[k], x, a$at[alike]), whole_numbers(line[k], y, b$at[alike]))
  pair <- c(pair, pair[whole$at])
  x <- c(x, whole$a)
  y <- c(y, whole$b)
  apart <- x != random_number & !digits_within(rep("~", length(x)), x, y, tol)
  same[setdiff(k, pair[apart])] <- TRUE
  same
}

# The candidate's side of each changed line in a small diff: "" for a line that is gone and
# has no other in its place.
new_sides <- function(text) {
  l <- strsplit(text, "\n", fixed = TRUE)[[1L]]
  new <- startsWith(l, "+")
  c(sub("^[+] ?", "", l[new]), if (any(!new & !c(new[-1L], FALSE))) "")
}

# Text as valid UTF-8. The message of a condition can carry R's mark "bytes", next to which
# %in% stops or misses others, and a name can hold bytes that are no text, at which gsub()
# stops: they become <xx>. (The runner sees to this, but not for the runs of earlier versions.)
as_utf8 <- function(x) {
  x <- as.character(x)
  Encoding(x[Encoding(x) == "bytes"]) <- "UTF-8"
  x <- enc2utf8(x)
  bad <- !validUTF8(x)
  x[bad] <- iconv(x[bad], "UTF-8", "UTF-8", sub = "byte")
  x
}

# read.csv() does not return every character: a carriage return becomes a newline, and on
# Windows a Ctrl-Z ends the file. The file holds codes for them, and one for the `<` of a
# text that shows such a code itself.
to_csv <- function(x) {
  x <- gsub("<(U[+]00(0D|1A|3C)>)", "<U+003C>\\1", x)
  gsub("\032", "<U+001A>", gsub("\r", "<U+000D>", x, fixed = TRUE), fixed = TRUE)
}

from_csv <- function(x) {
  x <- gsub("\r\n", "\n", x, fixed = TRUE)  # a line end of Windows, which other readers than this keep
  x <- gsub("<U+001A>", "\032", gsub("<U+000D>", "\r", x, fixed = TRUE), fixed = TRUE)
  gsub("<U+003C>", "<", x, fixed = TRUE)
}

#' Stop when differences nobody accepted remain
#'
#' For continuous integration: stops with an error that lists the differences of
#' the comparison that are not accepted (see [accept_differences()]) and match the
#' filters, so the job fails; returns `TRUE` invisibly when there are none.
#'
#' The filters are those of [differences()], in the same order.
#'
#' @param x An `pkgdossier_comparison` from [compare_runs()].
#' @param kind Consider only these kinds.
#' @param max_severity Consider differences of this severity or more severe (1 is
#'   the most severe: new errors, removed elements and exports). Defaults to 1, or,
#'   when `kind` is given, to no limit: the kinds named are checked whatever their
#'   severity.
#' @param no_news `TRUE` considers only differences no NEWS bullet names. When the
#'   candidate has no NEWS file that could be read, that is every difference, and the
#'   error says so.
#' @return `TRUE`, invisibly, when no such difference remains.
#' @examples
#' cmp <- example_comparison()
#' try(check_differences(cmp, max_severity = 1))
#' @export
check_differences <- function(x, kind = NULL, max_severity = if (is.null(kind)) 1L, no_news = NULL) {
  stopifnot(inherits(x, "pkgdossier_comparison"))
  d <- differences(x, kind = kind, max_severity = max_severity, no_news = no_news, accepted = FALSE)
  if (!nrow(d)) return(invisible(TRUE))
  shown <- utils::head(d, 10L)
  lines <- sprintf("  %s %s/%s %s", shown$kind, shown$scenario, shown$step,
                   ifelse(is.na(shown$path), "", shown$path))
  what <- c(if (!is.null(kind)) paste("of kind", paste(kind, collapse = ", ")),
            if (!is.null(max_severity)) sprintf("of severity %d or more severe", max_severity),
            if (isTRUE(no_news)) paste0("that no NEWS bullet names",
                                        if (is.null(x$meta$news$bullets)) sprintf(" (%s)", x$meta$news$note)))
  stop(sprintf("%d difference(s)%s are not accepted:\n%s%s\n%s",
               nrow(d), if (length(what)) paste0(" ", paste(what, collapse = " and ")) else "",
               paste(lines, collapse = "\n"),
               if (nrow(d) > 10L) sprintf("\n  ... and %d more", nrow(d) - 10L) else "",
               "Accept the intended ones with accept_differences()."), call. = FALSE)
}

read_accept <- function(accept) {
  rules <- if (is.data.frame(accept)) accept else read_rules(accept)
  missing_cols <- setdiff(rule_fields, names(rules))
  if (length(missing_cols)) {
    from <- if (is.data.frame(accept)) "" else paste(" in", accept)
    stop("The accepted-differences rules", from, " lack the column(s) ", paste(missing_cols, collapse = ", "), ".",
         if (nzchar(from)) " The first line has to name them, with commas between them.", call. = FALSE)
  }
  # a row of empty cells, as spreadsheet programs leave them, is no rule: it would accept everything
  empty <- Reduce(`&`, lapply(rules[rule_fields], function(x) is.na(x) | x == ""))
  rules <- rules[!empty, , drop = FALSE]
  out <- as_rules(rules)
  out$reason <- as_utf8(rules[["reason"]] %||% rep(NA, nrow(rules)))
  # the table of differences(), also saved as a file, has its texts as they are, all others
  # hold the codes of to_csv()
  if (is.null(rules[["lines"]])) out[] <- lapply(out, from_csv)
  out
}

# Marks the differences the rules accept; also says which rules matched nothing. `tol` is the
# tolerance the versions were compared with.
apply_accept <- function(diffs, accept, tol = 1e-4) {
  diffs$accepted <- rep(FALSE, nrow(diffs))
  diffs$accepted_reason <- rep(NA_character_, nrow(diffs))
  if (is.null(accept)) return(list(diffs = diffs, info = NULL))
  rules <- read_accept(accept)
  texts <- lapply(diffs[setdiff(rule_fields, "cand")], as_utf8)
  used <- logical(nrow(rules))
  for (i in seq_len(nrow(rules))) {
    r <- rules[i, ]
    matches <- rep(TRUE, nrow(diffs))
    # one field after the other, so that a long `cand` is compared only where the others match
    for (f in names(texts)) matches[matches] <- glob_match(r[[f]], texts[[f]][matches])
    matches[matches] <- cand_match(r$cand, diffs[matches, , drop = FALSE], tol)
    used[i] <- any(matches)
    hit <- matches & !diffs$accepted  # the first rule that matches gives the reason
    diffs$accepted[hit] <- TRUE
    diffs$accepted_reason[hit] <- if (is.na(r$reason) || !nzchar(r$reason)) "accepted" else r$reason
  }
  info <- list(source = if (is.data.frame(accept)) "a data frame" else as.character(accept),
               rules = nrow(rules), unused = rules[!used, rule_fields, drop = FALSE])
  list(diffs = diffs, info = info)
}

# Wildcard match: `*` any run of characters, `?` one character; an empty or NA
# pattern, or "*", matches everything, NA values included. Not by a regular expression, as
# an error message or the output of a step can be too long for one: R's take at most 2,557
# characters in current versions, and those of `perl = TRUE` give up on many `*`.
glob_match <- function(pattern, x) {
  if (is.na(pattern) || !nzchar(pattern) || identical(pattern, "*")) return(rep(TRUE, length(x)))
  # (what is there under the very name, as `%*%`, is meant alone)
  if (!grepl("[*?]", pattern) || pattern %in% x) return(x %in% pattern)
  others <- unique(x)
  # while there are many, those that lack a piece of the pattern are left out: that is quick
  for (s in unique(strsplit(pattern, "[*?]+")[[1L]])) {
    if (length(others) <= 10L) break
    others <- others[grepl(s, others, fixed = TRUE)]
  }
  p <- c(0L, utf8ToInt(enc2utf8(pattern)), 0L)  # a 0, which no text holds, marks both ends
  star <- p == utf8ToInt("*")
  parts <- split(p[!star], cumsum(star)[!star])
  x %in% others[vapply(others, has_parts, logical(1), parts = parts)]
}

# Whether a text holds the parts of a pattern between its `*` one after the other. Each
# goes to the first place where it fits, which leaves the most room for the next.
has_parts <- function(text, parts) {
  text <- c(0L, utf8ToInt(enc2utf8(text)), 0L)
  if (anyNA(text)) return(FALSE)  # missing, or not valid UTF-8, as the name of an element can be
  from <- 1L
  for (part in parts) {
    last <- length(text) - length(part) + 1L
    at <- integer()
    while (!length(at)) {
      if (from > last) return(FALSE)
      at <- from:min(from + 999L, last)  # not all places at once: the first that fits is mostly near
      for (i in which(part != utf8ToInt("?"))) {
        at <- at[text[at + i - 1L] == part[i]]
        if (!length(at)) break
      }
      from <- from + 1000L
    }
    from <- at[1L] + length(part)
  }
  TRUE
}
