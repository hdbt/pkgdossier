# Timed repeats must not change what later steps see: a step that changes an object
# in place, or assigns outside its environment, is not repeated, and repeats that
# fail or change shared state are dropped, after what they changed is put back.
# Reading an object is not changing it.

runner_env <- function() {
  e <- new.env()
  sys.source(system.file("runner", "runner.R", package = "pkgdossier"), envir = e)
  e
}
run_steps <- function(steps, reps = 3L, reseed = "step", extra = list()) {
  e <- runner_env()
  out <- tempfile("runner-")
  dir.create(file.path(out, "plots"), recursive = TRUE)
  old <- setwd(out)
  on.exit(setwd(old), add = TRUE)
  a <- c(list(out = out, label = "t", seed = 1L, reseed = reseed, reps = reps, dpi = 50,
              skip_classes = default_skip_classes()), pkgdossier:::run_caps(), extra)
  sc <- pkgdossier:::new_scenario("s", steps)
  utils::capture.output(r <- e$run_scenario(sc, a, file.path(out, "plots")))
  r$steps
}
timed <- function(id, code) pkgdossier:::new_step(id, "run", code, time = TRUE)
untimed <- function(id, code, values = FALSE) pkgdossier:::new_step(id, "run", code, values = values)
repeated <- function(st) identical(dim(st$reps), c(3L, 2L)) && is.null(st$not_repeated)

test_that("a step that changes an environment in place is not repeated", {
  s <- run_steps(list(
    untimed("setup", c("counter <- new.env()", "counter$n <- 0")),
    timed("bump", "counter$n <- counter$n + 1"),
    untimed("read", "counter$n", values = TRUE)
  ))
  expect_null(s$bump$reps)
  expect_match(s$bump$not_repeated, "changes `counter` in place")
  expect_equal(s$read$values$value, 1)  # not 4: the repeats did not run
})

test_that("a closure that keeps state is not repeated; a plain assignment is", {
  s <- run_steps(list(
    untimed("setup", c("make <- function() { i <- 0; function() i <<- i + 1 }", "tick <- make()", "x <- 0",
                       "store <- new.env()", "store$tick <- make()",
                       "make_acc <- function(box) function() box$n <- box$n + 1",
                       "acc <- make_acc(local({ e <- new.env(); e$n <- 0; e }))")),
    timed("tick", "tick()"),
    timed("stored", "store$tick()"),
    timed("acc", "acc()"),
    timed("inc", "x <- x + 1"),
    timed("defines", "make2 <- function() { j <- 0; function() j <<- j + 1 }"),
    untimed("read", "c(i = environment(tick)$i, j = environment(store$tick)$i, n = environment(acc)$box$n, x = x)",
            values = TRUE)
  ))
  expect_match(s$tick$not_repeated, "`tick \\(its environment\\)`")
  # a function bound in an environment keeps its state in its own environment
  expect_match(s$stored$not_repeated, "`store\\$tick \\(its environment\\)`")
  # an environment a factory was given, which the closure reaches through its argument
  expect_match(s$acc$not_repeated, "`acc \\(its environment\\)\\$box`")
  expect_true(repeated(s$inc))
  # defining a function that uses `<<-` assigns nothing outside the step
  expect_true(repeated(s$defines))
  expect_equal(s$read$values$value, c(1, 1, 1, 1))
})

test_that("a step that assigns outside its environment is not repeated, in each form", {
  # writes to the global environment of the test session (and removes what it
  # writes); not on CRAN, whose policy is that code must not modify it
  skip_on_cran()
  # aimed at the global environment, where no change in place shows
  made <- paste0("pkgdossier_test_", c("total", "y", "pos", "posn", "l2e", "rm", "active"))
  assign("pkgdossier_test_rm", 1, envir = globalenv())
  on.exit(suppressWarnings(rm(list = made, envir = globalenv())), add = TRUE)
  s <- run_steps(list(
    timed("super", "pkgdossier_test_total <<- 1"),
    timed("assign", "assign('pkgdossier_test_y', 2, envir = globalenv())"),
    timed("pos", "assign('pkgdossier_test_pos', 3, pos = 1)"),
    timed("positional", "assign('pkgdossier_test_posn', 4, globalenv())"),
    timed("list2env", "invisible(list2env(list(pkgdossier_test_l2e = 5), envir = globalenv()))"),
    timed("rm", "rm('pkgdossier_test_rm', envir = globalenv())"),
    timed("active", "makeActiveBinding('pkgdossier_test_active', function() 6, globalenv())")
  ))
  for (st in names(s)) {
    expect_null(s[[st]]$reps, label = st)
    expect_match(s[[st]]$not_repeated, "assigns outside its own environment", label = st)
  }
})

