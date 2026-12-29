# Runs the scenarios under ONE installed version of a package and saves everything the
# comparison needs: console transcripts, printed values, warnings and errors with
# their classes, flattened numbers, element names, plots and timings.
#
# This file is sourced into a fresh environment inside a child R process (one per
# version and run) whose library path starts with that version's library. It uses
# only base R and evaluate, so the child loads nothing from pkgdossier itself.

`%||%` <- function(x, y) if (is.null(x)) y else x

run_version <- function(a) {
  options(width = a$width, cli.num_colors = 1, crayon.enabled = FALSE,
          cli.dynamic = FALSE, cli.unicode = FALSE)
  lib <- normalizePath(a$lib, winslash = "/", mustWork = TRUE)
  suppressPackageStartupMessages(library(a$pkg, lib.loc = lib, character.only = TRUE))
  pkg_path <- normalizePath(find.package(a$pkg), winslash = "/")
  if (!startsWith(tolower(pkg_path), tolower(lib))) {
    stop(a$pkg, " loaded from ", pkg_path, ", not from ", lib)
  }
  scenarios <- readRDS(a$scenarios)
  plotdir <- file.path(a$out, "plots")
  unlink(plotdir, recursive = TRUE)
  dir.create(plotdir, recursive = TRUE, showWarnings = FALSE)
  a$folders <- folder_spellings(a)

  desc <- utils::packageDescription(a$pkg, lib.loc = lib)
  results <- list(
    meta = list(
      label = a$label, pkg = a$pkg, pkg_version = desc$Version, pkg_path = pkg_path,
      pkg_packaged = desc$Packaged %||% NA_character_, identity = a$identity, setup = a$setup,
      scenario_hash = a$scenario_hash, r_version = R.version.string,
      packages = dep_versions(desc),
      started = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"),
      machine = paste(Sys.info()[c("sysname", "release", "machine")], collapse = " "),
      cores = parallel::detectCores(), blas = extSoftVersion()[["BLAS"]],
      functions = namespace_functions(a$pkg), api = export_signatures(a$pkg),
      language = Sys.getenv("LANGUAGE"), width = a$width, reps = a$reps, seed = a$seed,
      reseed = a$reseed %||% "step", dpi = a$dpi, run_key = a$run_key
    ),
    scenarios = list()
  )

  # The packages the scenarios' code names are loaded, not attached, before the first
  # scenario, so that the options a package sets as it loads (data.table's
  # datatable.verbose) are part of the state every scenario starts from. Loaded during
  # a scenario, a namespace stays loaded while restore_state() removes those options
  # with the scenario's own, and later scenarios can find the package broken. Each
  # load is marked in the log as a step of its own, "(preload)/<package>", so that
  # run_scenarios() stops one that hangs (step_timeout) and starts the run again
  # without it, as after one that crashes R: the step that loads it then meets the
  # problem, as it would without the preload.
  for (p in a$preload) {
    key <- paste0("(preload)/", p)
    if (key %in% c(a$timed_out, names(a$crashed), names(a$runner_failed))) next
    cat(sprintf("[%s] %s: starting\n", a$label, key))
    flush(stdout())
    try(suppressPackageStartupMessages(loadNamespace(p)), silent = TRUE)
    cat(sprintf("[%s] %s: finished\n", a$label, key))
  }
  a$lend <- TRUE
  for (sc in scenarios) results$scenarios[[sc$id]] <- run_scenario(sc, a, plotdir)
  results$meta$finished <- format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z")
  saveRDS(results, file.path(a$out, "results.rds"))
  invisible(file.path(a$out, "results.rds"))
}

# One scenario in its own environment. With `a$lend`, its S3 methods are in the global environment too
# while a step runs (see lend_methods()), and what the scenario leaves there, as source() and data()
# do, is removed after it. (Tests that run in a session of their user do without.) Vignette scenarios run from a copy of the
# baseline's vignettes folder, so code that reads files next to the vignette finds
# them. The seed is set at the start of the scenario and, with reseed = "step", again
# before every step. The random-number state is only ever set with set.seed(), never
# by assigning .Random.seed: with reseed = "scenario" timed steps are therefore not
# repeated, as nothing could put the stream back where the captured run left it.
run_scenario <- function(sc, a, plotdir) {
  # what one scenario sets must not reach the next
  state <- session_state()
  on.exit(restore_state(state), add = TRUE)
  env <- new.env(parent = globalenv())
  if (isTRUE(a$lend)) {
    had <- read_env(globalenv())
    on.exit(put_back(globalenv(), c(had$names, grep(session_names, ls(globalenv(), all.names = TRUE), value = TRUE)),
                     had$values[!grepl(session_names, names(had$values))]), add = TRUE)
  }
  if (!is.null(sc$workdir)) {
    old_wd <- setwd(file.path(a$out, "wd", sc$workdir))
    on.exit(setwd(old_wd), add = TRUE)
  }
  per_step <- !identical(a$reseed, "scenario")
  set.seed(a$seed)
  steps_out <- list()
  for (st in sc$steps) {
    rec <- list(id = st$id, kind = st$kind, label = st$label,
                code = paste(st$code, collapse = "\n"), w = st$w, h = st$h,
                note = st$note, expect_error = isTRUE(st$expect_error))
    run_it <- isTRUE(st$eval)
    if (run_it && !is.null(st$eval_expr)) {
      v <- tryCatch(eval(str2lang(st$eval_expr), env), error = function(e) TRUE)
      run_it <- !isFALSE(v)
      rec$eval_expr <- st$eval_expr
    }
    if (!run_it) {
      rec$not_run <- TRUE
      steps_out[[st$id]] <- rec
      next
    }
    # written before the step runs, so a run that hangs or crashes shows where in its log
    key <- paste0(sc$id, "/", st$id)
    if (key %in% a$timed_out) {
      # stopped by run_scenarios() for taking longer than step_timeout, in this run
      # or in this version's earlier run
      rec <- c(rec, list(transcript = character(), printed = character(), warnings = character(),
                         warning_classes = list(),
                         error = sprintf("timed out after %s s", format(a$step_timeout)),
                         error_class = c("pkgdossier_timeout", "error", "condition"),
                         elapsed = a$step_timeout, cpu = NA_real_, n_values = 0L, timed_out = TRUE))
      if (key %in% names(a$skipped_from)) {
        rec$not_started <- sprintf("not started: it timed out in %s", a$skipped_from[[key]])
      }
      steps_out[[st$id]] <- rec
      cat(sprintf("[%s] %s: timed out, not run\n", a$label, key))
      next
    }
    if (key %in% names(a$crashed)) {
      # the process died in this step on an earlier start; run_scenarios() restarted it
      rec <- c(rec, list(transcript = character(), printed = character(), warnings = character(),
                         warning_classes = list(),
                         error = sprintf("R stopped in this step: %s", a$crashed[[key]]),
                         error_class = c("pkgdossier_crash", "error", "condition"),
                         elapsed = NA_real_, cpu = NA_real_, n_values = 0L, crashed = TRUE))
      steps_out[[st$id]] <- rec
      cat(sprintf("[%s] %s: crashed on an earlier start, not run\n", a$label, key))
      next
    }
    if (key %in% names(a$runner_failed)) {
      # the runner raised an R error while capturing this step on an earlier start
      rec <- c(rec, list(transcript = character(), printed = character(), warnings = character(),
                         warning_classes = list(),
                         error = sprintf("pkgdossier could not capture this step: %s", a$runner_failed[[key]]),
                         error_class = c("pkgdossier_runner_error", "error", "condition"),
                         elapsed = NA_real_, cpu = NA_real_, n_values = 0L, crashed = TRUE))
      steps_out[[st$id]] <- rec
      cat(sprintf("[%s] %s: not captured on an earlier start, not run\n", a$label, key))
      next
    }
    timed <- isTRUE(st$time) && a$reps > 0L
    # with reseed = "scenario" later steps draw from the stream the captured run left,
    # which repeats (and reading the objects, which can force a lazy argument) would
    # move; only set.seed() is used, so the stream cannot be put back after them
    can_repeat <- timed && per_step
    cat(sprintf("[%s] %s: starting\n", a$label, key))
    flush(stdout())
    # what later steps reach and code can change in place, as the step finds it (after
    # the starting line, so that the step's time limit covers it)
    before <- if (can_repeat) checked_state(env, a)
    if (per_step) set.seed(a$seed)
    kind <- RNGkind()
    r <- capture_step(st, env, plotdir, paste0(sc$id, "__", st$id), a)
    rec <- c(rec, r)
    if (timed && !can_repeat && is.null(r$error) && !length(r$shown_errors)) {
      rec$not_repeated <- paste0("not repeated: with reseed = \"scenario\" a repeat would move the ",
                                 "random-number stream later steps draw from")
    }
    if (can_repeat && is.null(r$error) && !length(r$shown_errors)) {
      shared <- checked_state(env, a)
      why <- repeat_risk(st$code, before, shared, a)
      if (is.null(why)) {
        # each repeat starts from the state the captured run started from: the seed, set
        # again under the generator the step started with (the step may change it)
        reseed <- function() suppressWarnings(set.seed(a$seed, kind = kind[1L], normal.kind = kind[2L],
                                                       sample.kind = kind[3L]))
        tr <- time_reps(st, env, a$reps, reseed, state = shared, a = a, mark = function(i) {
          # each repeat is an execution of its own for step_timeout
          cat(sprintf("[%s] %s: repeat %d\n", a$label, key, i))
          flush(stdout())
        })
        if (is.null(tr$stopped)) rec$reps <- tr$times else why <- tr$stopped
      }
      if (!is.null(why)) rec$not_repeated <- mask_volatile(why, a)
      # the next step sets the seed again; a repeat, started from the same seed, ends
      # where the captured run ended
    }
    steps_out[[st$id]] <- rec
    cat(sprintf("[%s] %s: finished\n", a$label, key))
    cat(sprintf("[%s] %-16s %-26s %-6s %7.3fs%s\n", a$label, sc$id, st$id,
                if (is.null(r$error)) "ok" else "ERROR", r$elapsed,
                if (is.null(rec$reps)) "" else sprintf("  reps median %.3fs", stats::median(rec$reps[, "elapsed"]))))
  }
  list(id = sc$id, title = sc$title, source = sc$source, notes = sc$notes, steps = steps_out)
}

# What R itself keeps in the global environment: the state of the random numbers, and the classes and
# methods of S4 that code defines, which it also knows elsewhere. They are left as they are.
session_names <- "^[.](Random[.]seed$|requireCachedGenerics$|__)"

