# The Markdown summary goes into a pull-request comment. Nothing a package prints, names
# or writes in its NEWS may act there: notify a person, reference an issue, or hide what
# follows it. GitHub leaves code alone, so what could act is written as code.

md_code <- pkgdossier:::md_code
md_text <- pkgdossier:::md_text
md_item <- pkgdossier:::md_item
md_unlink <- pkgdossier:::md_unlink

test_that("values are written as code, whatever they hold", {
  expect_equal(md_code("[1] 1 2 3"), "`[1] 1 2 3`")
  expect_equal(md_code("thanks @octocat, see #12 <b>x</b>"), "`thanks @octocat, see #12 <b>x</b>`")
  # more backticks around it than in it, and a space where they would touch
  expect_equal(md_code("a `b` c"), "``a `b` c``")
  expect_equal(md_code("`x` must be character"), "`` `x` must be character ``")
  expect_equal(md_code("no column `x`"), "`` no column `x` ``")
  expect_equal(md_code("`a` ``b`` c"), "``` `a` ``b`` c ```")
  # GitHub takes at most 80 of them around code
  for (n in c(80L, 90L)) {
    expect_equal(md_code(strrep("`", n)), paste(strrep("`", 80L), strrep("`", 79L), strrep("`", 80L)))
  }
  expect_equal(md_code("a | b"), "`a | b`")
  expect_equal(md_code("a | b", table = TRUE), "`a \\| b`")
  expect_equal(md_code("  two\n lines "), "`two lines`")
  expect_equal(md_code("abcdefghij", 8L), "`abcde...`")
  expect_equal(md_code(NA), "-")
  expect_equal(md_code(NULL), "-")
  expect_equal(md_code(" "), "")
})

test_that("a word of prose that could act is written as code, the rest as it is", {
  same <- c("api/result", "(namespace)/extend_result", "1.0.0 api/noisy; 1.1.0 api/noisy", "a <- b, x < y & z",
            "`check_input()` now errors (was a *warning*).", "`a @b #1` stays", "colour # 12", "10 steps")
  for (s in same) expect_equal(md_text(s), s)
  expect_equal(md_text("Fixed `f()` (#12, @octocat) and `g()`."), "Fixed `f()` (`#12`, `@octocat`) and `g()`.")
  expect_equal(md_text("see GH-12, a@b.org"), "see `GH-12`, `a@b.org`")
  # what stands around such a word stays outside: brackets, quotes, emphasis
  expect_equal(md_text("[@octocat], {@octocat}, '@octocat', \"@octocat\""),
               "\\[`@octocat`], {`@octocat`}, '`@octocat`', \"`@octocat`\"")
  expect_equal(md_text("**gone (#12).** By *@octocat*, _GH-12_"), "**gone (`#12`).** By *`@octocat`*, _`GH-12`_")
  expect_equal(md_text("o/rGH-12 in ~/.R/Makevars"), "`o/rGH-12` in `~/.R/Makevars`")
  expect_equal(md_text("at https://github.com/o/r/issues/1."), "at `https://github.com/o/r/issues/1`.")
  expect_equal(md_text("at www.example.org"), "at `www.example.org`")
  # GitHub also links these, without https:// and from the entity of a character
  expect_equal(md_text("o/r/issues/1 and &#64;octocat"), "`o/r/issues/1` and `&#64;octocat`")
  expect_equal(md_text("&commat;octocat, &#x40;octocat"), "`&commat;octocat`, `&#x40;octocat`")
  expect_equal(md_text("a <details> or <!-- b"), "a `<details>` or `<!--` b")
  expect_equal(md_text("a </table> or <?x"), "a `</table>` or `<?x`")
  expect_equal(md_text("the $x$ slot"), "the `$x$` slot")
  # a definition, which Markdown would not show at all; an escape; a stray backtick
  expect_equal(md_text("[foo]: bar"), "\\[foo]: bar")
  expect_equal(md_text("a\\*b"), "a\\\\*b")
  expect_equal(md_text("the `x"), "the \\`x")
  expect_equal(md_text("the `@octocat and"), "the `` `@octocat `` and")
  # code ends at a run of as many backticks as it starts with
  expect_equal(md_text("``NA`` now"), "``NA`` now")
  expect_equal(md_text("``@octocat`"), "``` ``@octocat` ```")
  expect_equal(md_text("`@octocat``"), "``` `@octocat`` ```")
  # code next to code would run together with it
  expect_equal(md_text("`f()`@octocat"), "`f()` `@octocat`")
  expect_equal(md_text("(namespace)/%|%", table = TRUE), "(namespace)/%\\|%")
  expect_equal(md_text("cut @octocat", 9L), "cut `@o`...")
  expect_equal(md_text(NA), "-")
})