test_that("functions a step passes on are looked into for `<<-`; functions it defines are not", {
  s <- run_steps(list(
    untimed("setup", c("total <- 0", "failed <- 0", "z <- 0")),
    timed("lapply", "invisible(lapply(1:10, function(i) total <<- total + i))"),
    timed("handler", "res <- tryCatch(stop('no'), error = function(e) { failed <<- failed + 1; NA })"),
    timed("local", "local(z <<- z + 1)"),
    # stored in a list, as the methods of an R6 or Reference Class class are
    timed("stored", "ops <- list(add = function(x) total <<- total + x)"),
    untimed("read", "c(total, failed, z)", values = TRUE)
  ))
  for (st in c("lapply", "handler", "local")) {
    expect_match(s[[st]]$not_repeated, "assigns outside its own environment", label = st)
  }
  expect_true(repeated(s$stored))
  expect_equal(s$read$values$value, c(55, 1, 1))
  e <- runner_env()
  expect_false(e$assigns_outside(paste("A <- setRefClass('A', fields = list(n = 'numeric'),",
                                       "methods = list(add = function() n <<- n + 1))")))
  expect_false(e$assigns_outside("A$methods(add = function() n <<- n + 1)"))
  expect_true(e$assigns_outside("handlers <- list(error = function(e) NULL, n = (function() n <<- 1)())"))
})

test_that("a function that rebinds a scenario name with `<<-` is not repeated", {
  steps <- list(
    untimed("setup", c("calls <- 0", "log_call <- function() calls <<- calls + 1",
                       "evals <- 0", "f <- function(p) { evals <<- evals + 1; sum((p - 3)^2) }")),
    timed("helper", "log_call()"),
    timed("optim", "opt <- optim(c(1, 1), f)"),
    untimed("read", "c(calls, evals)", values = TRUE)
  )
  s <- run_steps(steps)
  expect_match(s$helper$not_repeated, "a function it calls assigns `calls`")
  expect_match(s$optim$not_repeated, "a function it calls assigns `evals`")
  # what later steps see is what they see without repeats
  expect_equal(s$read$values$value, run_steps(steps, reps = 0L)$read$values$value)
  expect_equal(s$read$values$value[1], 1)
})

test_that("a step that binds its own names anew, in any form, is repeated", {
  s <- run_steps(list(
    untimed("setup", c("res <- list(a = 0)", "v <- c(a = 1, b = 2)", "acc <- numeric(3)", "y <- 0", "k <- 0",
                       "w <- 0", "saved <- tempfile(fileext = '.rda')", "local({ w <- 5; save(w, file = saved) })",
                       "p1 <- 1", "p2 <- 2")),
    timed("element", "res$a <- res$a + 1"),
    timed("names", "names(v)[1] <- 'z'"),
    timed("attr", "attr(v, 'note') <- 'x'"),
    timed("loop", "for (k in 1:3) acc[k] <- acc[k] + k"),
    timed("branch", "if (y < 10) y <- y + 1"),
    # load(), and assign() with a name it computes, bind names the code does not show
    timed("load", "load(saved)"),
    timed("computed", "for (nm in c('p1', 'p2')) assign(nm, get(nm) * 2)"),
    untimed("read", "c(res$a, acc, y, k, w, p1, p2)", values = TRUE)
  ))
  for (st in c("element", "names", "attr", "loop", "branch", "load", "computed")) {
    expect_true(repeated(s[[st]]), label = st)
  }
  expect_equal(s$read$values$value, c(1, 1, 2, 3, 1, 3, 5, 2, 4))
})

test_that("what a stopped repeat changed is put back", {
  colours <- length(grDevices::palette())
  s <- run_steps(list(
    timed("lazy", c("if (!exists('cache')) { cache <- new.env(); cache$n <- 0 }", "cache$n <- cache$n + 1")),
    timed("failing", "if (exists('tally')) { tally$n <- tally$n + 1; stop('again') } else { tally <- new.env(); tally$n <- 1 }"),
    timed("option", "if (file.exists('opt_flag')) options(pkgdossier_test_opt = 2) else invisible(file.create('opt_flag'))"),
    timed("palette", "if (file.exists('pal_flag')) palette(c('red', 'blue')) else invisible(file.create('pal_flag'))"),
    untimed("read", c("n <- c(cache$n, tally$n)", "o <- getOption('pkgdossier_test_opt', 0)", "p <- length(palette())"),
            values = TRUE)
  ))
  on.exit(options(pkgdossier_test_opt = NULL), add = TRUE)
  expect_null(s$lazy$reps)
  expect_match(s$lazy$not_repeated, "repeat 1 changed `cache`, which later steps use$")
  expect_match(s$failing$not_repeated, "repeat 1 failed \\(again\\)$")
  expect_match(s$option$not_repeated, "repeat 1 changed `getOption(\"pkgdossier_test_opt\")`", fixed = TRUE)
  expect_match(s$palette$not_repeated, "repeat 1 changed `palette()`", fixed = TRUE)
  expect_equal(s$read$values$value, c(1, 1, 0, colours))
  expect_length(grDevices::palette(), colours)
})

