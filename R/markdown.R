#' Write the comparison as a short Markdown summary
#'
#' A summary for a pull-request comment or a chat message: the version pair, how
#' many steps were compared, the differences by kind, the most severe differences
#' with their NEWS candidates, the steps that error under both versions, the
#' determinism check, and a link to the full report when `report_url` is given. The
#' first line is the HTML comment `<!-- pkgdossier -->`, so a bot can find and update
#' its own comment.
#'
#' The template `system.file("github", "pkgdossier.yaml", package = "pkgdossier")`
#' is a GitHub Actions workflow that runs a dossier on each pull request and posts
#' this summary as a comment.
#'
#' What a package prints, names or writes in its NEWS does not act in the comment.
#' Values, paths and function names are written as code, which GitHub leaves alone,
#' and so is each word of a NEWS bullet or a message that would notify a person
#' (`@name`), reference an issue (`#12`, or its address) or be taken for HTML. Links
#' in the bullets of a `NEWS.md` are replaced by their text.
#'
#' @param x An `pkgdossier_comparison` from [compare_runs()].
#' @param path File to write (its folder is created if needed), or `NULL` to return the text.
#' @param report_url Optional link to the full report (for example the workflow
#'   run that holds it as an artifact).
#' @param max_rows Most severe differences listed at most.
#' @return The Markdown text (a single string) when `path` is `NULL`, otherwise
#'   `path`, invisibly.
#' @examples
#' cmp <- example_comparison()
#' cat(write_dossier_md(cmp))
#' @export
write_dossier_md <- function(x, path = NULL, report_url = NULL, max_rows = 20L) {
  stopifnot(inherits(x, "pkgdossier_comparison"))
  m <- x$meta
  st <- step_table(x)
  d <- x$differences[!(x$differences$accepted %in% TRUE), , drop = FALSE]
  n_accepted <- sum(x$differences$accepted %in% TRUE)
  n_not_run <- sum(vapply(x$scenarios, function(s) length(s$not_run), 0L))
  # a NEWS.md is Markdown itself; the other NEWS files are plain text
  bullet <- if (grepl("\\.md$", m$news$file %||% "")) md_unlink else identity
  out <- c("<!-- pkgdossier -->",
           sprintf("### pkgdossier: %s %s -> %s", m$pkg, md_text(m$labels$base), md_text(m$labels$cand)), "")
  summary_line <- sprintf("%d scenario(s), %d step(s) compared, %d not run.",
                          length(x$scenarios), nrow(st), n_not_run)
  if (!nrow(d)) {
    out <- c(out, paste(summary_line, if (n_accepted) "**No differences that are not accepted.**" else "**No differences.**"))
  } else {
    n_steps <- length(unique(paste(d$scenario, d$step)))
    news_line <- if (is.na(m$news$file %||% NA)) {
      paste0(" NEWS not checked: ", m$news$note %||% "no NEWS file", ".")
    } else {
      sprintf(" %d of them in steps no NEWS bullet names.", sum(d$no_news %in% TRUE))
    }
    out <- c(out, sprintf("%s **%d difference(s)** in %d step(s).%s", summary_line, nrow(d),
                          n_steps, news_line), "",
             "| Kind | Severity | Differences | Steps |", "|---|---:|---:|---:|")
    kinds <- difference_kinds()
    for (k in names(kinds)[names(kinds) %in% d$kind]) {
      dk <- d[d$kind == k, , drop = FALSE]
      out <- c(out, sprintf("| %s | %d | %d | %d |", k, kinds[[k]], nrow(dk),
                            length(unique(paste(dk$scenario, dk$step)))))
    }
    top <- group_differences(d[d$severity <= 2L, , drop = FALSE])
    if (nrow(top)) {
      out <- c(out, "", "#### Most severe (severity 0-2)", "",
               "Identical changes in several steps are listed once, with the number of steps.", "",
               sprintf("| Kind | Where | %s | %s | NEWS |", md_text(m$labels$base, 40L, table = TRUE),
                       md_text(m$labels$cand, 40L, table = TRUE)),
               "|---|---|---|---|---|")
      shown <- utils::head(top, max_rows)
      for (i in seq_len(nrow(shown))) {
        r <- shown[i, ]
        # a changed signature has the function's name in place of a step
        at <- if (r$scenario == "(namespace)") paste0("(namespace)/", md_code(r$step, table = TRUE)) else
          md_text(paste0(r$scenario, "/", r$step), table = TRUE)
        where <- c(if (r$steps == 1L) at,
                   if (!is.na(r$path)) md_code(r$path, 60L, table = TRUE),
                   if (r$steps > 1L) sprintf("in %d steps", r$steps))
        # what the versions gave; an unstable step has words of pkgdossier's there
        value <- if (r$kind == "unstable") md_text else md_code
        news <- if (is.na(r$no_news)) "?" else if (r$no_news) "none" else
          md_text(bullet(strsplit(r$news, "\n")[[1]][1]), 60L, table = TRUE)
        out <- c(out, sprintf("| %s | %s | %s | %s | %s |", r$kind, paste(where, collapse = " "),
                              value(r$base, 40L, table = TRUE), value(r$cand, 40L, table = TRUE), news))
      }
      if (nrow(top) > max_rows) out <- c(out, "", sprintf("%d more not shown.", nrow(top) - max_rows))
    }
  }
  if (!is.null(m$accept)) out <- c(out, "", md_text(accept_line(m$accept, n_accepted)))
  cv <- m$coverage
  if (!is.null(cv) && cv$exported > 0L) {
    out <- c(out, "", coverage_line(cv, code = function(x) vapply(x, md_code, "")))
    if (length(cv$news_unmatched)) {
      out <- c(out, "", "NEWS bullets that match no step or API change (changes the scenarios may not exercise):", "",
               vapply(utils::head(cv$news_unmatched, 5L), function(b) md_item(bullet(b), 100L), ""))
      if (length(cv$news_unmatched) > 5L) out <- c(out, sprintf("- and %d more", length(cv$news_unmatched) - 5L))
    }
  }
  dl <- deps_line(m$provenance$deps)
  if (!is.null(dl)) out <- c(out, "", dl)
  crashes <- crash_lines(x)
  if (length(crashes)) {
    out <- c(out, "", paste0("**", sub("^(R crashed|Steps did not run to their end)", "\\1**", crash_header(crashes))),
             "", vapply(crashes, md_item, ""))
  }
  problems <- problem_lines(x)
  if (length(problems)) {
    out <- c(out, "", paste0("Scenario problems (error under both versions): ",
                             paste(vapply(problems, md_text, ""), collapse = "; "), "."))
  }
  if (length(m$determinism_failures)) {
    det <- determinism_steps(x)
    if (length(det$part)) {
      out <- c(out, "", paste0("Two runs of one version disagree in these steps, and what disagrees is not compared: ",
                               md_text(paste(det$part, collapse = "; ")), "."))
    }
    if (length(det$whole)) {
      out <- c(out, "", paste0("Two runs of one version disagree in these steps",
                               if (det$why) " on whether they error, run or run to their end", ", so nothing in them ",
                               "is compared: ", md_text(paste(det$whole, collapse = "; ")), "."))
    }
  }
  if (!is.null(report_url) && nzchar(report_url)) out <- c(out, "", sprintf("[Full report](%s)", report_url))
  out <- c(out, "", sprintf("<sub>pkgdossier %s, %s, %s runs, %d timed repeat(s) per timed step.</sub>",
                            m$pkgdossier_version, m$base$r_version, m$order, m$reps))
  text <- paste(out, collapse = "\n")
  if (is.null(path)) return(text)
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  writeLines(text, path, useBytes = TRUE)
  invisible(path)
}