test_that("a bullet of a NEWS.md reads as its author wrote it", {
  expect_equal(md_unlink("([#12](https://github.com/o/r/issues/12), [`f()`](https://o.org))"), "(#12, `f()`)")
  expect_equal(md_unlink("![a plot](p.png) and `x[i](y)`"), "a plot and `x[i](y)`")
  # brackets in the text, parentheses in the address, a title, and an address alone
  expect_equal(md_unlink("[[a] b](https://o.org/c_(d)), [e]( f \"g (h)\" )"), "[a] b, e")
  expect_equal(md_unlink("at <https://o.org/a>, x < y"), "at https://o.org/a, x < y")
  # an escaped character stands for itself, but not in code
  expect_equal(md_unlink("\\*.r, [\\#12](u), \\[i\\](j), \\\\ and `a\\*b`"), "*.r, #12, [i](j), \\ and `a\\*b`")
  expect_equal(md_unlink(NA_character_), NA_character_)
})

test_that("a list item keeps its first character", {
  expect_equal(md_item("fixes #12"), "- fixes `#12`")
  # these would start a quote, a list, a heading or a block of code, or draw a line
  for (s in c(">= 4.1 is needed", "+ now works", "- a", "* a", "# a", "## a", "~~~ a", "--", "***", "_ _ _")) {
    expect_equal(md_item(s), paste0("- \\", s))
  }
  for (s in c("-1 is allowed", "**a** b", "*a* b", "__a__")) expect_equal(md_item(s), paste("-", s))
  expect_equal(md_item("abcdefghij", 8L), "- abcde...")
})

test_that("nothing in the summary can act, wherever it comes from", {
  evil <- "> @octocat [o/r#1](https://o.org) a|b <b>"
  cmp <- example_comparison()
  top <- cmp$differences$severity <= 2L
  cmp$differences[top, c("scenario", "step", "path", "base", "cand")] <- evil
  cmp$differences$news[top] <- evil
  cmp$differences$no_news[top] <- FALSE
  cmp$meta$labels <- list(base = evil, cand = evil)
  cmp$meta$accept <- list(source = evil, rules = 1L, unused = NULL)
  cmp$meta$coverage$unused <- cmp$meta$coverage$news_unmatched <- evil
  st <- cmp$scenarios[[1]]$steps[[1]]
  st$status <- "error_both"
  st$problem <- evil
  st$error_class <- list(base = "pkgdossier_runner_error", cand = NULL)
  st$error <- list(base = paste("pkgdossier could not capture this step:", evil), cand = NULL)
  st$unstable <- list(base = TRUE, cand = FALSE)  # without `noise`: not compared at all
  cmp$scenarios[[1]]$steps[[1]] <- st
  for (s in seq_along(cmp$scenarios)) cmp$scenarios[[s]]$id <- evil
  lines <- strsplit(write_dossier_md(cmp), "\n", fixed = TRUE)[[1]]
  # in the heading, the table's header, its rows (one per kind: alike now, they are
  # grouped), the rules, the coverage, a bullet, the step not captured, the scenario
  # problem and the two lines of unstable steps
  expect_equal(sum(grepl("octocat", lines)), 9L + length(unique(cmp$differences$kind[top])))
  outside <- gsub("(`+).*?\\1", "", lines[-1], perl = TRUE)
  expect_false(any(grepl("@|#[0-9]|<b>", outside)))
  # no `|` moves a cell, and what NEWS says has the text of its links
  rows <- lines[seq(grep("| Kind | Where |", lines, fixed = TRUE), length(lines))]
  rows <- rows[startsWith(rows, "|")]
  expect_equal(unique(lengths(gregexpr("(?<!\\\\)[|]", rows, perl = TRUE))), 6L)
  expect_true(all(endsWith(rows[-(1:2)], "| > `@octocat` `o/r#1` a\\|b `<b>` |")))
  expect_true("- \\> `@octocat` `o/r#1` a|b `<b>`" %in% lines)
})

