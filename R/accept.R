#' Accept known differences
#'
#' Once a difference has been read and found intended (a fixed bug, a new default
#' that NEWS announces), it can be accepted, so that later comparisons, the
#' pull-request summary and [check_differences()] report only differences nobody has
#' looked at yet. `accept_differences()` appends rows of [differences()] to a CSV
#' file of rules; pass that file to [compare_runs()] (or [run_dossier()]) as
#' `accept`.
#'
#' A rule has the columns `kind`, `scenario`, `step`, `path`, `cand` and `reason`. A
#' difference is accepted when it matches every one of the first five; an empty
#' field or `*` matches anything, and `*` and `?` work as wildcards inside a field
#' (`step = "fit_*"`), also when they come from the accepted text. The candidate's side
#' (`cand`) is part of the rule, so a number accepted at its new value shows up again if
#' it moves further; set it to `*` to accept any value. In the file, a carriage return
#' (progress bars print it) is written as `<U+000D>`, because `read.csv()` reads it as a
#' newline.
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
#' read.csv(rules)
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
  new <- data.frame(kind = x$kind, scenario = x$scenario, step = x$step,
                    path = ifelse(is.na(x$path), "", x$path), cand = ifelse(is.na(x$cand), "*", x$cand),
                    reason = if (length(reason)) rep_len(as.character(reason), nrow(x)) else NA_character_,
                    stringsAsFactors = FALSE)
  new[] <- lapply(new, as_utf8)
  rules <- if (file.exists(path)) rbind(read_accept(path), new) else new
  rules <- rules[!duplicated(rules[rule_fields]), , drop = FALSE]
  rules[rule_fields] <- lapply(rules[rule_fields], to_csv)
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  utils::write.csv(rules, path, row.names = FALSE, na = "")
  invisible(path)
}

# The columns of a rule that a difference has to match.
rule_fields <- c("kind", "scenario", "step", "path", "cand")

# The message of a condition can carry R's mark "bytes", though the runner has made it UTF-8.
# Next to such a text %in% stops or misses others, and write.csv() leaves half a rule.
as_utf8 <- function(x) {
  x <- as.character(x)
  Encoding(x[Encoding(x) == "bytes"]) <- "UTF-8"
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
  rules <- if (is.data.frame(accept)) accept else {
    utils::read.csv(accept, colClasses = "character", na.strings = character(), check.names = FALSE)
  }
  missing_cols <- setdiff(rule_fields, names(rules))
  if (length(missing_cols)) {
    stop("Accepted-differences rules lack the column(s) ", paste(missing_cols, collapse = ", "), ".", call. = FALSE)
  }
  if (!"reason" %in% names(rules)) rules$reason <- NA_character_
  rules <- rules[, c(rule_fields, "reason"), drop = FALSE]
  rules[] <- lapply(rules, as_utf8)
  rules[rule_fields] <- lapply(rules[rule_fields], from_csv)
  rules
}

# Marks the differences the rules accept; also says which rules matched nothing.
apply_accept <- function(diffs, accept) {
  diffs$accepted <- rep(FALSE, nrow(diffs))
  diffs$accepted_reason <- rep(NA_character_, nrow(diffs))
  if (is.null(accept)) return(list(diffs = diffs, info = NULL))
  rules <- read_accept(accept)
  texts <- lapply(diffs[rule_fields], as_utf8)
  used <- logical(nrow(rules))
  for (i in seq_len(nrow(rules))) {
    r <- rules[i, ]
    matches <- rep(TRUE, nrow(diffs))
    # one field after the other, so that a long `cand` is compared only where the others match
    for (f in rule_fields) matches[matches] <- glob_match(r[[f]], texts[[f]][matches])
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
  if (!grepl("[*?]", pattern)) return(x %in% pattern)
  others <- setdiff(x, pattern)  # a text matches itself
  # while there are many, those that lack a piece of the pattern are left out: that is quick
  for (s in unique(strsplit(pattern, "[*?]+")[[1L]])) {
    if (length(others) <= 10L) break
    others <- others[grepl(s, others, fixed = TRUE)]
  }
  p <- c(0L, utf8ToInt(enc2utf8(pattern)), 0L)  # a 0, which no text holds, marks both ends
  star <- p == utf8ToInt("*")
  parts <- split(p[!star], cumsum(star)[!star])
  x %in% c(pattern, others[vapply(others, has_parts, logical(1), parts = parts)])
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