test_that("an object put in the place of another is not changed in place", {
  s <- run_steps(list(
    untimed("setup", c("counter <- new.env()", "counter$n <- 0",
                       "dt <- structure(list(id = 1:3), class = c('data.table', 'data.frame'), row.names = 1:3)",
                       "`my dt` <- dt")),
    timed("new_env", "counter <- new.env()"),
    # a new table, as `dt <- dt[...]` makes one (`[` itself would be data.table's
    # method once data.table is loaded)
    timed("new_dt", "dt <- structure(list(id = dt$id * 2L), class = class(dt), row.names = 1:3)"),
    timed("spaced", "`my dt` <- structure(list(id = `my dt`$id * 2L), class = class(`my dt`), row.names = 1:3)")
  ))
  expect_true(repeated(s$new_env))
  expect_true(repeated(s$new_dt))
  expect_true(repeated(s$spaced))
})

test_that("an environment is found again by identity, under whatever name", {
  s <- run_steps(list(
    untimed("setup", c("counter <- new.env()", "counter$n <- 0")),
    timed("alias", c("a_alias <- counter", "counter$n <- counter$n + 1")),
    untimed("read", "counter$n", values = TRUE)
  ))
  expect_match(s$alias$not_repeated, "changes `counter` in place")
  expect_equal(s$read$values$value, 1)
})

test_that("environments in S4 slots, in attributes and with a name are watched", {
  where <- new.env()
  setClass("UdBox", representation(env = "environment"), where = where)
  on.exit(removeClass("UdBox", where = where), add = TRUE)
  s <- run_steps(list(
    untimed("setup", c("b <- methods::new('UdBox', env = new.env())", "b@env$n <- 0",
                       "tagged <- structure(1, cache = new.env())", "attr(tagged, 'cache')$n <- 0",
                       "named <- new.env()", "attr(named, 'name') <- 'my store'", "named$n <- 0")),
    timed("slot", "b@env$n <- b@env$n + 1"),
    timed("attr", "local({ e <- attr(tagged, 'cache'); e$n <- e$n + 1 })"),
    timed("named", "named$n <- named$n + 1"),
    untimed("read", "c(b@env$n, attr(tagged, 'cache')$n, named$n)", values = TRUE)
  ))
  expect_match(s$slot$not_repeated, "changes `b@env` in place")
  expect_match(s$attr$not_repeated, "changes `attr(tagged, \"cache\")` in place", fixed = TRUE)
  expect_match(s$named$not_repeated, "changes `named` in place")
  expect_equal(s$read$values$value, c(1, 1, 1))
})

test_that("an environment is read as R holds it, whatever names() its class gives", {
  # writes to the global environment of the test session (and removes what it
  # writes); not on CRAN, whose policy is that code must not modify it
  skip_on_cran()
  assign("names.pkgdossier_test_box", function(x) stop("no names"), envir = globalenv())
  on.exit(rm("names.pkgdossier_test_box", envir = globalenv()), add = TRUE)
  s <- run_steps(list(
    untimed("setup", c("box <- structure(new.env(), class = 'pkgdossier_test_box')", "box$n <- 0")),
    timed("bump", "box$n <- box$n + 1")
  ))
  expect_match(s$bump$not_repeated, "changes `box` in place")
})

test_that("a binding that cannot be read hides only itself", {
  s <- run_steps(list(
    untimed("setup", c("make <- function(x, n = stop('n is required')) function() x", "f <- make(1)",
                       "counter <- new.env()", "counter$n <- 0",
                       # an argument left missing is read as such
                       "make2 <- function(a, b) function() a", "g <- make2(1)")),
    timed("pure", "sum(1:10)"),
    timed("bump", "counter$n <- counter$n + 1"),
    timed("call", "f()"),
    timed("missing", "g()")
  ))
  expect_true(repeated(s$pure))
  expect_match(s$bump$not_repeated, "changes `counter` in place")
  expect_true(repeated(s$call))
  expect_true(repeated(s$missing))
})

test_that("reading the objects does not move the random-number stream", {
  # the check forces the lazy argument, which draws a number
  steps <- list(
    untimed("setup", "g <- (function(x) function() x)(runif(1))"),
    timed("draw", "y <- runif(1)"),
    untimed("read", "y", values = TRUE)
  )
  # with reseed = "step" the check runs before the step sets the seed, and the
  # repeats set it again: the step is repeated and draws what it draws untimed
  s <- run_steps(steps)
  expect_true(repeated(s$draw))
  expect_equal(s$read$values$value, run_steps(steps, reps = 0L)$read$values$value)
  # with reseed = "scenario" nothing could put the stream back after a check or a
  # repeat (only set.seed() is used), so the step is neither checked nor repeated
  s <- run_steps(steps, reseed = "scenario")
  expect_null(s$draw$reps)
  expect_match(s$draw$not_repeated, 'reseed = "scenario"', fixed = TRUE)
  expect_equal(s$read$values$value, run_steps(steps, reps = 0L, reseed = "scenario")$read$values$value)
})