# Puts the S3 methods that the scenario environment `env` holds in the global environment, where R looks for
# them when a package's function calls the generic: help pages and vignettes run there when R checks
# them. The code itself runs in `env`, so that it cannot remove or lock what the runner needs. `lent` is an
# environment that holds what is lent; called again, before each expression, this follows what the code
# has defined and removed since. What the code has put in the global environment itself is left alone.
# take_back() ends it, before the runner reads the objects, for which it needs R's own methods.
lend_methods <- function(env, lent) {
  nms <- if (is.object(env)) ls(env, all.names = TRUE, sorted = FALSE) else names(env)
  nms <- nms[grepl(".", nms, fixed = TRUE)]
  if (!length(nms) && !length(lent)) return(invisible())
  # (substitute() gives the value of a variable, or the code of a lazy one, which is not evaluated)
  holds_function <- function(nm) !bindingIsActive(nm, env) && is.function(eval(call("substitute", as.name(nm), env)))
  nms <- nms[vapply(nms, holds_function, NA, USE.NAMES = FALSE)]
  # a method of what comes before one of the dots
  is_method <- function(nm) {
    dots <- gregexpr(".", nm, fixed = TRUE)[[1L]]
    for (generic in substring(nm, 1L, dots[dots > 1L] - 1L)) {
      if (is_bound(generic, env)) {
        if (holds_function(generic)) return(TRUE)
      } else if (exists(generic, envir = parent.env(env), mode = "function")) return(TRUE)
    }
    FALSE
  }
  known <- vapply(nms, function(nm) is_bound(nm, lent) || is_method(nm), NA, USE.NAMES = FALSE)
  nms <- nms[known]
  take_back(lent, setdiff(names(lent), nms))
  for (nm in nms) {
    f <- get(nm, envir = env, inherits = FALSE)
    if (is_bound(nm, lent) && identical(f, lent[[nm]])) next
    if (is_bound(nm, globalenv()) && !still_lent(nm, lent)) next
    try({
      assign(nm, f, envir = globalenv())
      assign(nm, f, envir = lent)
    }, silent = TRUE)
  }
  invisible()
}

# Removes the methods `nms` that lend_methods() has put in the global environment.
take_back <- function(lent, nms = names(lent)) {
  for (nm in nms) {
    if (still_lent(nm, lent)) try(rm(list = nm, envir = globalenv()), silent = TRUE)
    rm(list = nm, envir = lent)
  }
  invisible()
}

# Whether the global environment has the method `nm` as it was lent.
still_lent <- function(nm, lent) {
  is_bound(nm, lent) && is_bound(nm, globalenv()) && !bindingIsActive(nm, globalenv()) &&
    tryCatch(identical(get(nm, envir = globalenv(), inherits = FALSE), lent[[nm]]), error = function(e) FALSE)
}
is_bound <- function(nm, e) exists(nm, envir = e, inherits = FALSE)

# print(), called from the global environment as R itself calls it for a value at top level, so that a
# method there comes before one of a package. (It holds the function itself: the scenario can have
# defined one of that name.)
print_value <- eval(call("function", as.pairlist(alist(x = )), as.call(list(base::print, quote(x)))), globalenv())

# The parts of the session a scenario can change and a later scenario would see.
# Graphics parameters are not among them: every step draws on its own device.
# Namespaces a scenario loads stay loaded; R cannot unload them reliably.
session_state <- function() {
  list(options = options(), search = search(), palette = grDevices::palette(),
       rng_kind = RNGkind(), env = Sys.getenv(), wd = getwd())
}

restore_state <- function(s) {
  for (nm in rev(setdiff(search(), s$search))) {
    pos <- match(nm, search())
    if (!is.na(pos)) try(detach(pos = pos), silent = TRUE)
  }
  # every option the scenario added is removed, also one a package it loaded set (see
  # run_version())
  added <- setdiff(names(options()), names(s$options))
  if (length(added)) options(stats::setNames(rep(list(NULL), length(added)), added))
  options(s$options)
  grDevices::palette(s$palette)
  if (!identical(RNGkind(), s$rng_kind)) suppressWarnings(do.call(RNGkind, as.list(s$rng_kind)))
  env_added <- setdiff(names(Sys.getenv()), names(s$env))
  if (length(env_added)) Sys.unsetenv(env_added)
  do.call(Sys.setenv, as.list(s$env))
  setwd(s$wd)
  invisible()
}

# The functions in the package's namespace, exported or not: what NEWS bullets about
# a step's code can name.
namespace_functions <- function(pkg) {
  ns <- asNamespace(pkg)
  nms <- ls(ns, all.names = TRUE)
  sort(nms[vapply(nms, function(n) is.function(get(n, envir = ns)), logical(1))])
}

# Every export with, for functions, its argument names and defaults (NA for an
# argument without one): what code calling the package relies on.
export_signatures <- function(pkg) {
  ex <- sort(getNamespaceExports(pkg))
  ex <- ex[!startsWith(ex, ".__")]
  sig <- lapply(ex, function(nm) {
    obj <- tryCatch(getExportedValue(pkg, nm), error = function(e) NULL)
    if (!is.function(obj)) return(list(type = class(obj)[1L], args = character(), defaults = character()))
    fm <- if (is.primitive(obj)) formals(args(obj)) else formals(obj)
    defaults <- vapply(as.list(fm), function(v) {
      d <- paste(deparse(v, width.cutoff = 500L), collapse = " ")
      if (nzchar(d)) d else NA_character_
    }, "")
    list(type = "function", args = names(fm) %||% character(), defaults = unname(defaults))
  })
  names(sig) <- ex
  sig
}

dep_versions <- function(desc) {
  fields <- c("Depends", "Imports", "LinkingTo", "Suggests")
  txt <- paste(unlist(desc[fields]), collapse = ",")
  pk <- trimws(sub("\\(.*$", "", strsplit(txt, ",")[[1]]))
  pk <- setdiff(unique(pk[nzchar(pk)]), "R")
  # each package's own DESCRIPTION, not installed.packages(), which reads every package's
  # files; base packages are left out, and a package not installed is NA
  desc <- lapply(pk, function(p) {
    tryCatch(suppressWarnings(utils::packageDescription(p, fields = c("Version", "Priority"))), error = function(e) NA)
  })
  base <- vapply(desc, function(x) is.list(x) && identical(x$Priority, "base"), NA)
  v <- vapply(desc[!base], function(x) if (is.list(x) && !is.na(x$Version)) x$Version else NA_character_,
              character(1))
  stats::setNames(v, pk[!base])
}

# How many expressions the code has that evaluate hands to the source handler. The library
# of a snapshot can have an evaluate older than the one pkgdossier needs: before 1.0.0, it
# gives the text of the code with the first of them only, or with none.
n_expressions <- function(code, exprs = NULL) {
  if (is.expression(exprs)) return(length(exprs))
  tryCatch(length(parse(text = code, keep.source = FALSE)), error = function(e) 1L)
}

# What R says of a function that calls itself without end, in the letters that are ASCII: R has the first two
# ready from its start, in the language of the process and, on Windows, not in UTF-8.
ascii_only <- function(x) gsub("<[0-9a-f]{2}>", "", iconv(x, "UTF-8", "ASCII", sub = "byte"))
overflow_texts <- ascii_only(c(
  gettext("evaluation nested too deeply: infinite recursion / options(expressions=)?", domain = "R"),
  gettext("node stack overflow", domain = "R"), "C stack usage"))
overflow_texts <- overflow_texts[grepl("[a-z]{4}", overflow_texts)]

# R's last error message, if it is one of these, or else "".
overflow_message <- function() {
  last <- sub("\n$", "", sub("^[^:]*: ", "", utf8_safe(geterrmessage())))
  if (any(startsWith(ascii_only(last), overflow_texts))) last else ""
}

# Such an error as a list of one, if evaluate() has caught it and says nothing of it in its result `res`,
# as versions before 1.0.0 do. (R runs no calling handlers for it, by which they know of all others. A
# step that has one caught by its own try() looks the same.)
silent_overflow <- function(res, version = utils::packageVersion("evaluate")) {
  e <- structure(list(message = overflow_message(), call = NULL), class = c("stackOverflowError", "error", "condition"))
  if (nzchar(e$message) && version < "1.0.0" && !any(vapply(res, inherits, NA, "error"))) list(e)
}

# Such an error that evaluate() itself has stopped at, as a list of one; any other goes on. (It has a class of
# its own from R 4.2 on. Before that it is known by its text only.)
caught_overflow <- function(e) {
  text <- ascii_only(utf8_safe(conditionMessage(e)))
  if (inherits(e, "stackOverflowError") || any(startsWith(text, overflow_texts))) list(e) else stop(e)
}