# The steps whose two runs of a version disagree, as "<version> <scenario>/<step>": those
# compared except for what disagrees (`part`), and those not compared at all (`whole`),
# where a version's runs disagree on whether the step errors, runs or runs to its end,
# listed under that version. A comparison made before steps were compared in part has
# no `noise` and set every such step aside whole; `why` is FALSE when a step listed in
# `whole` comes from one.
determinism_steps <- function(x) {
  labels <- x$meta$labels
  part <- whole <- character()
  why <- TRUE
  for (s in x$scenarios) {
    for (r in s$steps) {
      sides <- c("base", "cand")[c(isTRUE(r$unstable$base), isTRUE(r$unstable$cand))]
      if (!length(sides)) next
      at <- function(v) paste0(unlist(labels[v]), " ", s$id, "/", r$id)
      if (is.null(r$noise)) {
        whole <- c(whole, at(sides))
        why <- FALSE
        next
      }
      ends <- c("base", "cand")[c(isFALSE(r$noise$base$outcome), isFALSE(r$noise$cand$outcome))]
      if (length(ends)) whole <- c(whole, at(ends)) else part <- c(part, at(sides))
    }
  }
  list(part = part, whole = whole, why = why)
}

# What a package prints, names or writes in its NEWS must not act in the comment. On
# GitHub, `@name` notifies that person, `#12` or the address of an issue leaves a
# reference on the issue, and HTML can hide what follows it. GitHub leaves code alone,
# so values, paths and function names are written as code (md_code()), and in prose (a
# NEWS bullet, a message, a step's name) each word that could act is (md_text()). Both
# collapse white space, cut the text to `n` characters and give "-" for a missing one;
# in a `table`, `|` is escaped, in code too, as GitHub's tables need.
#
# The backticks around code outnumber any run of them in it, so that none ends it.
md_code <- function(s, n = Inf, table = FALSE) {
  s <- md_line(s, n)
  if (is.na(s)) return("-")
  if (!nzchar(s)) return("")
  inside <- attr(gregexpr("`+", s)[[1]], "match.length")  # -1 when there is none
  ticks <- strrep("`", max(inside, 0L) + 1L)
  pad <- if (grepl("^`|`$", s)) " " else ""  # Markdown takes one space off each end
  md_pipes(paste0(ticks, pad, s, pad, ticks), table)
}