test_that("what cannot be checked is not repeated", {
  dt <- "dt <- structure(list(id = 1:1000), class = c('data.table', 'data.frame'), row.names = 1:1000)"
  s <- run_steps(list(untimed("setup", dt), timed("sum", "sum(dt$id)")), extra = list(state_max_bytes = 1000))
  expect_match(s$sum$not_repeated, "`dt` is too large to check")
  expect_true(repeated(run_steps(list(untimed("setup", dt), timed("sum", "sum(dt$id)")))$sum))
  # a step that cannot reach the table is still repeated; one that calls a function of
  # the scenario's, which can, or names another name for the table, is not
  s <- run_steps(list(
    untimed("setup", c(dt, "alias <- dt", "f <- function() nrow(dt)", "box <- new.env()", "box$t <- dt")),
    timed("other", "sum(1:10)"),
    timed("helper", "f()"),
    timed("alias", "nrow(alias)"),
    timed("box", "nrow(box$t)")
  ), extra = list(state_max_bytes = 1000))
  expect_true(repeated(s$other))
  expect_match(s$helper$not_repeated, "too large to check")
  expect_match(s$alias$not_repeated, "too large to check")
  expect_match(s$box$not_repeated, "too large to check")
  s <- run_steps(list(
    untimed("setup", "envs <- lapply(1:30, function(i) new.env())"),
    timed("one", "1 + 1")
  ), extra = list(state_max_objects = 20))
  expect_match(s$one$not_repeated, "what it changes could not be checked \\(it can reach more than 20 objects\\)")
})

test_that("a repeat that adds to what the captured run made is stopped, and what it added removed", {
  s <- run_steps(list(
    timed("grow", "if (exists('made')) { for (i in 1:30) made[[paste0('e', i)]] <- new.env() } else made <- new.env()"),
    untimed("read", "length(ls(made))", values = TRUE)
  ))
  expect_match(s$grow$not_repeated, "repeat 1 changed `made`, which later steps use$")
  expect_equal(s$read$values$value, 0)
})

test_that("a check that fails after a repeat says so", {
  e <- runner_env()
  env <- new.env(parent = globalenv())
  state <- e$checked_state(env)
  # a data.table it holds that cannot be read again
  state$tables <- list(path = "dt", obj = list(NULL), snap = list(raw()))
  st <- pkgdossier:::new_step("one", "run", "1 + 1", time = TRUE)
  expect_match(e$time_reps(st, env, 1L, NULL, state = state)$stopped,
               "^not timed: what repeat 1 changed could not be checked \\(")
})

test_that("a failed repeat's message is readable, with paths masked", {
  s <- run_steps(list(
    timed("bytes", "if (file.exists('flag_b')) stop(rawToChar(as.raw(c(0x66, 0xff, 0x6f)))) else invisible(file.create('flag_b'))"),
    timed("path", c("p <- file.path(tempdir(), 'a-rather-long-subfolder-name', 'data.csv')",
                    "if (file.exists('flag_p')) stop(strrep('x', 56), ' ', p) else invisible(file.create('flag_p'))"))
  ))
  # (in a session of one byte for each letter, the byte is a letter, any of them, or the message ends there)
  expect_match(s$bytes$not_repeated, "repeat 1 failed \\(f((<ff>|[^<])o)?\\)")
  # masked before it is cut to one line
  expect_match(s$path$not_repeated, "<tempdir>/a-rather-long-subfolder-name", fixed = TRUE)
})

test_that("sinks and graphics devices a repeat leaves open are closed", {
  sinks <- sink.number()
  devices <- grDevices::dev.list()
  s <- run_steps(list(
    timed("fails", "if (file.exists('flag_s')) { sink(tempfile()); stop('boom') } else invisible(file.create('flag_s'))"),
    timed("leaves", "if (file.exists('flag_l')) sink(tempfile()) else invisible(file.create('flag_l'))"),
    timed("opens", "if (file.exists('flag_d')) grDevices::pdf(NULL) else invisible(file.create('flag_d'))"),
    # closes the device the repeats draw on, which the next repeat opens again
    timed("closes", "if (file.exists('flag_c')) invisible(grDevices::dev.off()) else invisible(file.create('flag_c'))"),
    untimed("after", "cat('after\\n')")
  ))
  expect_equal(sink.number(), sinks)
  expect_equal(grDevices::dev.list(), devices)
  expect_match(s$fails$not_repeated, "repeat 1 failed \\(boom\\)")
  for (st in c("leaves", "opens", "closes")) expect_true(repeated(s[[st]]), label = st)
  expect_equal(s$after$transcript, "after")
})

