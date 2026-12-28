# The example tarballs in inst/extdata are built from the test fixtures by
# dev/build-example-tarballs.R. These tests fail when the two drift apart.

# Compared line by line: a Windows checkout can give the fixtures CRLF line endings,
# while the tarballs hold LF.
file_lines <- function(f) lapply(f, readLines, warn = FALSE)

test_that("the bundled example tarballs hold the test fixtures", {
  # the fixtures' sources are not in the built package (see fixture())
  skip_if_not(dir.exists(test_path("fixtures", "udfixture-base")), "fixture sources not in the built package")
  for (v in c("base", "cand")) {
    src <- fixture(paste0("udfixture-", v))
    version <- read.dcf(file.path(src, "DESCRIPTION"), fields = "Version")[1, 1]
    tb <- system.file("extdata", paste0("udfixture_", version, ".tar.gz"), package = "pkgdossier")
    expect_true(nzchar(tb), label = paste("tarball for", v))
    exdir <- tempfile("udfixture-")
    utils::untar(tb, exdir = exdir)
    pkg <- file.path(exdir, "udfixture")
    files <- list.files(src, recursive = TRUE)
    files <- files[files != "DESCRIPTION"]  # R CMD build adds Packaged: to DESCRIPTION
    expect_setequal(setdiff(list.files(pkg, recursive = TRUE), "DESCRIPTION"), files)
    expect_equal(file_lines(file.path(pkg, files)), file_lines(file.path(src, files)),
                 label = paste("file contents for", v))
    unlink(exdir, recursive = TRUE)
  }
  expect_equal(
    file_lines(system.file("extdata", "udfixture-scenarios.R", package = "pkgdossier")),
    file_lines(fixture("scenarios.R"))
  )
})

test_that("example_comparison() reads the stored comparison and installs nothing", {
  cmp <- example_comparison()
  expect_s3_class(cmp, "pkgdossier_comparison")
  expect_equal(cmp$meta$pkg, "udfixture")
  expect_s3_class(cmp$dossier, "pkgdossier_dossier")
  expect_gt(nrow(differences(cmp)), 0L)
  # no placeholder is left, and the plots it compares are in the package
  s <- rapply(unclass(cmp[c("meta", "scenarios", "work")]), function(x) x, classes = "character", how = "unlist")
  expect_false(any(grepl("<work>|<extdata>", s)))
  plots <- unlist(lapply(cmp$scenarios, function(sc) lapply(sc$steps, function(st) c(st$plot$files_base, st$plot$files_cand))))
  expect_gt(length(plots), 0L)
  expect_true(all(file.exists(plots)))
  page <- write_dossier_html(cmp, dir = tempfile("ud-example-page-"))
  expect_length(list.files(file.path(dirname(page), "img")), length(plots))
  expect_false(dir.exists(file.path(tempdir(), "pkgdossier-example")))
})

test_that("reports are written as UTF-8, whatever the option `encoding` says", {
  cmp <- example_comparison()
  cmp$differences$cand[1L] <- "caf\u00e9"
  cmp$meta$pkg <- "caf\u00e9"
  for (user in c("native.enc", "latin1", "UTF-8")) {
    dir <- tempfile("written-")
    files <- withr::with_options(list(encoding = user), {
      page <- write_dossier_html(cmp, dir = dir)
      c(page, file.path(dir, "data.js"), write_dossier_md(cmp, file.path(dir, "a.md")), write_dossier_json(cmp, file.path(dir, "a.json")))
    })
    for (f in files) {
      text <- readChar(f, file.size(f), useBytes = TRUE)
      expect_true(grepl("caf\xc3\xa9", text, fixed = TRUE, useBytes = TRUE), label = paste(basename(f), user))
    }
  }
})

test_that("the stored example comparison was made by this version of pkgdossier", {
  # rebuild it with Rscript dev/build-example-comparison.R
  skip_on_cran()
  expect_equal(example_comparison()$meta$pkgdossier_version, as.character(utils::packageVersion("pkgdossier")))
})

test_that("example_dossier() describes the bundled package and touches nothing", {
  work <- file.path(tempdir(), "ud-example-never-created")
  d <- example_dossier(work = work)
  expect_s3_class(d, "pkgdossier_dossier")
  expect_equal(d$pkg, "udfixture")
  expect_equal(c(d$base$type, d$candidate$type), c("tarball", "tarball"))
  expect_true(file.exists(d$base$path))
  expect_true(file.exists(d$candidate$path))
  expect_false(dir.exists(work))
  expect_equal(example_dossier(reseed = "scenario")$reseed, "scenario")
})