# The code and the emphasis that the prose has are kept. A bracket (a link, or a link's
# definition, which Markdown does not show), a backslash and a stray backtick are
# escaped.
md_text <- function(s, n = Inf, table = FALSE) {
  s <- md_line(s, n)
  if (is.na(s)) return("-")
  parts <- split_at(s, md_code_re)
  prose <- seq(1L, length(parts), by = 2L)
  parts[prose] <- vapply(parts[prose], function(p) {
    words <- split_at(p, md_acts_re)
    rest <- seq(1L, length(words), by = 2L)
    words[rest] <- gsub("([\\\\`[])", "\\\\\\1", words[rest])
    words[-rest] <- vapply(words[-rest], md_code, "")
    paste(words, collapse = "")
  }, "")
  # code next to code would run together with it
  touch <- endsWith(parts[-length(parts)], "`") & startsWith(parts[-1L], "`")
  md_pipes(paste0(parts, c(ifelse(touch, " ", ""), ""), collapse = ""), table)
}

# Prose as a list item. A mark that would start a quote, a list, a heading or a block of
# code there, or draw a line, and so not be shown (`>= 4.1 is needed`), is escaped.
md_item <- function(s, n = Inf) {
  marks <- "^(>|([-+*]|#+)(?= |$)|~~~|[-*_](?=[-*_ ]*$))"
  paste("-", sub(marks, "\\\\\\1", md_text(s, n), perl = TRUE))
}

# A bullet of a NEWS.md as md_text() takes it. Outside code (`x[i](y)` is a call there),
# a link or an image is replaced by its text, `<https://...>` by the address, and an
# escaped character (`\*`) by the character.
md_unlink <- function(s) {
  if (is.na(s)) return(s)
  parts <- split_at(gsub("\001", "", s, fixed = TRUE), md_code_re)
  prose <- seq(1L, length(parts), by = 2L)
  held <- paste(parts[prose], collapse = "\001")  # each piece of code is held as \001
  held <- gsub(md_link_re, "\\1", held, perl = TRUE)
  held <- gsub("<(https?://[^<>[:space:]\001]*)>", "\\1", held, perl = TRUE)
  held <- gsub("\\\\([[:punct:]])", "\\1", held, perl = TRUE)
  out <- split_at(held, "\001")
  out[-prose] <- parts[-prose]
  paste(out, collapse = "")
}

# `s` on one line, cut to `n` characters. GitHub takes at most 80 backticks around code,
# and md_code() puts one more there than in the longest run inside, so a run has 79.
md_line <- function(s, n) {
  if (is.null(s) || is.na(s)) return(NA_character_)
  s <- gsub("`{80,}", strrep("`", 79L), trimws(gsub("\\s+", " ", s)))
  if (nchar(s) > n) paste0(substr(s, 1L, n - 3L), "...") else s
}

md_pipes <- function(s, table) if (table) gsub("|", "\\|", s, fixed = TRUE) else s

# Markdown code: a run of backticks up to the next run as long.
md_code_re <- "(?<!`)(`+)(?!`).*?(?<!`)\\1(?!`)"

# A link or an image: its text, which may have a pair of brackets in it, and in
# parentheses the address, which may have parentheses, and perhaps a title.
md_link_re <- paste0(
  "(?<!\\\\)!?\\[((?:[^][]++|\\[[^][]*\\])*+)\\]",
  "\\( *(?:[^()[:space:]\001]++|\\([^()[:space:]\001]*\\))*+(?: +\"[^\"\001]*\")? *\\)")

# A word, without the punctuation and the marks of emphasis around it, that holds
# something Markdown or GitHub acts on: a mention or an address, the number of an issue
# (`#12`, `GH-12`), a link, `owner/repo/issues/12` (GitHub links it without https://, so
# any word with two slashes), a tag or an entity of HTML, or a `$`, which can start a
# formula.
md_acts_re <- paste0(
  "(?i)(?<![^ (\\[{\"'*_])",
  "(?=[^ ]*(?:@|#[0-9]|gh-[0-9]|://|www\\.|/[^ /]*/|<[a-z/!?]|&(?:#|[a-z0-9]+;)|\\$))",
  "[^ (\\[{\"'*_][^ ]*?",
  "(?=[])}\"'.,;:!?*_]*(?: |$))")

# `s` cut at the matches of `re`: the matches at the even places, and what is before,
# between and after them at the odd ones. The last place, an even one, is "".
split_at <- function(s, re) {
  at <- gregexpr(re, s, perl = TRUE)
  c(rbind(regmatches(s, at, invert = TRUE)[[1]], c(regmatches(s, at)[[1]], "")))
}