test_that("repeats that fail, or change what the captured run made, are dropped", {
  s <- run_steps(list(
    timed("flaky", "if (file.exists('flag')) stop('flag exists') else invisible(file.create('flag'))"),
    timed("pure", "sum(1:10)")
  ))
  expect_null(s$flaky$reps)
  expect_match(s$flaky$not_repeated, "repeat 1 failed \\(flag exists\\)")
  expect_true(repeated(s$pure))
})

test_that("calling methods that only read an object is repeated", {
  # writes to the global environment of the test session (and removes what it
  # writes); not on CRAN, whose policy is that code must not modify it
  skip_on_cran()
  # R compiles a function into its closure on its first calls, and a Reference Class
  # object copies a method into itself on first use: neither changes what a step sees
  had <- ls(globalenv(), all.names = TRUE)
  setRefClass("UdGreeter", fields = list(name = "character"),
              methods = list(hi = function() paste("hi", name)), where = globalenv())
  on.exit(removeClass("UdGreeter", where = globalenv()), add = TRUE)
  # setRefClass() leaves these in the environment it defines the class in
  left <- c(".__global__", ".requireCachedGenerics")
  on.exit(rm(list = setdiff(intersect(left, ls(globalenv(), all.names = TRUE)), had), envir = globalenv()), add = TRUE)
  s <- run_steps(list(
    untimed("setup", c("g <- methods::new('UdGreeter', name = 'Ann')", "obj <- new.env()", "obj$x <- 2",
                       "obj$get <- function() obj$x * 2",
                       "layer <- structure(new.env(), class = c('LayerInstance', 'gg'))",
                       "draw <- function(l) { l$computed <- TRUE; invisible(NULL) }")),
    timed("hi", "g$hi()"),
    timed("get1", "obj$get()"),
    timed("get2", "obj$get()"),
    # ggplot2 fills fields of a layer, a class in skip_classes, as it first draws it
    timed("draw", "draw(layer)")
  ))
  for (st in c("hi", "get1", "get2", "draw")) expect_true(repeated(s[[st]]), label = st)
})

test_that("objects whose classes are skipped, and the scenario's functions, are not watched", {
  e <- runner_env()
  env <- new.env(parent = globalenv())
  local({
    f <- function() 1
    fit <- structure(list(env = new.env()), class = "lm")
    holder <- list(inner = new.env(), deeper = list(list(list(new.env()))))
  }, envir = env)
  st <- e$shared_state(env, default_skip_classes())
  expect_setequal(vapply(st$envs, `[[`, "", "path"), "holder$inner")
  # a data.table found again at its path is the same object only if it was not replaced
  env$dt <- structure(list(id = 1:3), class = c("data.table", "data.frame"), row.names = 1:3)
  s1 <- e$shared_state(env, character())
  expect_equal(s1$tables$path, "dt")
  env$dt$id[2] <- 9L  # a copy put in its place
  expect_length(e$changed_in_place(s1, e$shared_state(env, character())), 0L)
  # a name in a path can be any bytes, and have R's mark "bytes"
  marked <- "c\u00e9"
  Encoding(marked) <- "bytes"
  for (name in list(marked, rawToChar(as.raw(c(0x63, 0xe9))))) {
    env <- new.env(parent = globalenv())
    env$odd <- stats::setNames(list(new.env()), name)
    path <- e$shared_state(env, character())$envs[[1L]]$path
    expect_true(validUTF8(path) && Encoding(path) != "bytes")
    expect_match(path, "^odd[$]c(<e9>|[^<])$")
  }
})

test_that("an environment's values are compared by name, in whatever order they are listed", {
  # R lists an environment's names in the order it keeps them, which can change as
  # names are added or removed; a function bound in it is not compared
  e <- runner_env()
  expect_true(e$same_values(list(a = 1, B = 2), list(B = 2, a = 1)))
  expect_false(e$same_values(list(a = 1, B = 2), list(B = 2, a = 3)))
  expect_false(e$same_values(list(a = 1, B = 2), list(B = 2, a = 1, c = 3)))
  env <- new.env(parent = globalenv())
  env$box <- new.env()
  for (nm in c(letters[1:16], LETTERS[1:16])) assign(nm, 1, envir = env$box)
  s1 <- e$shared_state(env, character())
  env$box$method <- function() 1
  expect_length(e$changed_in_place(s1, e$shared_state(env, character())), 0L)
  env$box$a <- 2
  expect_equal(e$changed_in_place(s1, e$shared_state(env, character())), "box")
})