# Run one step as a console user meets it: each top-level expression in turn, visible
# values printed, output and messages in one transcript, warnings listed separately
# (R prints them after the call), the first error stops the step. Plots go straight to
# PNG files at the step's figure size.
capture_step <- function(st, env, plotdir, stem, a) {
  pattern <- file.path(plotdir, paste0(stem, "_%02d.png"))
  grDevices::png(pattern, width = st$w, height = st$h, units = "in", res = a$dpi)
  dev <- grDevices::dev.cur()
  grDevices::dev.control(displaylist = "enable")
  on.exit(if (dev %in% grDevices::dev.list()) grDevices::dev.off(dev), add = TRUE)
  vals <- list()
  at <- integer()  # the number of the expression that shows each of them
  given <- before <- 0L  # that of the last one with a value, and how many come before the next line
  printed <- character()
  timing_shown <- FALSE
  lent <- new.env(parent = emptyenv())
  on.exit(take_back(lent), add = TRUE)
  lend <- function() if (isTRUE(a$lend)) lend_methods(env, lent)
  handler <- evaluate::new_output_handler(source = function(src, expr) {
    lend()  # (what the expressions before have defined)
    # (when one of several on a line stops, those after it have no value)
    given <<- before
    before <<- before + n_expressions(src$src, if (!missing(expr)) expr)
    src
  }, value = function(x, visible) {
    given <<- given + 1L
    if (!visible) return(invisible())
    # system.time() results differ in every run; the runner times steps itself
    if (inherits(x, "proc_time")) {
      timing_shown <<- TRUE
      return(invisible())
    }
    vals[length(vals) + 1L] <<- list(x)  # (as a list, so that NULL is kept too)
    at <<- c(at, given)
    lend()
    # (a method can return its value visibly, which capture.output() would print again)
    printed <<- c(printed, utils::capture.output(invisible(if (isS4(x)) methods::show(x) else print_value(x))))
    invisible()
  })
  # a chunk with error = TRUE goes on after an error, as knitr runs it, and shows it
  expect <- isTRUE(st$expect_error)
  if (nzchar(overflow_message())) try(stop("", call. = FALSE), silent = TRUE)  # that of an earlier step
  t0 <- proc.time()
  # (evaluate() itself stops at a function that calls itself without end)
  res <- tryCatch(evaluate::evaluate(st$code, envir = env, new_device = FALSE, stop_on_error = if (expect) 0L else 1L,
                                     output_handler = handler), error = caught_overflow)
  dt <- proc.time() - t0
  take_back(lent)
  res <- c(res, silent_overflow(res))
  # Some png devices write a blank file even when nothing is drawn; an empty display
  # list on the step's device means no plot.
  drawn <- FALSE
  if (dev %in% grDevices::dev.list()) {
    grDevices::dev.set(dev)
    drawn <- length(grDevices::recordPlot()[[1]]) > 0L
    grDevices::dev.off(dev)
  }
  stem_files <- list.files(plotdir, pattern = paste0("^", gsub(".", "\\.", stem, fixed = TRUE), "_[0-9]+\\.png$"),
                           full.names = TRUE)
  if (!drawn && length(stem_files) == 1L) unlink(stem_files)

  transcript <- character()
  warnings <- list()
  error <- NULL
  shown <- list()
  for (o in res) {
    if (inherits(o, "source") || inherits(o, "recordedplot")) next
    if (is.character(o)) {
      transcript <- c(transcript, split_lines(o))
    } else if (inherits(o, "error")) {
      if (expect && !missing_package_error(o)) {
        # an error the vignette shows its readers is part of its output; one from a
        # package that is not installed stays an error, a problem with the scenario
        transcript <- c(transcript, split_lines(paste0("Error: ", message_of(o))))
        shown[[length(shown) + 1L]] <- list(message = message_of(o), class = utf8_safe(class(o)))
      } else if (is.null(error)) {
        error <- list(message = message_of(o), class = utf8_safe(class(o)))
      }
    } else if (inherits(o, "warning")) {
      warnings[[length(warnings) + 1L]] <- list(message = message_of(o), class = utf8_safe(class(o)))
    } else if (inherits(o, "message")) {
      transcript <- c(transcript, split_lines(sub("\n$", "", message_of(o))))
    }
  }

  a$folders <- a$folders %||% folder_spellings(a)
  nulls <- vapply(vals, is.null, NA)
  rec <- list(transcript = transcript, printed = printed,
              warnings = vapply(warnings, `[[`, "", "message"),
              warning_classes = lapply(warnings, `[[`, "class"),
              error = error$message, error_class = error$class,
              shown_errors = vapply(shown, `[[`, "", "message"),
              shown_error_classes = lapply(shown, `[[`, "class"),
              elapsed = dt[["elapsed"]], cpu = dt[["user.self"]] + dt[["sys.self"]],
              n_values = length(vals), timing_shown = timing_shown,
              # (no function of the package prints a NULL)
              class = if (!all(nulls)) utf8_safe(class(vals[[max(which(!nulls))]])))
  files <- basename(stem_files[file.exists(stem_files)])
  rec$files <- files
  rec$plot_md5 <- unname(tools::md5sum(file.path(plotdir, files)))

  if (isTRUE(st$values)) {
    flat <- list()
    shapes <- list()
    struct <- character()
    capped <- character()
    read <- function(x, root, max_depth) {
      f <- flatten_values(x, root, max_depth, a)
      flat[[length(flat) + 1L]] <<- f$values
      shapes[[length(shapes) + 1L]] <<- f$shapes
      capped <<- c(capped, f$capped)
      struct <<- c(struct, struct_paths(x, root, a$skip_classes))
    }
    assigned <- assigned_names(st$code)
    assigned <- assigned[vapply(assigned, exists, logical(1), envir = env, inherits = FALSE)]
    # (an object can be an argument without a default, as formals() gives it. R stops at a variable
    # that holds one, as does get(), so objects are only passed on, out of a list)
    held <- mget(assigned, envir = env)
    same <- lapply(seq_along(vals), function(k) {
      which(vapply(seq_along(held), function(i) identical(vals[[k]], held[[i]]), NA))
    })
    # (one that is shown as well is read as deeply as what is shown)
    for (i in seq_along(held)) {
      read(held[[i]], assigned[i], if (i %in% unlist(same)) max(a$max_depth, a$assign_depth) else a$assign_depth)
    }
    # A shown value is called by the number of its expression, which is the same under both versions, also
    # where one of them hides what the other shows. compare_step() leaves out one that is an assigned object
    # (`same_as`) under both, and gives the others the names that are reported.
    for (k in seq_along(vals)) read(vals[[k]], paste0("#", at[k]), a$max_depth)
    rec$shown <- list(at = at, null = nulls, same_as = lapply(same, function(i) assigned[i]))
    rec$values <- if (length(flat)) do.call(rbind, flat) else empty_values()
    rec$shapes <- join_shapes(shapes)
    rec$struct <- struct
    rec$capped <- capped
  }
  # paths and memory addresses differ from run to run; a step that shows one would
  # be unstable
  for (f in c("transcript", "printed", "warnings", "error", "shown_errors")) rec[[f]] <- mask_volatile(rec[[f]], a)
  # print() pads strings to the longest, whose length a masked path no longer shows:
  # trailing spaces on a console line carry nothing a reader sees
  for (f in c("transcript", "printed")) rec[[f]] <- sub("[ \t]+$", "", rec[[f]])
  if (is.null(rec$values)) return(rec)
  rec$values$text <- mask_volatile(rec$values$text, a)
  mask_names(rec, a)
}

# The names in a step's record without what differs from run to run: a name can hold a path, too, as sapply()
# gives what it has read from files the names of the files. The second temporary file by which an object names
# its elements is `<tempfile>#2` in all of them, and so on. Files are counted for each object, and apart by their
# endings, so that a name which one object gains or loses changes none in another.
mask_names <- function(rec, a) {
  folders <- function(x) {
    k <- grep("[/\\\\]", x)
    if (length(k)) x[k] <- mask_folders(x[k], a)
    x
  }
  paths <- folders(rec$shapes$path)
  # the object whose names the rows have in a path: those of a column are its table's
  owner <- paths
  for (i in which(!is.na(rec$shapes$table))) owner[i] <- owner[rec$shapes$table[i]]
  # where in the names a file is that has `before` and `after` around it
  place_of <- function(before, after) {
    at <- regexpr("[$@\\[][^$@\\[]*$", before, perl = TRUE)
    object <- sub("\\[$", "", substr(before, 1L, at - 1L))
    k <- match(object, paths)
    # (one name of several, as `a|<file>` of a row, and `a,<file>` of a cell, of which the second is a column's)
    within <- sub("^.*,", ",", sub("^.*[|]", "", substring(before, pmax(at, 0L) + 1L)))
    row <- !is.na(k) & substr(before, at, at) == "[" & !startsWith(within, ",")
    object[row] <- owner[k[row]]
    ending <- sub("[^A-Za-z0-9._-].*", "", after)
    paste(object, substr(before, at, at), within, ending, sep = "\r")
  }
  volatile <- paste(volatile_names, collapse = "|")
  is_volatile <- function(x) grep("[/\\\\]|0x|file[0-9a-f]{8}", x, perl = TRUE)
  seen <- places <- character()
  masked <- function(x) {
    x <- raw <- folders(x)
    left <- is_volatile(x)
    # (one after the other, of all names at once: regmatches() takes long with thousands of them)
    while (length(left)) {
      at <- regexpr(volatile, x[left], perl = TRUE)
      hit <- which(at > 0L)
      left <- left[hit]
      end <- at[hit] + attr(at, "match.length")[hit]
      found <- substr(x[left], at[hit], end - 1L)
      after <- substring(x[left], end)
      place <- place_of(substr(raw[left], 1L, nchar(raw[left]) - nchar(after) - nchar(found)), after)
      id <- paste(place, found, sep = "\r")
      new <- !duplicated(id) & !id %in% seen
      seen <<- c(seen, id[new])
      places <<- c(places, place[new])
      n <- match(places, places)
      n <- stats::ave(n, n, FUN = seq_along)[match(id, seen)]
      x[left] <- paste0(substr(x[left], 1L, at[hit] - 1L), names(volatile_names)[2L - grepl("^0x[0-9a-fA-F]+$", found)],
                        ifelse(n > 1L, paste0("#", n), ""), after)
    }
    x
  }
  # (first the names that the objects have, which are all of them and in their order: a path can lack some)
  keys <- unlist(rec$shapes$keys)
  of <- rep(seq_along(paths), lengths(rec$shapes$keys))
  k <- is_volatile(keys)
  if (length(k)) {
    sep <- ifelse(is.na(rec$shapes$sep[of[k]]), ifelse(startsWith(keys[k], "["), "", "["), rec$shapes$sep[of[k]])
    whole <- masked(paste0(paths[of[k]], sep, folders(keys[k])))
    keys[k] <- substring(whole, nchar(masked(paths[of[k]])) + nchar(sep) + 1L)
    named <- unique(of[k])
    rec$shapes$keys[named] <- lapply(unname(split(keys, of)[as.character(named)]), number_duplicates)
  }
  rec$shapes$path <- number_duplicates(masked(paths))
  rec$values$path <- number_duplicates(masked(rec$values$path))
  for (f in c("struct", "capped")) rec[[f]] <- unique(masked(rec[[f]]))
  rec
}

# The temporary folders are this process's and that of the R session that started it
# (callr's script files live there; commandArgs() shows them).
# Memory addresses as R prints them (`<environment: 0x55e7ad2f3268>` for a formula's
# environment, `<bytecode: 0x...>`, `<pointer: 0x...>`) and as packages show them
# (data.table's address(), tracemem()'s `<0x...>`: a 0x followed by 8 to 16 hex
# digits) become 0x<address>; then the session's temporary folder becomes <tempdir>,
# the run's folder <run> and the library this version of the package is installed in
# <library> (each version has its own, so system.file() would differ between them), in
# every spelling a path can take in output (as given, normalized, with backslashes,
# with the doubled backslashes print() shows); a file name in the temporary folder with
# a run of hex digits, as tempfile() makes, also behind a number (`report_20240101_1a2b3c4d.csv`), becomes
# <tempfile>, keeping its extension,
# as does a bare name of tempfile()'s default form (`file` and 8 or more hex digits, as
# dir(tempdir()) lists them). The padding between values on a masked line is reduced to
# one space.
mask_volatile <- function(x, a) {
  if (!length(x) || !is.character(x)) return(x)
  x <- utf8_safe(x)
  orig <- x
  x <- gsub("(<[A-Za-z][A-Za-z ._]*: )0x[0-9a-fA-F]+>", "\\10x<address>>", x, perl = TRUE)
  x <- gsub("\\b0x[0-9a-fA-F]{8,16}\\b", "0x<address>", x, perl = TRUE)
  x <- mask_folders(x, a)
  x <- gsub(paste0("(<tempdir>[/\\\\]+)(?:(?:(?![0-9a-f]{6})[^/\\\\\\s'\"])*[0-9]{6,}[g-zA-Z_-][A-Za-z0-9_-]*?",
                   "(?<![0-9a-f])", volatile_digits("[a-f]*"), "|[^/\\\\\\s'\"]*?[0-9a-f]{6,})"),
            "\\1<tempfile>", x, perl = TRUE)
  x <- gsub("(?<![A-Za-z0-9_.])file[0-9a-f]{8,}(?![A-Za-z0-9_])", "<tempfile>", x, perl = TRUE)
  # print() pads columns to the longest value, whose length a masked one no longer
  # shows: on a line where something was masked, a run of spaces between values is one
  masked <- !is.na(x) & x != orig
  x[masked] <- gsub("(?<=\\S) {2,}(?=\\S)", " ", x[masked], perl = TRUE)
  x
}

# The spellings of a run's folders, the longest first, named by what stands for each. (Finding them takes
# some milliseconds: they are kept in `a$folders`.)
folder_spellings <- function(a) {
  spellings <- function(r) {
    v <- unique(c(r, normalizePath(r, winslash = "/", mustWork = FALSE),
                  normalizePath(r, winslash = "\\", mustWork = FALSE)))
    unique(c(v, gsub("\\", "\\\\", v, fixed = TRUE)))
  }
  run <- if (is.null(a$out)) character() else spellings(a$out)
  lib <- if (is.null(a$lib)) character() else spellings(a$lib)
  tmp <- unique(c(spellings(tempdir()), if (!is.null(a$host_tempdir)) spellings(a$host_tempdir)))
  roots <- c(stats::setNames(run, rep("<run>", length(run))), stats::setNames(lib, rep("<library>", length(lib))),
             stats::setNames(tmp, rep("<tempdir>", length(tmp))))
  roots <- roots[nzchar(roots)]
  roots[order(-nchar(roots))]
}

mask_folders <- function(x, a) {
  roots <- a$folders %||% folder_spellings(a)
  for (i in seq_along(roots)) x <- gsub(roots[[i]], names(roots)[i], x, fixed = TRUE)
  # the separator after a masked folder is written "/", so a masked path reads the same
  # on Windows (where tempfile() joins with a backslash) as elsewhere
  gsub("(<tempdir>|<run>|<library>)\\\\+", "\\1/", x, perl = TRUE)
}

