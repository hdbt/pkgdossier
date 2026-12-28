`%||%` <- function(x, y) if (is.null(x)) y else x

say <- function(..., quiet = FALSE) {
  if (!quiet) message(...)
}

# An error with a class of its own, so that callers and tests can tell the failure
# modes apart: pkgdossier_error_not_package, _not_on_repo, _offline, _no_scenarios.
stop_pkgdossier <- function(class, ...) {
  stop(structure(class = c(paste0("pkgdossier_error_", class), "pkgdossier_error", "error", "condition"),
                 list(message = paste0(...), call = NULL)))
}


sha256_file <- function(path) digest::digest(file = path, algo = "sha256")

# Environment for child processes: callr's safe defaults plus LANGUAGE, so that
# messages come out in one language whatever the machine's locale.
child_env <- function(language) {
  env <- callr::rcmd_safe_env()
  if (!is.null(language)) env <- c(env, LANGUAGE = language)
  env
}

# R CMD <cmd> in a child process; stops with the tail of the output on failure.
rcmd_or_stop <- function(cmd, args, wd = ".", language = "en", log = NULL, libpath = .libPaths()) {
  res <- callr::rcmd(cmd, args, wd = wd, env = child_env(language), libpath = libpath,
                     fail_on_status = FALSE, echo = FALSE, show = FALSE)
  out <- c(res$stdout, res$stderr)
  if (!is.null(log)) writeLines(out, log, useBytes = TRUE)
  if (res$status != 0L) {
    lines <- utils::tail(strsplit(paste(out, collapse = "\n"), "\n")[[1]], 25L)
    stop("R CMD ", cmd, " failed:\n", paste(lines, collapse = "\n"),
         if (!is.null(log)) paste0("\nFull output: ", normalizePath(log, winslash = "/", mustWork = FALSE)),
         call. = FALSE)
  }
  invisible(res)
}

git_available <- function() nzchar(Sys.which("git"))

git <- function(repo, ..., stop_on_error = TRUE) {
  if (!git_available()) stop("git is not on the PATH.", call. = FALSE)
  out <- suppressWarnings(system2("git", c("-C", shQuote(repo), ...), stdout = TRUE, stderr = TRUE))
  status <- attr(out, "status") %||% 0L
  if (status != 0L && stop_on_error) {
    stop("git ", paste(c(...), collapse = " "), " failed:\n", paste(out, collapse = "\n"), call. = FALSE)
  }
  if (status != 0L) return(NULL)
  as.character(out)
}

# The fields of a DESCRIPTION, as UTF-8. (Its lines are converted first: from R 4.7 on, read.dcf()
# has the code of each byte that is not UTF-8 in place of it.)
read_desc <- function(path) {
  declared <- sub("^Encoding:\\s*(.*?)\\s*$", "\\1", grep("^Encoding:", read_utf8(path), value = TRUE), perl = TRUE)
  con <- textConnection(read_utf8(path, if (length(declared)) declared[1L]), encoding = "UTF-8")
  on.exit(close(con))
  lapply(as.list(read.dcf(con)[1L, ]), to_utf8)
}

# The encoding that a package declares for its files, NULL if it declares none.
declared_encoding <- function(pkg_dir) {
  f <- file.path(pkg_dir, "DESCRIPTION")
  if (file.exists(f)) read_desc(f)$Encoding
}

# The lines of a text file, as UTF-8: those that are not are converted from other_encoding().
read_utf8 <- function(path, encoding = NULL) {
  con <- file(path, "r", encoding = "native.enc")  # that is, not converted
  on.exit(close(con))
  lines <- to_utf8(readLines(con, warn = FALSE), encoding)
  if (length(lines)) lines[1L] <- sub("^\ufeff", "", lines[1L])  # the mark some editors put at the start
  lines
}

# Whether a file has a byte that is 0, as UTF-16 has beside each ASCII character, and text of no other encoding.
looks_utf16 <- function(path) any(readBin(path, "raw", file.size(path)) == 0L)

# Writes a text file, as UTF-8 whatever the session's encoding and the user's option `encoding` are.
write_utf8 <- function(lines, path) {
  con <- file(path, "w", encoding = "native.enc")  # that is, not converted
  on.exit(close(con))
  writeLines(enc2utf8(lines), con, useBytes = TRUE)
}

to_utf8 <- function(x, encoding = NULL) {
  other <- !validUTF8(x)
  if (any(other)) x[other] <- iconv(x[other], other_encoding(encoding), "UTF-8", sub = "byte")
  Encoding(x) <- "UTF-8"
  x
}

# What text is in that is not valid UTF-8, and so not ASCII either: the encoding that is declared,
# if that is another one that R knows, or else Windows-1252 (Latin-1 and more).
other_encoding <- function(declared = NULL) {
  known <- !is.null(declared) && !grepl("^(utf-?8|latin-?1|(us-)?ascii)$", declared, ignore.case = TRUE) &&
    !is.null(tryCatch(iconv("a", declared, "UTF-8"), error = function(e) NULL))
  if (known) declared else "CP1252"
}

safe_id <- function(x) {
  x <- gsub("[^A-Za-z0-9_.-]+", "_", x)
  x[!nzchar(x)] <- "step"
  x
}

dedupe <- function(x) {
  if (!anyDuplicated(x)) return(x)
  make.unique(x, sep = "_")
}

write_rds_atomic <- function(x, path) {
  tmp <- paste0(path, ".tmp")
  saveRDS(x, tmp)
  unlink(path)
  invisible(file.rename(tmp, path))
}