test_that("a signature's function is code, and only a NEWS.md is read as Markdown", {
  cmp <- example_comparison()
  row <- which(cmp$differences$scenario == "(namespace)" & cmp$differences$severity <= 2L)[1]
  cmp$differences$step[row] <- "%|%"
  cmp$differences$no_news[row] <- FALSE
  cmp$differences$news[row] <- cmp$meta$coverage$news_unmatched <- "\\#1 in [a](b)"
  md <- function(file) {
    cmp$meta$news$file <- file
    lines <- strsplit(write_dossier_md(cmp), "\n", fixed = TRUE)[[1]]
    c(grep("(namespace)/`%\\|%` ", lines, fixed = TRUE, value = TRUE), lines[startsWith(lines, "- ")])
  }
  shown <- md("inst/NEWS.md")
  expect_length(shown, 2L)
  expect_true(endsWith(shown[1], "| `#1` in a |"))
  expect_equal(shown[2], "- `#1` in a")
  # a backslash and brackets are what they are in plain text
  shown <- md("NEWS")
  expect_true(endsWith(shown[1], "| `\\#1` in \\[a](b) |"))
  expect_equal(shown[2], "- `\\#1` in \\[a](b)")
})

test_that("long values, paths and bullets are cut", {
  cmp <- example_comparison()
  cmp$differences[c("path", "base", "cand", "news")] <- cmp$meta$coverage$news_unmatched <- strrep("x", 20000L)
  cmp$differences$no_news <- FALSE
  expect_lt(max(nchar(strsplit(write_dossier_md(cmp), "\n", fixed = TRUE)[[1]])), 300)
})

# The shell script of a step of the GitHub Actions template.
template_script <- function(step) {
  txt <- readLines(system.file("github", "pkgdossier.yaml", package = "pkgdossier"))
  txt <- txt[-seq_len(grep(paste("- name:", step), txt, fixed = TRUE))]
  txt <- txt[-seq_len(grep("^ *run: [|]$", txt)[1])]
  sub("^ {10}", "", txt[cumsum(nzchar(txt) & !startsWith(txt, strrep(" ", 10))) == 0L])
}