# What differs from run to run in the names of a step's values, by which these are matched: an address,
# or the name of a temporary file up to where a path goes on (`x$<tempdir>/<tempfile>.csv$id[100001]`).
# What only looks like one there is a name of its own: a code (`0x0001F600`), and a file with a number
# (`run_0000012345`), a day (`file20240101`) or a word (`decade`) in place of tempfile()'s hex digits.
# (`word` for the letters before a number, as the last of `image20240101`)
volatile_digits <- function(word = "") {
  number <- "[0-9]{0,8}|0[0-9]*|(?:19|20)[0-9]{6}(?:[0-9]{2}){2,3}"
  sprintf("(?!%s(?:%s)(?![0-9a-f]))[0-9a-f]{6,}", word, number)
}
volatile_names <- c(
  "0x<address>" = "<[A-Za-z][A-Za-z ._]*: \\K0x[0-9a-fA-F]+(?=>)|\\b0x[0-9a-fA-F]{9,16}\\b",
  "<tempfile>" = paste0(
    "(?<=<tempdir>/)(?:file", volatile_digits(), "|(?!file[0-9a-f]{6})[^/\\\\\\s'\"$@\\[\\],|<]*?(?<![0-9a-f])",
    volatile_digits("[a-f]*"), ")|(?<![A-Za-z0-9_.])file(?=[0-9a-f]{8})", volatile_digits(), "(?![A-Za-z0-9_])"))

# Text a step outputs can hold bytes that are not valid UTF-8 (a latin1 string, raw
# bytes); they are shown as <xx> so that capture never fails on them. R's mark "bytes",
# which conditions can carry, goes too: nchar(), setdiff() and what writes the reports
# stop at a text that has it.
utf8_safe <- function(x) {
  x <- enc2utf8(as.character(x))
  Encoding(x[Encoding(x) == "bytes"]) <- "UTF-8"
  bad <- !is.na(x) & !validUTF8(x)
  if (any(bad)) x[bad] <- iconv(x[bad], "UTF-8", "UTF-8", sub = "byte")
  x
}

# A condition's message as one text: it can hold several, or none.
message_of <- function(cond) paste(utf8_safe(conditionMessage(cond)), collapse = "\n")

# library(), loadNamespace() and `::` on a package that is not installed.
missing_package_error <- function(cond) {
  inherits(cond, "packageNotFoundError") || grepl("there is no package called", message_of(cond))
}

split_lines <- function(x) {
  x <- paste(utf8_safe(x), collapse = "")
  if (!nzchar(x)) return(character())
  strsplit(sub("\n$", "", x), "\n", fixed = TRUE)[[1]]
}

# The objects that the code assigns at top level, whole or a part of them.
assigned_names <- function(code) {
  exprs <- tryCatch(parse(text = code, keep.source = FALSE), error = function(e) expression())
  out <- character()
  for (e in exprs) {
    # (x <- f()) assigns and prints
    while (is.call(e) && identical(e[[1]], as.name("(")) && length(e) == 2L) e <- e[[2]]
    if (is.call(e) && as.character(e[[1]])[1] %in% c("<-", "=", "<<-")) out <- c(out, target_name(e[[2]]))
  }
  unique(out)
}

# The object that an assignment to `x` changes: `d` for `d`, `d$fit`, `d[i, ]` and `names(d)`.
target_name <- function(x) {
  while (is.call(x) && length(x) >= 2L) x <- x[[2L]]
  if (is.name(x) || (is.character(x) && length(x) == 1L)) as.character(x) else character()
}

# Timed repeats. Each repeat runs in a throwaway child of the scenario environment, so
# a step like `x <- x + 1` does not change what later steps see, and starts from the
# random-number state the captured run started from, set by `reseed` (a function that
# calls set.seed(); NULL leaves the state alone). Output is discarded and visible
# values are not printed: the repeats time the computation. Sinks and graphics devices
# a repeat opens and leaves open, also by failing, are closed after it. A repeat that
# fails, or that changes what later steps see (an object changed in place, a binding
# made, replaced or removed in the scenario environment, an option, an environment
# variable, the working directory, the colour palette), stops the repeats and none is
# kept: they would not time what the captured run did, and more of them would change
# more. What that repeat changed is put back first, as far as R allows (see
# undo_repeat()). `state` is checked_state() after the captured run. Returns the
# timings, or NULL and why the repeats stopped.
time_reps <- function(st, env, n, reseed, mark = function(i) NULL, state = NULL, a = list()) {
  if (is.null(state)) state <- checked_state(env, a)
  if (inherits(state, "error")) {
    return(list(times = NULL, stopped = sprintf("not repeated: what it changes could not be checked (%s)",
                                                cond_text(state, a))))
  }
  exprs <- tryCatch(parse(text = st$code, keep.source = FALSE), error = function(e) expression())
  out <- matrix(NA_real_, n, 2L, dimnames = list(NULL, c("elapsed", "cpu")))
  null_con <- file(nullfile(), "w")
  on.exit(try(close(null_con), silent = TRUE), add = TRUE)
  grDevices::pdf(NULL)
  dev <- grDevices::dev.cur()
  on.exit(if (dev %in% grDevices::dev.list()) grDevices::dev.off(dev), add = TRUE)
  sess <- session_now()
  lent <- new.env(parent = emptyenv())
  on.exit(take_back(lent), add = TRUE)
  if (isTRUE(a$lend)) lend_methods(env, lent)
  stopped <- function(why) list(times = NULL, stopped = paste0(why, undo_repeat(env, state, sess, a)))
  for (i in seq_len(n)) {
    mark(i)
    tenv <- new.env(parent = env)
    if (!is.null(reseed)) reseed()
    # a step can close the device the repeats draw on
    if (!dev %in% grDevices::dev.list()) {
      grDevices::pdf(NULL)
      dev <- grDevices::dev.cur()
    }
    grDevices::dev.set(dev)
    devs <- grDevices::dev.list()
    sinks <- sink.number()
    messages_to <- sink.number(type = "message")
    sink(null_con)
    sink(null_con, type = "message")
    t0 <- proc.time()
    # tryCatch(), not try(): try() formats the message, which can warn about its bytes
    res <- tryCatch(suppressWarnings(suppressMessages({
      for (e in exprs) eval(e, tenv)
      NULL
    })), error = function(err) err)
    dt <- proc.time() - t0
    while (sink.number() > sinks) sink()
    if (messages_to == 2L) sink(type = "message") else
      try(sink(getConnection(messages_to), type = "message"), silent = TRUE)
    for (d in setdiff(grDevices::dev.list(), devs)) grDevices::dev.off(d)
    if (inherits(res, "error")) {
      return(stopped(sprintf("not timed: repeat %d failed (%s)", i, cond_text(res, a))))
    }
    out[i, ] <- c(dt[["elapsed"]], dt[["user.self"]] + dt[["sys.self"]])
    changed <- checked_changes(state, env, sess)
    if (inherits(changed, "error")) {
      return(stopped(sprintf("not timed: what repeat %d changed could not be checked (%s)", i, cond_text(changed, a))))
    }
    if (length(changed)) {
      return(stopped(sprintf("not timed: repeat %d changed %s, which later steps use", i, paths_text(changed))))
    }
  }
  list(times = out, stopped = NULL)
}

# What changed since `state` (shared_state()) and `sess` (session_now()) were taken, as
# changes_since() and session_changed() report it, or the error that gave.
checked_changes <- function(state, env, sess) {
  tryCatch(unique(c(changes_since(state, env), session_changed(sess))), error = function(e) e)
}

# What changed in the objects `state` (shared_state()) holds since it was taken: names
# of the scenario environment made, removed or bound to other objects (rebound()), the
# environments whose bindings changed, and the data.tables changed in place. The
# objects are held, so no new walk is needed: a repeat cannot have changed in place an
# object the step could not reach before, and one it made is its own.
changes_since <- function(state, env) {
  out <- rebound(state$top, read_env(env))
  for (rec in state$envs) {
    b <- read_env(rec$env)
    fn <- vapply(b$values, is.function, NA, USE.NAMES = FALSE)
    if (!same_values(rec$vals, b$values[!fn])) out[length(out) + 1L] <- rec$path
  }
  tb <- state$tables
  for (i in seq_along(tb$path)) {
    if (!identical(tb$snap[[i]], table_snapshot(tb$obj[[i]]))) out[length(out) + 1L] <- tb$path[i]
  }
  out
}

# Puts back what a stopped repeat changed, as far as R allows: the bindings of the
# scenario environment and of the environments in `state` (checked_state() after the
# captured run) as they were then, and the options, environment variables, working
# directory and colour palette as in `sess` (session_now()). A data.table changed in
# place cannot be put back, nor can a locked binding. Returns "", or what is left
# changed, which later steps see.
undo_repeat <- function(env, state, sess, a) {
  try(session_back(sess), silent = TRUE)
  try(put_back(env, state$top$names, state$top$values), silent = TRUE)
  for (rec in state$envs) try(put_back(rec$env, rec$names, c(rec$vals, rec$funs)), silent = TRUE)
  left <- checked_changes(state, env, sess)
  if (inherits(left, "error")) return("; whether all it changed was put back could not be checked")
  if (length(left)) sprintf("; %s could not be put back, and later steps see the change", paths_text(left)) else ""
}

# Binds the names in `values` (from read_env()) to those objects again where they are
# bound to others now, and removes the names bound since that are not in `keep`.
# What cannot be changed (a locked binding or environment), and a binding that could
# not be read, are left as they are. Values are passed on, not kept in a variable: one
# can be a missing argument, which R does not let a variable hold.
put_back <- function(e, keep, values) {
  added <- setdiff(ls(e, all.names = TRUE), keep)
  if (length(added)) try(rm(list = added, envir = e), silent = TRUE)
  nms <- names(values)
  now <- tryCatch(mget(nms, envir = e, ifnotfound = list(unreadable)), error = function(err) NULL)
  for (i in seq_along(values)) {
    if (identical(values[[i]], unreadable) || (!is.null(now) && identical(now[[i]], values[[i]]))) next
    try(assign(nms[i], values[[i]], envir = e), silent = TRUE)
  }
  invisible()
}

# What a repeat can change in the session besides the objects the scenario holds, of
# what restore_state() puts back after a scenario.
session_now <- function() {
  list(options = options(), env = Sys.getenv(), wd = getwd(), palette = grDevices::palette())
}

# What changed since session_now() gave `s`, written as the code that reads it.
session_changed <- function(s) {
  out <- character()
  op <- options()
  if (!identical(op, s$options)) {
    for (nm in union(names(s$options), names(op))) {
      if (!identical(op[[nm]], s$options[[nm]])) out <- c(out, sprintf("getOption(\"%s\")", nm))
    }
  }
  ev <- Sys.getenv()
  if (!identical(ev, s$env)) {
    nms <- union(names(s$env), names(ev))
    was <- unclass(s$env)[nms]
    is <- unclass(ev)[nms]
    moved <- is.na(was) != is.na(is) | (!is.na(was) & !is.na(is) & was != is)
    out <- c(out, sprintf("Sys.getenv(\"%s\")", nms[moved]))
  }
  if (!identical(getwd(), s$wd)) out <- c(out, "getwd()")
  if (!identical(grDevices::palette(), s$palette)) out <- c(out, "palette()")
  out
}