test_that("objects are found again by identity also where R has no hashtab()", {
  # before R 4.2.0, environments are keyed by their addresses and a data.table is looked
  # for at its path
  e <- runner_env()
  e$has_hashtab <- FALSE
  state <- function(env) e$shared_state(env, character())
  env <- new.env(parent = globalenv())
  env$counter <- new.env()
  env$counter$n <- 0
  s1 <- state(env)
  env$alias <- env$counter
  env$counter$n <- 1
  expect_equal(e$changed_in_place(s1, state(env)), "counter")
  env <- new.env(parent = globalenv())
  env$counter <- new.env()
  s1 <- state(env)
  env$counter <- new.env()
  expect_length(e$changed_in_place(s1, state(env)), 0L)
  # an equal table whose attributes are in another order is not a change
  env$dt <- structure(list(id = 1:3), class = c("data.table", "data.frame"), row.names = 1:3)
  s1 <- state(env)
  env$dt <- local({
    x <- list(1:3)
    attr(x, "row.names") <- 1:3
    class(x) <- c("data.table", "data.frame")
    attr(x, "names") <- "id"  # (names<- has a method once a test has loaded data.table)
    x
  })
  expect_equal(names(attributes(env$dt)), c("row.names", "class", "names"))
  expect_length(e$changed_in_place(s1, state(env)), 0L)
  env$dt <- structure(list(id = 3:1), row.names = 1:3, class = c("data.table", "data.frame"))
  expect_length(e$changed_in_place(s1, state(env)), 0L)  # another table, not the one changed
})

# Not about repeats: what one scenario leaves the next.
test_that("the packages loaded before the scenarios are those the code that runs names", {
  sc <- pkgdossier:::new_scenario("shown", list(
    pkgdossier:::new_step("off", "chunk", "library(notapkg)", eval = FALSE),
    pkgdossier:::new_step("cond", "chunk", "1", eval_expr = "requireNamespace(\"splines\", quietly = TRUE)")))
  expect_equal(pkgdossier:::scenario_packages(list(sc), run = TRUE), "splines")
  expect_equal(pkgdossier:::scenario_packages(list(sc)), "notapkg")
})

test_that("a package the scenarios name is loaded before them, so later ones find its options", {
  skip_on_cran()
  skip_if_not_installed("data.table")
  # data.table sets options as it loads, which restore_state() would remove after the
  # first scenario had it loaded; run_version() runs in a fresh process, where it is not
  # loaded yet
  out <- tempfile("runner-")
  dir.create(out)
  code <- c("library(data.table)", "dt <- data.table(x = 1:3)", "n <- nrow(dt[x > 1])")
  scs <- lapply(c("first", "second"), function(id) pkgdossier:::new_scenario(id, list(untimed("dt", code))))
  expect_equal(pkgdossier:::scenario_packages(scs, run = TRUE), "data.table")
  saveRDS(scs, file.path(out, "scenarios.rds"))
  # any installed package can be the one under test
  a <- c(list(pkg = "tools", lib = .Library, out = out, label = "t", scenarios = file.path(out, "scenarios.rds"),
              width = 80L, seed = 1L, reseed = "step", reps = 0L, dpi = 50, skip_classes = default_skip_classes(),
              preload = pkgdossier:::scenario_packages(scs, run = TRUE)), pkgdossier:::run_caps())
  got <- callr::r(function(runner, a) {
    e <- new.env()
    sys.source(runner, envir = e)
    loaded <- "data.table" %in% loadedNamespaces()
    log <- utils::capture.output(e$run_version(a))
    # started again after it crashed R as it loaded: not loaded beforehand
    a$out <- file.path(a$out, "again")
    a$crashed <- c("(preload)/data.table" = "segfault")
    again <- utils::capture.output(e$run_version(a))
    list(loaded = loaded, log = log, again = again)
  }, args = list(runner = system.file("runner", "runner.R", package = "pkgdossier"), a = a))
  expect_false(got$loaded)
  steps <- lapply(readRDS(file.path(out, "results.rds"))$scenarios, function(sc) sc$steps$dt)
  expect_null(steps$first$error)
  expect_null(steps$second$error)
  # marked as a step, which run_scenarios() stops after step_timeout
  expect_equal(grep("(preload)/data.table", got$log, fixed = TRUE, value = TRUE),
               c("[t] (preload)/data.table: starting", "[t] (preload)/data.table: finished"))
  expect_false(any(grepl("(preload)", got$again, fixed = TRUE)))
})

test_that("a package loaded before the scenarios is watched as a step, but not counted as one", {
  log <- tempfile()
  writeLines(c("[t] (preload)/data.table: starting", "[t] (preload)/data.table: finished",
               "[t] (preload)/slow: starting"), log)
  expect_equal(pkgdossier:::log_position(log)[c("step", "done")], list(step = "(preload)/slow", done = 0L))
  writeLines(c("[t] (preload)/data.table: starting", "[t] (preload)/data.table: finished",
               "[t] s/one: starting", "[t] s/one: finished"), log)
  expect_equal(pkgdossier:::log_position(log)$done, 1L)
})