test_that("the template's R steps run as they are, and pass once a rule accepts what is severe", {
  skip_if_installs()
  skip_if(interactive(), "it would ask before it downloads, and open the report")
  dir <- tempfile("template-")
  pkg <- file.path(dir, "candidate")
  contrib <- file.path(dir, "cran", "src", "contrib")
  for (p in c(contrib, file.path(pkg, c("R", "man")))) dir.create(p, recursive = TRUE)
  # a package with one example, which works in the release and stops in the pull request
  write_version <- function(version, body) {
    writeLines(c("Package: udflow", paste("Version:", version), "Title: Workflow Fixture",
                 "Description: For a test.", "License: GPL-3"), file.path(pkg, "DESCRIPTION"))
    writeLines(paste("f <- function()", body), file.path(pkg, "R", "f.R"))
  }
  writeLines("export(f)", file.path(pkg, "NAMESPACE"))
  writeLines("^dev$", file.path(pkg, ".Rbuildignore"))
  writeLines(c("\\name{f}", "\\alias{f}", "\\title{F}", "\\description{F.}", "\\usage{f()}", "\\examples{f()}"),
             file.path(pkg, "man", "f.Rd"))
  write_version("1.0.0", "1")
  file.copy(pkgdossier:::build_tarball(pkg, file.path(dir, "build"), "udflow", "en"), contrib)
  tools::write_PACKAGES(contrib, type = "source")
  write_version("1.1.0", "stop('no longer')")
  cran <- normalizePath(file.path(dir, "cran"), winslash = "/")
  withr::local_options(repos = c(CRAN = paste0(if (startsWith(cran, "/")) "file://" else "file:///", cran)))
  withr::local_envvar(REPORT_URL = "https://example.org/run/7")
  run <- function(step) withr::with_dir(dir, eval(parse(text = template_script(step)), new.env()))

  printed <- capture.output(suppressMessages(run("Run the dossier")))
  expect_match(printed, "^<pkgdossier comparison> udflow 1.0.0 -> 1.1.0", all = FALSE)
  expect_true(file.exists(file.path(dir, "dossier-page", "dossier.html")))
  expect_true("[Full report](https://example.org/run/7)" %in% readLines(file.path(dir, "dossier.md")))
  expect_error(run("Fail on unexplained severe differences"), "error_new ex_f/ex-01 error", fixed = TRUE)

  # the rules are read from the folder of the checkout that the template names
  cmp <- readRDS(file.path(dir, "dossier-work", "comparison.rds"))
  accept_differences(differences(cmp), file.path(pkg, "dev", "dossier", "accepted.csv"), "meant to")
  printed <- capture.output(suppressMessages(run("Run the dossier")))
  expect_match(printed, "1 difference(s) accepted by 1 rule(s)", fixed = TRUE, all = FALSE)
  expect_true(run("Fail on unexplained severe differences"))
})