# Puts back what session_changed() reports, as restore_state() does.
session_back <- function(s) {
  if (!identical(options(), s$options)) {
    added <- setdiff(names(options()), names(s$options))
    if (length(added)) options(stats::setNames(rep(list(NULL), length(added)), added))
    options(s$options)
  }
  if (!identical(Sys.getenv(), s$env)) {
    added <- setdiff(names(Sys.getenv()), names(s$env))
    if (length(added)) Sys.unsetenv(added)
    do.call(Sys.setenv, as.list(s$env))
  }
  if (!identical(getwd(), s$wd)) try(setwd(s$wd), silent = TRUE)
  if (!identical(grDevices::palette(), s$palette)) grDevices::palette(s$palette)
  invisible()
}

# A condition's message as not_repeated shows it: valid UTF-8, paths and addresses
# masked before it is cut to one line, so that no part of a path is left unmasked.
cond_text <- function(cond, a) one_line(mask_volatile(message_of(cond), a))

# Why a timed step must not be repeated, or NULL (`before` and `after` are
# checked_state() before and after its captured run): it assigns outside its own
# environment (`<<-`, assign() into another environment); what it can reach could not
# be checked, or it can reach a data.table too large to check (reaches()); its
# captured run changed in place an object later steps use; or a
# function it called bound a name of the scenario environment to another object (with
# `<<-` in a helper defined earlier) that the step's own code does not assign. Names
# the captured run added (load(), say) are not counted, nor any name when the code
# binds names it does not show (load(), or assign() with a computed name): a repeat
# binds those in its own environment.
repeat_risk <- function(code, before, after, a = list()) {
  if (assigns_outside(code)) {
    return("not repeated: it assigns outside its own environment (`<<-` or assign()), as a repeat would again")
  }
  for (s in list(before, after)) {
    if (inherits(s, "error")) {
      return(sprintf("not repeated: what it changes could not be checked (%s)", cond_text(s, a)))
    }
  }
  big <- unique(c(before$too_large, after$too_large))
  if (length(big) && reaches(code, unique(c(before$too_large_roots, after$too_large_roots)), after$top)) {
    return(sprintf("not repeated: %s %s too large to check (a data.table over %s MB)", paths_text(big),
                   if (length(big) > 1L) "are" else "is", format(after$max_bytes / 1e6)))
  }
  changed <- changed_in_place(before, after)
  if (length(changed)) {
    return(sprintf("not repeated: it changes %s in place, which a repeat would change again", paths_text(changed)))
  }
  own <- own_assignments(code)
  moved <- if (!anyNA(own)) setdiff(rebound(before$top, after$top, added = FALSE), own)
  if (length(moved)) {
    sprintf("not repeated: a function it calls assigns %s (with `<<-`, say), as a repeat would again",
            paths_text(moved))
  }
}

# Whether code can reach what the scenario holds under `roots` (top-level names, from
# shared_state()): it names one of them, or one of the scenario's own functions,
# environments (R6 objects) or lists holding functions, any of which can reach every
# object of the scenario. A package's functions cannot, unless the code hands them
# the object. Code that does not parse is taken to reach everything.
reaches <- function(code, roots, top) {
  exprs <- tryCatch(parse(text = code, keep.source = FALSE), error = function(e) NULL)
  if (is.null(exprs)) return(TRUE)
  used <- unique(all.names(exprs))
  if (any(roots %in% used)) return(TRUE)
  own <- vapply(top$values, function(v) {
    is.function(v) || is.environment(v) || isS4(v) || (is.list(v) && any(vapply(v, is.function, NA)))
  }, NA, USE.NAMES = FALSE)
  any(names(top$values)[own] %in% used)
}

# The name a call calls: `f` for f(x) and pkg::f(x), "" for (function(x) x)(1).
call_name <- function(fn) {
  if (is.name(fn)) return(as.character(fn))
  if (is.call(fn) && length(fn) == 3L && as.character(fn[[1]])[1] %in% c("::", ":::")) return(as.character(fn[[3]]))
  ""
}

# Does the code assign outside the environment it runs in: `<<-`, or assign(),
# delayedAssign(), makeActiveBinding(), list2env(), rm() or remove() given another
# environment? A function the code only defines runs nothing and is not looked into:
# one it binds to a name, puts in a list (the methods of an R6 or Reference Class
# class, whose methods set fields with `<<-`) or gives to `$methods()`. One it passes
# on (to lapply(), as a tryCatch() handler) may run, and is.
assigns_outside <- function(code) {
  exprs <- tryCatch(parse(text = code, keep.source = FALSE), error = function(e) expression())
  found <- FALSE
  defines_function <- function(e) is.call(e) && identical(e[[1]], as.name("function"))
  walk <- function(e) {
    if (found || !is.call(e)) return(invisible())
    fn <- e[[1]]
    name <- call_name(fn)
    if (name %in% c("<-", "=") && length(e) == 3L && defines_function(e[[3]])) return(invisible())
    if (name == "list" || (is.call(fn) && length(fn) == 3L && identical(fn[[1]], as.name("$")) &&
                           identical(fn[[3]], as.name("methods")))) {
      lapply(as.list(e)[-1], function(x) if (!missing(x) && !defines_function(x)) walk(x))
      return(invisible())
    }
    args <- names(e)[-1] %||% character()
    elsewhere <- switch(name,
      "<<-" = TRUE,
      assign = , delayedAssign = any(c("envir", "pos", "assign.env") %in% args) || length(e) > 3L,
      makeActiveBinding = TRUE,
      list2env = "envir" %in% args || length(e) > 2L,
      rm = , remove = any(c("envir", "pos") %in% args),
      FALSE)
    if (isTRUE(elsewhere)) {
      found <<- TRUE
      return(invisible())
    }
    if (is.call(fn)) walk(fn)
    lapply(as.list(e)[-1], function(x) if (!missing(x)) walk(x))
    invisible()
  }
  for (e in exprs) walk(e)
  found
}

# The names the code binds itself in the environment it runs in, anywhere in it but in
# the functions it defines and in local(): the targets of assignments (the root name of
# `x$a <-`, `names(x) <-`, `x[i] <-` or `attr(x, "a") <-`), for-loop variables, and the
# names given literally to assign(), delayedAssign() and rm(). NA when it calls load()
# or data(), or gives assign() or delayedAssign() a name it computes
# (`assign(nm, value)` in a loop): those bind names the code does not show.
own_assignments <- function(code) {
  exprs <- tryCatch(parse(text = code, keep.source = FALSE), error = function(e) expression())
  out <- character()
  unknown <- FALSE
  strings <- function(x) {
    if (is.character(x)) return(x)
    if (is.call(x) && identical(x[[1L]], as.name("c"))) return(unlist(lapply(as.list(x)[-1L], strings)))
    character()
  }
  walk <- function(e) {
    if (!is.call(e)) return(invisible())
    name <- call_name(e[[1L]])
    if (name %in% c("function", "local", "quote", "bquote", "expression", "~")) return(invisible())
    args <- as.list(e)[-1L]
    tags <- names(args) %||% rep("", length(args))
    found <- switch(name,
      "<-" = , "=" = , "<<-" = , "%<>%" = target_name(e[[2L]]),
      "%<-%" = all.names(e[[2L]]),  # zeallot: c(a, b) %<-% list(1, 2)
      "for" = as.character(e[[2L]]),
      assign = , delayedAssign = {
        x <- if ("x" %in% tags) args[[match("x", tags)]] else if (any(tags == "")) args[[which(tags == "")[1L]]]
        if (is.character(x)) x[1L] else {
          unknown <<- TRUE
          character()
        }
      },
      rm = , remove = c(unlist(lapply(args[tags == ""], function(x) if (is.name(x)) as.character(x) else strings(x))),
                        if ("list" %in% tags) strings(args[[match("list", tags)]])),
      load = , data = {
        unknown <<- TRUE
        character()
      },
      character())
    out <<- c(out, found)
    lapply(args, function(x) if (!missing(x)) walk(x))
    invisible()
  }
  for (e in exprs) walk(e)
  if (unknown) NA_character_ else unique(out)
}

# shared_state(), or the error it gave, with the settings in `a` (the runner's
# arguments). Reading the objects can run code (a lazy argument, see read_env()) that
# draws random numbers. It is called only with reseed = "step", before the step sets
# the seed and before repeats that set it again, so such a draw does not reach the
# numbers a step's code draws.
checked_state <- function(env, a = list()) {
  tryCatch(shared_state(env, a$skip_classes %||% character(), max_bytes = a$state_max_bytes %||% 64e6,
                        max_objects = a$state_max_objects %||% 1e5),
           error = function(e) e)
}

# The objects later steps can reach that code can change in place, as they are now,
# and the scenario environment's own bindings (`top`, from read_env()).
# Environments (R6 and Reference Class objects among them, and the environments
# closures keep their state in) are kept with the values bound in them, shared rather
# than copied: R copies a value before changing it while another reference holds it,
# so a value replaced or changed shows as a different value. data.tables, which their
# package changes in place, are serialized, without the index a first filter adds (a
# later filter only reuses it); one larger than `max_bytes` is listed in `too_large`
# instead, as too costly to compare, with the top-level names it was found under in
# `too_large_roots`. Environments and data.tables are matched between
# two states by identity (`index`, `tables$index`), wherever they are found, so that a
# new name for one (`alias <- counter`) cannot hide a change, and an object put in the
# place of another (`dt <- dt[...]`, even when equal to it) is not taken for it.
# Functions are not compared: R compiles a function into its own closure on its first
# calls, and a Reference Class object copies a method into itself on its first use,
# neither of which changes what a step sees. The objects are found among the scenario's
# top-level objects and inside plain lists, S4 slots, attributes and such
# environments, down to depth 3. Active bindings are not read; objects of
# `skip_classes` (plots, model fits; data.tables apart), data frames and the global,
# package and namespace environments are not looked into. Looking at more than
# `max_objects` bindings and objects is an error: what a step changes then could not
# be checked in good time.
shared_state <- function(env, skip_classes = character(), max_bytes = 64e6, max_objects = 1e5) {
  # what this call collects: the functions that collect it are defined once, at the
  # top level, as R compiles a function anew for each call that creates it
  cx <- new.env(parent = emptyenv())
  cx$env <- env
  cx$skip <- skip_classes
  cx$max_bytes <- max_bytes
  cx$max_objects <- max_objects
  cx$left <- max_objects
  # records by number: a list held here would be copied as each one is added
  cx$envs <- new.env(hash = TRUE, parent = emptyenv())
  cx$n_envs <- 0L
  cx$index <- obj_index()
  cx$tables <- new.env(hash = TRUE, parent = emptyenv())
  cx$n_tables <- 0L
  cx$tindex <- if (has_hashtab) obj_index()
  cx$too_large <- character()
  cx$too_large_roots <- character()
  top <- read_env(env, sorted = TRUE)
  spend(cx, length(top$names))
  nms <- names(top$values)
  for (i in can_hold(top$values)) {
    cx$root <- nms[i]
    visit(top$values[[i]], nms[i], 0L, cx)
  }
  envs <- unname(mget(as.character(seq_len(cx$n_envs)), envir = cx$envs))
  tables <- unname(mget(as.character(seq_len(cx$n_tables)), envir = cx$tables))
  list(top = top, envs = envs, index = cx$index,
       tables = list(path = vapply(tables, `[[`, "", "path"), obj = lapply(tables, `[[`, "obj"),
                     snap = lapply(tables, `[[`, "snap"), index = cx$tindex),
       too_large = cx$too_large, too_large_roots = unique(cx$too_large_roots), max_bytes = max_bytes)
}