test_that("a run's log is read whatever encoding another program printed to it", {
  log <- tempfile()
  # ("\x84" is an umlaut in the code page of a German console, "\xfc" is one in Latin-1)
  writeLines(c("[t] s/one: starting", "Datentr\x84ger C:", "[t] s/one: finished", "[t] s/two: starting", "M\xfcller",
               " *** caught segfault ***"), log, useBytes = TRUE)
  dead <- list(get_exit_status = function() 1L)
  expect_silent({
    at <- pkgdossier:::log_position(log)
    why <- pkgdossier:::crash_reason(log, dead)
  })
  expect_equal(at, list(step = "s/two", exec = "s/two starting", done = 1L))
  expect_equal(why, "segfault")
  message <- conditionMessage(tryCatch(pkgdossier:::run_failed(simpleError("no"), "base_a", log, 9), error = identity))
  expect_true(all(validUTF8(pkgdossier:::read_log(log))))
  expect_match(message, "ller\n *** caught segfault", fixed = TRUE)
  # (a session in another encoding takes the line for one in that, and stop() converts it)
  if (l10n_info()[["UTF-8"]]) expect_match(message, "M\u00fcller\n", fixed = TRUE)
})

test_that("what R itself writes to a run's log is read in the session's encoding", {
  here <- Sys.getlocale("LC_CTYPE")
  withr::defer(suppressWarnings(Sys.setlocale("LC_CTYPE", here)))
  words <- c("Polish_Poland.1250" = "B\u0142\u0105d", "Japanese_Japan.932" = "\u8868\u80fd")
  words <- c(words, "pl_PL.ISO8859-2" = words[[1L]], "ja_JP.SJIS" = words[[2L]])
  for (session in names(words)) if (nzchar(suppressWarnings(Sys.setlocale("LC_CTYPE", session)))) {
    log <- tempfile()
    con <- file(log, "w")
    writeLines(words[[session]], con)
    close(con)
    expect_identical(utf8ToInt(pkgdossier:::read_log(log)), utf8ToInt(words[[session]]), label = session)
  }
})

test_that("R6 objects and data.tables: changes are not repeated, reads are", {
  skip_if_not_installed("R6")
  # loads data.table before the scenario, as run_version() would, so that the scenario
  # leaves the options it set as it loaded in place
  skip_if_not_installed("data.table")
  s <- run_steps(list(
    untimed("setup", c("Counter <- R6::R6Class('Counter', public = list(n = 0,",
                       "  add = function() { self$n <- self$n + 1; invisible(self) }, get = function() self$n))",
                       "cn <- Counter$new()", "library(data.table)", "dt <- data.table(x = 1:5, y = 5:1)")),
    timed("add", "cn$add()"),
    timed("get", "cn$get()"),
    timed("assign_col", "dt[, z := x + y]"),
    timed("filter", "dt[x == 2]"),
    timed("setkey", "setkey(dt, y)"),
    timed("replace", "dt <- dt[order(-x)]"),
    # made by the captured run and changed in place by the first repeat
    timed("lazy", c("if (!exists('lz')) lz <- data.table(n = 0L)", "lz[, n := n + 1L]")),
    untimed("read", "c(cn$n, sum(dt$z), dt$x[1])", values = TRUE)
  ))
  expect_match(s$add$not_repeated, "changes `cn` in place")
  expect_true(repeated(s$get))
  expect_match(s$assign_col$not_repeated, "changes `dt` in place")
  # a filter adds an index to the table, which is not a change
  expect_true(repeated(s$filter))
  expect_match(s$setkey$not_repeated, "changes `dt` in place")
  expect_true(repeated(s$replace))
  # what a data.table holds cannot be put back
  expect_match(s$lazy$not_repeated, "repeat 1 changed `lz`, which later steps use; `lz` could not be put back")
  expect_equal(s$read$values$value, c(1, 30, 5))
})

