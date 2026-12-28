test_that("git_ref sources are exported, built and checked against a tag", {
  skip_if_installs()
  skip_if(!nzchar(Sys.which("git")), "git is not available")
  repo <- file.path(tempdir(), "ud-git-repo")
  unlink(repo, recursive = TRUE)
  dir.create(repo)
  g <- function(...) {
    out <- system2("git", c("-C", shQuote(repo), "-c", "user.name=fixture", "-c", "user.email=fixture@example.org",
                            "-c", "core.autocrlf=false", ...), stdout = TRUE, stderr = TRUE)
    if (!is.null(attr(out, "status"))) stop(paste(out, collapse = "\n"))
    out
  }
  copy_version <- function(v) {
    unlink(list.files(repo, full.names = TRUE), recursive = TRUE)
    src <- fixture(paste0("udfixture-", v))
    file.copy(list.files(src, full.names = TRUE), repo, recursive = TRUE)
  }
  g("init", "-q")
  copy_version("base")
  g("add", "-A")
  g("commit", "-q", "-m", "1.0.0")
  g("tag", "v1.0.0")
  copy_version("cand")
  g("add", "-A")
  g("commit", "-q", "-m", "1.1.0")

  work <- file.path(tempdir(), "ud-git-work")
  unlink(work, recursive = TRUE)
  d <- dossier("udfixture", base = local_path(fixture("udfixture-base")),
               candidate = git_ref(repo, "HEAD"), base_tag = "v1.0.0",
               scenarios = scenario_file(fixture("scenarios.R")), work = work)
  vers <- prepare_versions(d, ask = FALSE, quiet = TRUE)
  expect_equal(vers$cand$version, "1.1.0")
  expect_equal(vers$cand$commit, g("rev-parse", "HEAD"))
  expect_equal(vers$base$tag_check, "R/ identical to v1.0.0 (line endings aside)")
  expect_equal(vers$cand$commits_since_tag, "1 commits after v1.0.0")
  expect_false(file.exists(file.path(repo, "udfixture_1.1.0.tar.gz")))  # nothing built in the repository
  expect_true(file.exists(file.path(work, "lib-cand", "udfixture", "DESCRIPTION")))

  # a baseline whose R/ is not the tagged release is reported
  work2 <- file.path(tempdir(), "ud-git-work-differs")
  unlink(work2, recursive = TRUE)
  d2 <- dossier("udfixture", base = local_path(fixture("udfixture-cand")),
                candidate = git_ref(repo, "HEAD"), base_tag = "v1.0.0",
                scenarios = scenario_file(fixture("scenarios.R")), work = work2)
  vers2 <- suppressWarnings(prepare_versions(d2, ask = FALSE, quiet = TRUE))
  expect_equal(vers2$base$tag_check, "R/ differs from v1.0.0 in 1 file(s): fns.R")
  d3 <- d2
  d3$base_tag <- "no-such-tag"
  expect_match(pkgdossier:::baseline_tag_check(d3, vers2$base), "could not export tag no-such-tag")
})

test_that("R code in any encoding is checked against a tag", {
  skip_if(!nzchar(Sys.which("git")), "git is not available")
  repo <- tempfile("ud-git-latin1-")
  installed <- tempfile("ud-latin1-")
  for (dir in c(repo, installed)) dir.create(file.path(dir, "R"), recursive = TRUE)
  g <- function(...) {
    system2("git", c("-C", shQuote(repo), "-c", "user.name=fixture", "-c", "user.email=fixture@example.org",
                     "-c", "core.autocrlf=false", ...), stdout = TRUE, stderr = TRUE)
  }
  code <- function(byte, end) c(charToRaw("f <- 'M"), as.raw(byte), charToRaw(paste0("ller'", end)))
  writeBin(code(0xfc, "\n"), file.path(repo, "R", "f.R"))
  # (R/ can have the folders `unix` and `windows`)
  for (dir in c(repo, installed)) {
    dir.create(file.path(dir, "R", "windows"))
    writeLines("g <- 1", file.path(dir, "R", "windows", "g.R"))
  }
  writeLines(c("Package: udlatin1", "Version: 1.0.0", "Encoding: latin1"), file.path(repo, "DESCRIPTION"))
  g("init", "-q")
  g("add", "-A")
  g("commit", "-q", "-m", "1.0.0")
  g("tag", "v1.0.0")
  d <- dossier("udlatin1", base = local_path(installed), candidate = git_ref(repo, "HEAD"), base_tag = "v1.0.0")
  check <- function(...) {
    writeBin(code(...), file.path(installed, "R", "f.R"))
    pkgdossier:::baseline_tag_check(d, list(unpacked = installed))
  }
  expect_equal(check(0xfc, "\r\n"), "R/ identical to v1.0.0 (line endings aside)")
  expect_equal(check(0xf6, "\r\n"), "R/ differs from v1.0.0 in 1 file(s): f.R")
})