# For shared_state(): `k` more bindings and objects looked at, an error past the cap.
spend <- function(cx, k) {
  cx$left <- cx$left - k
  if (cx$left < 0) {
    stop(sprintf("it can reach more than %s objects", format(cx$max_objects, scientific = FALSE)), call. = FALSE)
  }
}

# Which of `values` can hold an environment or a data.table (lists, functions,
# environments, S4 objects, objects with attributes), the functions (`fn`) last: an
# environment that both an object and a function lead to is found at the object's,
# plainer path.
can_hold <- function(values, fn = vapply(values, is.function, NA, USE.NAMES = FALSE)) {
  can <- vapply(values, function(v) is.recursive(v) || isS4(v) || !is.null(attributes(v)), NA, USE.NAMES = FALSE)
  c(which(can & !fn), which(fn))
}

# Environments shared_state() does not look into: the scenario's own (its bindings are
# `top`), the global and base environments, namespaces, and the environments on the
# search path (attached packages). A `name` attribute alone does not make one.
system_env <- function(e, cx) {
  if (identical(e, cx$env) || identical(e, globalenv()) || identical(e, emptyenv()) ||
      identical(e, baseenv()) || isNamespace(e)) return(TRUE)
  nm <- attr(e, "name", exact = TRUE)
  is.character(nm) && length(nm) == 1L && nm %in% search() && identical(as.environment(nm), e)
}

# shared_state()'s walk: records the environments and data.tables `x` holds, at `path`.
visit <- function(x, path, depth, cx) {
  if (depth > 3L) return(invisible())
  if (inherits(x, "data.table")) return(visit_table(x, path, cx))
  if (inherits(x, cx$skip)) return(invisible())
  if (is.function(x)) {
    e <- environment(x)
    if (!is.null(e)) visit_env(e, path, depth, cx, " (its environment)")
    return(invisible())
  }
  if (is.environment(x)) {
    # a Reference Class object is an S4 object holding its environment
    visit_env(if (typeof(x) == "environment") x else as.environment(x), path, depth, cx)
    return(invisible())
  }
  if (is.data.frame(x)) return(invisible())
  if (is.list(x) && length(x)) {
    # elements that can hold an environment or a data.table; not plain vectors with
    # attributes, which a long list can hold many of
    look <- which(vapply(x, is.recursive, NA, USE.NAMES = FALSE) | vapply(x, isS4, NA, USE.NAMES = FALSE))
    spend(cx, length(look))
    nms <- utf8_safe(names(x))
    for (i in look) {
      el <- if (!is.na(nms[i]) && nzchar(nms[i])) paste0(path, "$", nms[i]) else
        paste0(path, "[[", i, "]]")
      visit(x[[i]], el, depth + 1L, cx)
    }
  }
  # S4 slots, which R keeps as attributes, and other attributes
  at <- attributes(x)
  at <- at[!names(at) %in% c("names", "dim", "dimnames", "class", "row.names", "levels", "tsp", "comment",
                             "srcref", "srcfile", "wholeSrcref")]
  for (k in seq_along(at)) {
    if (!is.recursive(at[[k]]) && !isS4(at[[k]]) && is.null(attributes(at[[k]]))) next
    spend(cx, 1L)
    nm <- names(at)[k]
    visit(at[[k]], if (isS4(x)) paste0(path, "@", nm) else sprintf("attr(%s, \"%s\")", path, nm), depth + 1L, cx)
  }
  invisible()
}

# An environment is looked at once, however many functions share it (the methods of an
# R6 object, the functions of a package); one not looked into (system_env()) is noted
# under 0. `suffix` is added to `path` for one that is recorded.
visit_env <- function(e, path, depth, cx, suffix = "") {
  if (!is.na(cx$index$get(e))) return(invisible())  # a cycle, or seen before
  if (system_env(e, cx)) {
    cx$index$set(e, 0L)
    return(invisible())
  }
  path <- paste0(path, suffix)
  b <- read_env(e)
  spend(cx, 1L + length(b$names))
  fn <- vapply(b$values, is.function, NA, USE.NAMES = FALSE)
  n <- cx$n_envs <- cx$n_envs + 1L
  assign(as.character(n), list(env = e, path = path, names = b$names, vals = b$values[!fn], funs = b$values[fn]),
         envir = cx$envs)
  cx$index$set(e, n)
  nms <- names(b$values)
  # a function bound here is visited for the environment it keeps its state in
  for (i in can_hold(b$values, fn)) visit(b$values[[i]], paste0(path, "$", nms[i]), depth + 1L, cx)
}

visit_table <- function(x, path, cx) {
  k <- if (!is.null(cx$tindex)) cx$tindex$get(x) else NA_integer_
  if (!is.na(k)) {  # found before, under another name
    if (k == 0L) cx$too_large_roots <- c(cx$too_large_roots, cx$root)
    return(invisible())
  }
  spend(cx, 1L)
  if (as.numeric(utils::object.size(x)) > cx$max_bytes) {
    cx$too_large <- c(cx$too_large, path)
    cx$too_large_roots <- c(cx$too_large_roots, cx$root)
    if (!is.null(cx$tindex)) cx$tindex$set(x, 0L)
    return(invisible())
  }
  n <- cx$n_tables <- cx$n_tables + 1L
  assign(as.character(n), list(path = path, obj = x, snap = table_snapshot(x)), envir = cx$tables)
  if (!is.null(cx$tindex)) cx$tindex$set(x, n)
  invisible()
}

# A data.table's contents, serialized without the index a first filter adds, with the
# environments it holds left out, and with its attributes in the order of their names:
# an equal table R made with them in another order (`dt[order(x)]` on a keyed table
# already in that order) gives the same snapshot. The row names are read as R keeps
# them, so that they are not expanded to one number per row.
table_snapshot <- function(x) {
  rows <- .row_names_info(x, 0L)
  attr(x, "row.names") <- NULL
  attr(x, "index") <- NULL
  at <- attributes(x)
  attributes(x) <- NULL
  serialize(list(x, at[order(names(at), method = "radix")], rows), NULL,
            refhook = function(e) "pkgdossier:environment")
}

# What a binding that could not be read holds in a state.
unreadable <- structure(list(), class = "pkgdossier_unreadable")

# An environment's bindings: `names`, every name bound in it, and `values`, the values
# of those that are not active bindings (which are not called), shared rather than
# copied. Reading a promise forces it: an argument a closure has not used yet is
# evaluated now. When one fails (a default that stops), the values are read one at a
# time, so that only that one is left out, as `unreadable`; R warns as it forces such a
# promise again, which says nothing about the step. The names come in the order R
# keeps them, which can change only as names are added or removed (same_values()
# matches values by name), or, `sorted`, in C's order: shared_state() sorts the
# scenario's own names, so that the paths it gives do not depend on how R stores
# them, but not those of every environment it reads, which would take time. names()
# is faster than ls(), but a class (an R6 object's) can give it a method.
read_env <- function(e, sorted = FALSE) {
  nms <- if (is.object(e)) ls(e, all.names = TRUE, sorted = FALSE) else names(e)
  if (sorted && length(nms) > 1L) nms <- sort(nms, method = "radix")
  active <- vapply(nms, bindingIsActive, NA, env = e, USE.NAMES = FALSE)
  plain <- nms[!active]
  values <- tryCatch(suppressWarnings(mget(plain, envir = e)), error = function(err) NULL)
  if (is.null(values)) {
    values <- lapply(plain, function(nm) {
      tryCatch(suppressWarnings(get(nm, envir = e, inherits = FALSE)), error = function(err) unreadable)
    })
    names(values) <- plain
  }
  list(names = nms, values = values)
}

# Objects looked up by identity (the object itself, not one equal to it) in constant
# time, in a hash table where R has one (4.2.0 and later). Before that, environments
# are keyed by their addresses, and other objects cannot be looked up: obj_index() is
# then used for environments only.
obj_index <- function() {
  if (has_hashtab) {
    h <- utils::hashtab("address")
    gethash <- utils::gethash
    sethash <- utils::sethash
    return(list(get = function(x) gethash(h, x, NA_integer_), set = function(x, i) sethash(h, x, i)))
  }
  h <- new.env(hash = TRUE, parent = emptyenv())
  list(get = function(e) h[[format.default(e)]] %||% NA_integer_,
       set = function(e, i) assign(format.default(e), i, envir = h))
}
has_hashtab <- getRversion() >= "4.2.0"

# Names of the scenario environment bound to other objects in `now` than in `then`
# (both from read_env()) and, with `added`, those bound in only one of them.
rebound <- function(then, now, added = TRUE) {
  common <- intersect(names(then$values), names(now$values))
  i <- match(common, names(then$values))
  j <- match(common, names(now$values))
  same <- vapply(seq_along(common), function(k) identical(then$values[[i[k]]], now$values[[j[k]]]), NA)
  out <- common[!same]
  if (added) out <- c(setdiff(now$names, then$names), setdiff(then$names, now$names), out)
  out
}

# Paths whose object is the one it was and whose contents changed: an environment or a
# data.table found again by identity, wherever it is now (not one put in its place, as
# `dt <- dt[...]` does). Before R 4.2.0 a data.table is looked for at the same path, and
# taken for the same object when it is identical() to it. `before` and `after` are
# shared_state() results; the paths are those in `before`.
changed_in_place <- function(before, after) {
  out <- character()
  for (b in before$envs) {
    j <- after$index$get(b$env)
    if (!is.na(j) && j > 0L && !same_values(b$vals, after$envs[[j]]$vals)) out[length(out) + 1L] <- b$path
  }
  bt <- before$tables
  for (i in seq_along(bt$path)) {
    j <- if (!is.null(after$tables$index)) after$tables$index$get(bt$obj[[i]]) else {
      k <- match(bt$path[i], after$tables$path)
      if (!is.na(k) && identical(bt$obj[[i]], after$tables$obj[[k]])) k else NA_integer_
    }
    if (!is.na(j) && j > 0L && !identical(bt$snap[[i]], after$tables$snap[[j]])) out[length(out) + 1L] <- bt$path[i]
  }
  out
}

# Whether two lists of an environment's values (from read_env()) hold the same objects
# under the same names, in whatever order.
same_values <- function(x, y) {
  identical(x, y) || (length(x) == length(y) && identical(x, y[names(x)]))
}

paths_text <- function(p, max = 3L) {
  shown <- paste0("`", utils::head(p, max), "`", collapse = ", ")
  if (length(p) > max) sprintf("%s and %d more", shown, length(p) - max) else shown
}

one_line <- function(s, n = 100L) {
  s <- gsub("\\s+", " ", trimws(s))
  if (nchar(s) > n) paste0(substr(s, 1L, n - 3L), "...") else s
}

empty_values <- function() {
  data.frame(path = character(), value = numeric(), text = character(), stringsAsFactors = FALSE)
}