test_that("methods that a scenario defines are found by packages' functions", {
  # (in a session of its own, as the methods are in the global environment there)
  first <- list(
    untimed("setup", c("thing <- function(x) structure(list(x), class = 'ud_thing')",
                       "print.ud_thing <- function(x, ...) cat('a thing\\n')",
                       "format.ud_thing <- function(x, ...) 'thing'",
                       "ud_twice <- function(x) 2 * x", "c <- function(...) stop('not this one')")),
    untimed("shown", "thing(1)"),
    untimed("one_line", "print.ud_other <- function(x, ...) cat('other\\n'); structure(1, class = 'ud_other')"),
    # one that base has a method for, too
    untimed("base_class", c("print.table <- function(x, ...) cat('my table\\n')", "table(1)", "rm(print.table)", "table(1)")),
    # the runner reads objects with R's own methods
    untimed("own_length", c("length.ud_len <- function(x) stop('none')", "`[[.ud_len` <- function(x, i) stop('none')",
                            "v <- structure(list(1, 2), class = 'ud_len')", "print.ud_len <- function(x, ...) cat('len\\n')", "v"),
            values = TRUE),
    untimed("in_list", "list(thing(1))"),
    untimed("by_package", "toString(vapply(list(thing(1)), format, ''))"),
    untimed("own_generic", c("ud_area <- function(s) UseMethod('ud_area')", "ud_area.default <- function(s) 0",
                             "ud_area.ud_thing <- function(s) 4 * s[[1]]", "unlist(lapply(list(thing(1), 2), ud_area))"),
            values = TRUE),
    # what is sourced, or no method, stays what the code has made it
    untimed("sourced_method", c("format.ud_src <- function(x, ...) 'own'", "source(ud_file)",
                                "toString(vapply(list(structure(1, class = 'ud_src')), format, ''))",
                                "mean <- function(x, ...) 'mine'", "rm(mean); mean(1:3)")),
    untimed("visible", c("print.ud_vis <- function(x, ...) { cat('vis\\n'); x }", "structure(1, class = 'ud_vis')")),
    untimed("odd", c("`::` <- function(a, b) stop('colons')", "delayedAssign('print.ud_no', stop('read'))",
                     "makeActiveBinding('format.ud_no', function() stop('read'), environment())", "2", "rm(`::`)")),
    timed("generic", "methods::setGeneric('ud_gen', function(s) standardGeneric('ud_gen'))"),
    timed("own", "y <- ud_twice(3)"),
    timed("sourced", "source(ud_file)"),
    untimed("cleared", c("rm(list = ls(all.names = TRUE)); z <- rnorm(2)"), values = TRUE),
    untimed("locked", "lockEnvironment(environment())")
  )
  later <- list(untimed("left", "exists('thing') || exists('ud_twice') || exists('ud_state') || exists('ud_gen')", values = TRUE),
                untimed("kept", "ud_kept", values = TRUE))
  out <- callr::r(function(runner, first, later, a) {
    e <- new.env(parent = asNamespace("base"))  # (as run_scenarios() has it)
    sys.source(runner, envir = e)
    assign("ud_kept", 1, envir = globalenv())
    lazy <- tempfile(fileext = ".R")
    writeLines(c("ud_state <- new.env()", "format.ud_src <- function(x, ...) 'sourced'", "ud_kept <- 5"), lazy)
    first[[1L]]$code <- c(first[[1L]]$code, sprintf("ud_file <- '%s'", normalizePath(lazy, "/")),
                          "delayedAssign('ud_lazy', stop('not read'))")
    a$out <- tempfile("runner-")
    plots <- file.path(a$out, "plots")
    dir.create(plots, recursive = TRUE)
    run <- function(steps) e$run_scenario(list(id = "s", steps = steps), a, plots)$steps
    s <- c(run(first), run(later))
    set.seed(1)
    list(steps = s, z = rnorm(2), left = ls(globalenv()))
  }, list(runner = system.file("runner", "runner.R", package = "pkgdossier"), first = first, later = later,
          a = c(list(lend = TRUE, label = "t", seed = 1L, reseed = "step", reps = 3L, dpi = 50,
                     skip_classes = default_skip_classes()), pkgdossier:::run_caps())))
  s <- out$steps
  for (st in names(s)) expect_null(s[[st]]$error, label = st)
  expect_equal(s$one_line$printed, "other")
  expect_equal(s$base_class$printed[1L], "my table")
  expect_false("my table" %in% s$base_class$printed[-1L])
  expect_equal(s$own_length$printed, "len")
  expect_equal(s$own_length$values$value, c(1, 2, 1, 2))  # (assigned and shown)
  expect_true(repeated(s$sourced))
  expect_equal(s$shown$printed, "a thing")
  expect_true("a thing" %in% s$in_list$printed)
  expect_equal(s$by_package$printed, "[1] \"thing\"")
  expect_equal(s$own_generic$values$value, c(4, 0))
  expect_equal(s$sourced_method$printed, c("[1] \"sourced\"", "[1] 2"))
  expect_equal(s$visible$printed, "vis")
  expect_equal(s$odd$printed, "[1] 2")
  expect_true(repeated(s$generic))
  expect_true(repeated(s$own))
  # the random numbers are the same ones also after their state was removed with everything else
  expect_equal(s$cleared$values$value, out$z)
  # and nothing of the scenario is there for the next one, which finds what was there before
  expect_equal(s$left$values$value, 0)
  expect_equal(s$kept$values$value, 1)
  expect_equal(out$left, "ud_kept")
})