test_that("the template's comment never keeps the results of an earlier push", {
  skip_on_cran()
  bash <- Sys.which("bash")
  # (on Windows, System32 has a bash that only starts a Linux system, if there is one)
  skip_if(!nzchar(bash) || grepl("system32|windowsapps", bash, ignore.case = TRUE), "no bash")
  dir <- tempfile("comment-")
  dir.create(file.path(dir, "bin"), recursive = TRUE)
  # stands in for gh: finds the comments in $FOUND, and notes what else it is asked
  gh <- file.path(dir, "bin", "gh")
  con <- file(gh, "wb")
  writeLines(c("#!/bin/sh", "case \"$2\" in --paginate) printf \"$FOUND\" ;; *) echo \"$*\" >> asked ;; esac"), con)
  close(con)
  Sys.chmod(gh, "755")
  script <- template_script("Comment on the pull request")
  con <- file(file.path(dir, "step.sh"), "wb")
  writeLines(script, con)
  close(con)
  # `found`: the comments' ids, each with the run that wrote it; the script runs in run 7
  post <- function(summary, found) {
    unlink(file.path(dir, c("dossier.md", "comment.md", "asked")))
    if (!is.null(summary)) writeLines(summary, file.path(dir, "dossier.md"))
    env <- c(PATH = paste(file.path(dir, "bin"), Sys.getenv("PATH"), sep = .Platform$path.sep), FOUND = found,
             REPO = "o/r", PR = "12", COMMIT = "abc123", GITHUB_SERVER_URL = "https://example.org", GITHUB_RUN_ID = "7")
    status <- withr::with_dir(dir, withr::with_envvar(env, system2(bash, c("-eo", "pipefail", "step.sh"))))
    read <- function(f) if (file.exists(file.path(dir, f))) readLines(file.path(dir, f))
    list(status = status, asked = read("asked"), comment = read("comment.md"))
  }
  summary <- strsplit(write_dossier_md(example_comparison()), "\n", fixed = TRUE)[[1]]

  # results: a new comment, or the latest one of its own replaced; the heading has the commit
  new <- post(summary, "")
  expect_equal(new$status, 0L)
  expect_equal(new$asked, "pr comment 12 --repo o/r --body-file comment.md")
  expect_equal(new$comment[2], paste(summary[2], "(commit abc123)"))
  expect_equal(new$comment[-2], c(summary[-2], "<!-- run 7 -->"))
  old <- post(summary, "11 3\\n22 5\\n")
  replaced <- "api --method PATCH repos/o/r/issues/comments/22 --field body=@comment.md --jq .html_url"
  expect_equal(old$asked, replaced)
  expect_equal(old$comment, new$comment)

  # no results: the old comment says so, with the marker the next run finds it by
  failed <- post(NULL, "11 3\\n22 5\\n")
  expect_equal(failed$status, 0L)
  expect_equal(failed$asked, replaced)
  expect_equal(failed$comment[1:2], c(summary[1], "### pkgdossier: no results for commit abc123"))
  expect_match(failed$comment[4], "[its log](https://example.org/o/r/actions/runs/7)", fixed = TRUE)
  # both end with the mark in which the lookup finds the run
  mark <- sub(".*scan[(]\"(.*?)\"[)].*", "\\1", grep("scan(", script, fixed = TRUE, value = TRUE), perl = TRUE)
  for (wrote in list(new$comment, failed$comment)) expect_equal(sub(mark, "\\1", wrote[length(wrote)]), "7")
  # there is no comment to correct on a first push, and a run that is started again and
  # fails leaves what it wrote before, or what the run of a later push wrote
  for (left in list(post(NULL, ""), post(NULL, "22 7\\n"), post(NULL, "22 9\\n"))) {
    expect_equal(left$status, 0L)
    expect_length(left$asked, 0L)
  }
  expect_equal(post(summary, "22 7\\n")$asked, replaced)
})

test_that("the template's comment step has what it needs, and no other run's results", {
  txt <- readLines(system.file("github", "pkgdossier.yaml", package = "pkgdossier"))
  job <- txt[seq_len(grep("^ *steps:$", txt))]
  steps <- txt[-seq_along(job)]
  comment <- steps[-seq_len(grep("- name: Comment on the pull request", steps, fixed = TRUE))]
  # each variable the script reads is set for the job or the step, or by GitHub
  script <- template_script("Comment on the pull request")
  reads <- unique(unlist(regmatches(script, gregexpr("(?<=[$])[A-Z_]+", script, perl = TRUE))))
  expect_true(all(c("COMMIT", "GITHUB_RUN_ID") %in% reads))
  expect_setequal(intersect(reads, sub(":.*", "", trimws(c(job, comment)))), reads[!startsWith(reads, "GITHUB_")])
  # (github.sha is a merge commit, which the pull request does not list)
  expect_true("COMMIT: ${{ github.event.pull_request.head.sha }}" %in% trimws(comment))
  # with bash named, a failed lookup stops the script, as pipefail is set
  expect_true(any(grepl("^ *shell: bash\\b", comment)))
  # the step runs after a failed one, but not in a run that a newer push stopped
  expect_true(any(grepl("if: ${{ !cancelled() && ", comment, fixed = TRUE)))
  expect_true(any(grepl("cancel-in-progress: true", job, fixed = TRUE)))
  expect_match(grep("^ *group:", job, value = TRUE), "github.ref }}", fixed = TRUE)
  # a runner that keeps its files has no summary left from the last run
  first <- grep("^ *(- )?(uses|run):", steps, value = TRUE)[1]
  expect_match(first, "run: rm -rf dossier.md dossier-page", fixed = TRUE)
})
