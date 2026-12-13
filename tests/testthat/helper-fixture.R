# The fixture dossier shared by the test files: two versions of a tiny package with
# planted differences, built and installed from source into a temporary work
# folder (no network), run once per test session; skipped on CRAN, like every test
# that builds or installs a package.

# A path in tests/testthat/fixtures. The two versions of udfixture are package
# sources, with their own NAMESPACE and help pages; they are left out of the built
# package (.Rbuildignore), so that its tarball holds no help pages but its own, and
# are unpacked here from the identical tarballs in inst/extdata
# (dev/build-example-tarballs.R builds those; test-example.R checks they match).
fixture <- function(...) {
  p <- test_path("fixtures", ...)
  parts <- c(...)
  if (file.exists(p) || !length(parts) || !parts[1] %in% c("udfixture-base", "udfixture-cand")) return(p)
  root <- file.path(tempdir(), "ud-fixtures", parts[1])
  if (!dir.exists(root)) {
    version <- c("udfixture-base" = "1.0.0", "udfixture-cand" = "1.1.0")[[parts[1]]]
    tb <- system.file("extdata", paste0("udfixture_", version, ".tar.gz"), package = "pkgdossier", mustWork = TRUE)
    exdir <- tempfile("ud-untar-")
    utils::untar(tb, exdir = exdir)
    dir.create(dirname(root), recursive = TRUE, showWarnings = FALSE)
    file.rename(file.path(exdir, "udfixture"), root)
    unlink(exdir, recursive = TRUE)
  }
  do.call(file.path, as.list(c(root, parts[-1])))
}

run_fixture_dossier <- function() {
  work <- file.path(tempdir(), "ud-fixture-dossier")
  unlink(work, recursive = TRUE)
  d <- dossier("udfixture",
    base = local_path(fixture("udfixture-base")),
    candidate = local_path(fixture("udfixture-cand")),
    scenarios = list(from_vignettes(), scenario_file(fixture("scenarios.R"))),
    reps = 3L, work = work
  )
  prepare_versions(d, ask = FALSE, quiet = TRUE)
  run_scenarios(d, quiet = TRUE)
  list(d = d, cmp = compare_runs(d))
}

# CRAN policy: tests must not install packages, so tests that build or install one skip on CRAN.
skip_if_installs <- function() testthat::skip_on_cran()

fixture_cache <- new.env(parent = emptyenv())
get_res <- function() {
  testthat::skip_on_cran()
  if (is.null(fixture_cache$res)) fixture_cache$res <- run_fixture_dossier()
  fixture_cache$res
}

# install.packages() on Windows and macOS also reads a repository's binary index, and
# for a file:// repository a missing index is an error: the local repositories the
# tests build get an empty one, so that their source packages are installed.
# (tools::write_PACKAGES() writes no file for an empty folder.)
add_empty_binary_index <- function(repo_dir) {
  if (identical(.Platform$pkgType, "source")) return(invisible())
  bin <- utils::contrib.url(repo_dir, type = "binary")
  dir.create(bin, recursive = TRUE, showWarnings = FALSE)
  file.create(file.path(bin, "PACKAGES"))
  invisible()
}