# Data-frame rows are keyed by a unique character column where there is one, so a
# reordered table still compares row by row. The attribute `column` says which one it is. (One text can
# be missing: the row's key is `<NA>` then, as R prints it.)
row_keys <- function(df) {
  # (by their places, as a column can have no name, or that of an argument of paste(); one that is
  # a matrix has several texts for a row)
  chr <- which(vapply(df, function(v) (is.character(v) || is.factor(v)) && length(v) == nrow(df), logical(1),
                      USE.NAMES = FALSE))
  keys <- lapply(chr, function(j) text_of(df[[j]]))
  for (i in seq_along(keys)) {
    k <- ifelse(is.na(keys[[i]]), "<NA>", keys[[i]])
    if (!anyDuplicated(k)) return(structure(k, column = chr[i]))
  }
  if (length(keys) > 1L) {
    k <- do.call(paste, c(keys, sep = "|"))
    if (!anyDuplicated(k)) return(k)
  }
  rn <- utf8_safe(rownames(df))
  if (length(rn) && !identical(rn, as.character(seq_len(nrow(df))))) return(rn)
  as.character(seq_len(nrow(df)))
}

# Every number and short string inside an object, keyed by its path (`values`), and the
# class, size and names of every object met on the way (`shapes`, see join_shapes()).
# Walks lists, data frames, matrices, S4 slots and S7 properties, but no other attributes; of
# the classes in a$skip_classes it notes the class only. Reports what it did not walk because
# of the caps (the shape of what is over a size cap is noted all the same).
flatten_values <- function(x, root, max_depth, a) {
  paths <- character()
  vals <- numeric()
  txts <- character()
  capped <- character()
  deeper <- 0L
  s_path <- character()
  s_class <- character()
  s_size <- character()
  s_sep <- character()
  s_keys <- list()
  s_table <- integer()
  # the elements of the vector `v` at `path`, which are to be called `p`, noting those not compared:
  # strings that are too long, and all where the class has another length than it has values
  add <- function(p, v, path) {
    cells <- vector_cells(v, a)
    n <- length(cells$value)
    long <- sum(cells$text %in% long_string())
    if (long) cap("%s: %d string(s) of more than 120 characters", label(path), long)
    if (n && n != length(p)) cap("%s: %s in an object of length %d", label(path), count_text(n, "value"), length(p))
    if (!n || n != length(p)) return(invisible())
    at <- length(paths) + seq_along(p)
    paths[at] <<- p
    vals[at] <<- cells$value
    txts[at] <<- cells$text
    invisible()
  }
  # (gives the object's number, which is `table` for the columns of a table)
  shape <- function(x, path, size = NA_character_, keys = NULL, sep = NA_character_, table = NA_integer_) {
    n <- length(s_path) + 1L
    s_path[n] <<- label(path)
    s_class[n] <<- shape_class(x)
    s_size[n] <<- size
    s_sep[n] <<- sep
    s_keys[n] <<- list(if (length(keys)) number_duplicates(as.character(keys)))
    s_table[n] <<- table
    n
  }
  # (names go through utf8_safe(), and elements are read by their place: a name can hold
  # any bytes)
  join <- function(path, nm, sep = "$") if (nzchar(path)) paste0(path, sep, nm) else paste0(nm)
  element <- function(path, nm, sep = "$") if (startsWith(nm, "[[")) paste0(path, nm) else join(path, nm, sep)
  label <- function(path) if (nzchar(path)) path else "(value)"
  cap <- function(...) capped <<- c(capped, sprintf(...))
  # (system.time() and proc.time() results differ in every run; the runner times steps itself. An object of
  # S4 or S7 that extends a function has slots or properties, but those of a generic, of what setClass()
  # returns or of a class of S7 are only what makes them)
  class_only <- function(x) {
    is.null(x) || is.function(x) && !(is_s4_or_s7(x) && !inherits(x, "S7_class") &&
                                        !identical(attr(class(x), "package"), "methods")) ||
      is.environment(x) || is.language(x) || inherits(x, c(a$skip_classes, "proc_time"))
  }
  # (the names in an object that can have some, but is not looked into, are not known)
  unread <- function(x) if (is.environment(x) || inherits(x, a$skip_classes)) NA
  # A column of a table, which is number `table` of the objects and at `depth`. `key` has the names
  # of the table's rows, NULL where only the shape is noted.
  column <- function(v, path, key, table, depth) {
    if (class_only(v)) {
      shape(v, path, keys = unread(v), table = table)
    } else if (is_table(v)) {
      # (its columns have the same rows)
      n <- shape(v, path, table = table)
      if (depth < max_depth) columns(v, path, key, n, depth + 1L) else deeper <<- deeper + 1L
    } else if (is_s4_or_s7(v)) {
      shape(v, path, keys = part_names(v), sep = "@", table = table)
      if (length(key)) parts(parts_of(v), path, "@", key, depth)
    } else {
      # a matrix has `k` values for each row, and where `k` is not 1 they are told apart: `m[a,2]`
      d <- attr(v, "dim", exact = TRUE)
      k <- prod(d[-1L])
      nms <- if (length(d) == 2L) colnames(v)
      shape(v, path, size = if (length(d) > 1L) count_text(k, "column") else NA_character_,
            keys = if (!is.null(nms)) sprintf("[,%s]", utf8_safe(nms)), table = table)
      if (k == 0 || !length(key)) return(invisible())
      cell <- if (k == 1) key else paste(rep(key, each = k), utf8_safe(nms %||% seq_len(k)), sep = ",")
      at <- by_row(length(key), k)
      if (!is_list(v)) {
        add(sprintf("%s[%s]", path, cell), if (k == 1) v[at] else cells_at(v, at), path)
      } else if (in_elements(v, length(at))) {
        v <- unclass(v)[at]
        for (i in seq_along(at)) walk(v[[i]], sprintf("%s[[%s]]", path, cell[i]), depth + 1L)
      } else {
        parts(unclass(v), path, "$", key, depth)
      }
    }
    invisible()
  }
  # What a column is made of, as the slots of an S4 object: read like a column where it has a value
  # for each row.
  parts <- function(x, path, sep, key, depth) {
    nms <- element_names(x)
    for (i in seq_along(x)) {
      p <- element(path, nms[i], sep)
      if (NROW(x[[i]]) == length(key)) column(x[[i]], p, key, NA_integer_, depth) else walk(x[[i]], p, depth)
    }
  }
  # (of the column `named` that the rows are keyed by, only the shape is noted: its text is in every path)
  columns <- function(x, path, key, table, depth, named = NULL) {
    x <- unclass(x)
    path <- column_paths(path, names(x) %||% character(length(x)))
    for (j in seq_along(path)) column(x[[j]], path[j], if (!j %in% named) key, table, depth)
  }
  walk <- function(x, path, depth) {
    if (depth > max_depth) {
      if (!class_only(x)) deeper <<- deeper + 1L
      return(invisible())
    }
    if (class_only(x)) {
      shape(x, path, size = if (is.data.frame(x)) count_text(nrow(x), "row") else NA_character_, keys = unread(x))
      return(invisible())
    }
    if (is_s4_or_s7(x)) {
      shape(x, path, keys = part_names(x), sep = "@")
      x <- parts_of(x)
      for (i in seq_along(x)) walk(x[[i]], join(path, names(x)[i], "@"), depth + 1L)
      return(invisible())
    }
    if (is_table(x)) {
      n <- if (is.data.frame(x)) nrow(x) else NROW(unclass(x)[[1L]])
      small <- n <= a$max_rows
      key <- if (small && n > 0L) (if (is.data.frame(x)) row_keys(x) else as.character(seq_len(n)))
      if (!small) cap("%s: data frame with %d rows (cap %d)", label(path), n, a$max_rows)
      table <- shape(x, path, size = count_text(n, "row"), keys = if (small) key else NA)
      columns(x, path, as.vector(key), table, depth, attr(key, "column"))
      return(invisible())
    }
    if (is_list(x)) {
      # (the elements as they are stored: the methods of a class can give others, as person()'s, of
      # which each one's only element is itself. But its size is the one that dim() or length() gives)
      v <- unclass(x)
      nms <- element_names(v)
      shape(x, path, size = tryCatch(size_text(x, dim(x)), error = function(e) size_text(v)),
            keys = if (!all(startsWith(nms, "[["))) nms, sep = "$")
      for (i in seq_along(v)) walk(v[[i]], element(path, nms[i]), depth + 1L)
      return(invisible())
    }
    # (by the attribute, as dim() and names() can have methods: with the package proxy loaded, those
    # of a `dist` say it is a square matrix)
    if (length(attr(x, "dim", exact = TRUE)) == 2L) {
      small <- length(x) <= a$max_cells  # (a survival object has as many elements as times)
      rn <- if (!is.null(rownames(x))) utf8_safe(rownames(x))
      cn <- if (!is.null(colnames(x))) utf8_safe(colnames(x))
      keys <- c(if (!is.null(rn)) sprintf("[%s,]", rn), if (!is.null(cn)) sprintf("[,%s]", cn))
      shape(x, path, size = size_text(x), keys = if (small || is.null(keys)) keys else NA)
      if (!small) {
        cap("%s: %d x %d matrix (cap %d cells)", label(path), nrow(x), ncol(x), a$max_cells)
        return(invisible())
      }
      add(sprintf("%s[%s,%s]", path, rep(rn %||% seq_len(nrow(x)), each = ncol(x)),
                  rep(cn %||% seq_len(ncol(x)), nrow(x))), cells_at(x, by_row(nrow(x), ncol(x))), path)
      return(invisible())
    }
    n <- length(x)
    small <- n <= a$max_length
    nms <- names(if (is.atomic(x)) unclass(x) else x)
    if (!is.null(nms)) nms <- ifelse(is.na(nms) | !nzchar(nms), seq_len(n), utf8_safe(nms))
    shape(x, path, size = size_text(x), keys = if (small || is.null(nms)) nms else NA)
    if (!small) {
      cap("%s: vector of length %d (cap %d)", label(path), n, a$max_length)
      return(invisible())
    }
    add(if (n == 1L && is.null(nms)) label(path) else sprintf("%s[%s]", path, nms %||% seq_len(n)), x, path)
    invisible()
  }
  walk(x, root, 0L)
  if (deeper) {
    cap("%s: %s nested deeper than %s", label(root), count_text(deeper, "element"), count_text(max_depth, "level"))
  }
  list(values = data.frame(path = number_duplicates(paths), value = vals, text = txts,
                           stringsAsFactors = FALSE),
       shapes = list(path = number_duplicates(s_path), class = s_class, size = s_size, sep = s_sep, keys = s_keys,
                     table = s_table),
       capped = capped)
}

# A data frame, or a vector of records of vctrs or wk, which is stored as one of its fields.
is_table <- function(x) is.data.frame(x) || inherits(x, c("vctrs_rcrd", "wk_rcrd"))

# A list of elements that are compared each for itself. Dates and times and package versions
# can be stored as lists, too, and are compared as text.
is_list <- function(x) is.list(x) && !inherits(x, c("POSIXlt", "numeric_version"))

is_s4_or_s7 <- function(x) isS4(x) || inherits(x, "S7_object")

# The names of an S4 object's slots or an S7 object's properties. (Of the definition of a class,
# slotNames() gives the slots that its objects have. An object from a file can lack slots that its
# class has got since.)
part_names <- function(x) {
  if (inherits(x, "S7_object")) return(s7_properties(x))
  nms <- methods::slotNames(if (methods::is(x, "classRepresentation")) class(x) else x)
  has <- function(s) tryCatch({
    methods::slot(x, s)
    TRUE
  }, error = function(e) FALSE)
  nms[vapply(nms, has, NA)]
}

# The slots, or the stored properties, by their names, and as `.data` what an S7 object holds beside
# those, where its class extends one of vectors, lists or tables. An S4 object has it in the slot
# `.Data`, but without the names of the elements, or of the rows and columns, which it gets here.
parts_of <- function(x) {
  nms <- part_names(x)
  if (!inherits(x, "S7_object")) {
    out <- stats::setNames(lapply(nms, function(s) methods::slot(x, s)), nms)
    if (!".Data" %in% nms) {
      # (that of a class of S3, as Date, is no slot)
      if (".S3Class" %in% nms && typeof(x) != "S4") {
        out$.Data <- tryCatch(methods::S3Part(x, strictS3 = TRUE), error = function(e) NULL)
      }
      return(out)
    }
    own <- attr(x, "names", exact = TRUE)
    table <- if (is.data.frame(x)) tryCatch(methods::S3Part(x, strictS3 = TRUE), error = function(e) NULL)
    if (!is.null(table)) {
      out$.Data <- table
      out[c("names", "row.names", ".S3Class")] <- NULL
    } else if (length(own) && length(own) == length(out$.Data)) {
      names(out$.Data) <- own
      out$names <- NULL
    }
    return(out)
  }
  at <- attributes(x)
  # (a property that is NULL has no attribute, as one that is computed can have none)
  defined <- attr(at$S7_class, "properties")
  computed <- function(s) is.list(defined[[s]]) && is.function(defined[[s]]$getter)
  nms <- nms[nms %in% names(at) | !vapply(nms, computed, NA)]
  out <- stats::setNames(lapply(nms, function(s) at[[s]]), nms)
  if (!is.atomic(x) && !is.list(x)) return(out)
  attributes(x) <- at[setdiff(names(at), c(nms, "class", "S7_class"))]
  of <- attr(at$S7_class, "parent")
  while (inherits(of, "S7_class")) of <- attr(of, "parent")
  if (inherits(of, "S7_S3_class")) class(x) <- unclass(of)$class
  c(out, list(.data = x))
}

# The names of a list's elements as they are in paths: `[[2]]` for one that has none.
element_names <- function(x) {
  nms <- utf8_safe(names(x))[seq_along(x)]
  unnamed <- is.na(nms) | !nzchar(nms)
  nms[unnamed] <- paste0("[[", seq_along(x), "]]")[unnamed]
  nms
}

# Whether a list has an element for each of `n` values. One with a class can have a list of fields in
# place of that, of each of which `[` takes a part.
in_elements <- function(x, n) {
  first <- function() tryCatch(length(unclass(x[1L])), error = function(e) 1L)
  length(unclass(x)) == n && (!is.object(x) || n == 0L || first() == 1L)
}

# The places of the elements of a matrix of `n` rows and `k` columns, row by row.
by_row <- function(n, k) as.vector(t(matrix(seq_len(n * k), n, k)))

# The elements of a matrix at the places `at`, as a vector. Dates and the like stay what they are.
cells_at <- function(x, at) {
  v <- as.vector(x)[at]
  own <- intersect(names(attributes(x)), c("class", "units", "tzone"))
  if (inherits(x, date_classes)) attributes(v) <- attributes(x)[own]
  v
}

# The paths of the columns `nms` of a table at `path`. One without a name is called so: a rule with
# an empty path would match any.
column_paths <- function(path, nms) {
  nms <- paste0(utf8_safe(nms))
  nms[!nzchar(nms)] <- "(no name)"
  if (nzchar(path)) sprintf("%s$%s", path, nms) else nms
}

# The shapes of a step's objects, joined. As parallel vectors: where each object is
# (`path`), its class, its size (NA where it has none to compare) and its names, the
# keys of its rows or the names of its slots (`keys`, NULL without any, NA where they are
# not recorded, as over a size cap). `sep` is what joins a key to the path in
# struct_paths() ("$" or "@"), NA where keys are no elements. `table` is, for a column of a
# table, the table's place in these vectors, NA for other objects.
join_shapes <- function(shapes) {
  none <- list(path = character(), class = character(), size = character(), sep = character(), keys = list(),
               table = integer())
  before <- cumsum(c(0L, vapply(shapes, function(s) length(s$path), 0L)))
  for (i in seq_along(shapes)) shapes[[i]]$table <- shapes[[i]]$table + before[i]
  out <- do.call(Map, c(list(f = c), list(none), shapes))
  out$path <- number_duplicates(out$path)
  out
}

# An object's class, as text. Whole numbers stored as integers or doubles are not told
# apart. A plain vector of nothing but NA is logical whatever it stands for, and marked
# so that shape_diff() can take it for a vector of another class.
shape_class <- function(x) {
  if (is.logical(x) && !is.object(x) && is.null(dim(x)) && all(is.na(x))) return("logical (NA)")
  cl <- utf8_safe(class(x))
  cl[cl == "integer"] <- "numeric"
  paste(cl, collapse = "/")
}

count_text <- function(n, what) sprintf("%d %s%s", n, what, if (n == 1L) "" else "s")

size_text <- function(x, d = attr(x, "dim", exact = TRUE)) {
  if (length(d) > 1L) paste(d, collapse = " x ") else sprintf("length %d", length(x))
}

# What stands for a string of more than 120 characters: such strings are not compared
# with each other, only told from shorter ones. R/compare.R has the same text.
long_string <- function() "<more than 120 characters>"

# Dates, months and quarters of zoo, times, clock times of data.table and time differences are stored
# as numbers, of which one is so near to the next that it can be the same within `tol`.
date_classes <- c("Date", "yearmon", "yearqtr", "POSIXct", "ITime", "difftime")

# The elements of a vector as they are compared: numbers (and logicals) as numbers,
# strings, factors, dates, times and package versions as text. Types compared by their shape
# only give no elements: complex and raw vectors, and time differences, which like
# system.time() results are mostly how long something took. (`a` are the runner's arguments.)
vector_cells <- function(v, a = list()) {
  # (is.numeric() is FALSE for some classes of numbers)
  if (is.logical(v) || typeof(v) %in% c("integer", "double") && !inherits(v, c("factor", date_classes))) {
    # (a class of vctrs can have no conversion to numbers)
    v <- tryCatch(as.numeric(v), error = function(e) as.numeric(unclass(v)))
    return(list(value = v, text = rep(NA_character_, length(v))))
  }
  text <- tryCatch({
    if (inherits(v, "Date")) {
      clock_masked(format(v, "%Y-%m-%d"), v, "<today>")
    } else if (inherits(v, "POSIXt")) {
      v <- as.POSIXct(v)
      clock_masked(format(v, "%Y-%m-%d %H:%M:%S %Z"), v, "<now>")
    } else if (inherits(v, c("yearmon", "yearqtr", "ITime"))) {
      period_text(v)
    } else if (is.character(v) || is.factor(v) || inherits(v, "numeric_version")) {
      text_of(v)
    }
  }, error = function(e) NULL)
  is_long <- function() !is.na(text) & nchar(text) > 120L
  # (a path counts as it is recorded, without the folder of the library or the temporary one)
  k <- which(is_long() & grepl("[/\\\\]", text))
  if (length(k)) {
    k <- k[Reduce(`|`, lapply(a$folders %||% folder_spellings(a), grepl, text[k], fixed = TRUE))]
    text[k] <- mask_volatile(text[k], a)
  }
  text[is_long()] <- long_string()
  list(value = rep(NA_real_, length(text)), text = as.character(text))
}

# Strings, factors and package versions as text. (A class of vctrs can have no conversion to it.)
text_of <- function(v) utf8_safe(tryCatch(as.character(v), error = function(e) as.character(unclass(v))))

# Months and quarters (stored in years) and clock times (in seconds) as text, as `2020-01`, `2020 Q1`
# and `10:00:00`. The packages they are from need not be loaded.
period_text <- function(v) {
  n <- if (inherits(v, "yearmon")) 12 else if (inherits(v, "yearqtr")) 4 else 1
  k <- round(as.numeric(unclass(v)) * n)
  text <- if (n == 12) sprintf("%.0f-%02.0f", k %/% 12, k %% 12 + 1) else
    if (n == 4) sprintf("%.0f Q%.0f", k %/% 4, k %% 4 + 1) else
      sprintf("%02.0f:%02.0f:%02.0f", k %/% 3600, k %/% 60 %% 60, k %% 60)
  ifelse(is.na(k), NA_character_, text)
}

# Dates and times (`text`, of the values `v`) read from the clock while this process
# ran, as Sys.time() and Sys.Date() give them, differ in every run or from one day to
# the next: they become `mask`, as mask_volatile() masks temporary paths.
clock_masked <- function(text, v, mask) {
  now <- Sys.time()
  start <- now - proc.time()[["elapsed"]]
  ours <- if (mask == "<today>") {
    v %in% unique(c(as.Date(start), as.Date(now), as.Date(format(start)), as.Date(format(now))))
  } else {
    v >= start - 1 & v <= now + 1
  }
  text[!is.na(v) & ours] <- mask
  text
}

# The names of an S7 object's properties, from its class (inherited and computed ones
# included).
s7_properties <- function(x) {
  properties <- attr(attr(x, "S7_class"), "properties")
  if (is.null(properties)) setdiff(names(attributes(x)), c("class", "S7_class")) else as.character(names(properties))
}

# Repeated element names (list(a = 1, a = 2), c(x = 1, x = 5)) give one path twice;
# the second and later get "#2", "#3", ... so that every path names one number.
number_duplicates <- function(paths) {
  if (!anyDuplicated(paths)) return(paths)
  k <- stats::ave(seq_along(paths), paths, FUN = seq_along)
  ifelse(k > 1L, paste0(paths, "#", k), paths)
}

# Element names down to depth 3: what code reading x$foo$bar (or x@slot, for S4 slots
# and S7 properties) relies on. A data frame gives its columns as x$df$col.
struct_paths <- function(x, path, skip, depth = 0L) {
  if (depth >= 3L || inherits(x, skip)) return(character())
  join <- function(nm, sep = "$") if (nzchar(path)) paste0(path, sep, nm) else paste0(nm)
  if (inherits(x, "S7_object")) {
    out <- character()
    at <- attributes(x)  # (a computed property has a name but no stored value)
    for (nm in s7_properties(x)) {
      p <- join(nm, "@")
      out <- c(out, p, struct_paths(at[[nm]], p, skip, depth + 1L))
    }
    return(out)
  }
  if (isS4(x)) {
    out <- character()
    for (s in part_names(x)) {
      p <- join(s, "@")
      out <- c(out, p, struct_paths(methods::slot(x, s), p, skip, depth + 1L))
    }
    return(out)
  }
  if (!is.list(x) || is.null(names(x))) return(character())
  raw <- names(x)
  nms <- utf8_safe(raw)
  if (is.data.frame(x)) return(column_paths(path, nms))
  # whether R finds an element by its name: not by one that is not valid UTF-8, nor by one with
  # R's mark "bytes" (at which identical() stops in R 4.1)
  finds <- function(i) is.character(raw) && Encoding(raw[i]) != "bytes" && identical(nms[i], raw[i])
  out <- character()
  for (i in which(!is.na(nms) & nzchar(nms) & !duplicated(nms))) {
    p <- join(nms[i])
    # by its name, or by its place where that is no name R finds. A class can have methods
    # by which it has more names than elements. (Passed on, not kept in a variable: it can be
    # an argument without a default, as in formals())
    out <- c(out, p, struct_paths(tryCatch(if (finds(i)) x[[raw[i]]] else x[[i]], error = function(e) NULL),
                                  p, skip, depth + 1L))
  }
  out
}
