#' Read a Shiny input, output, or app-defined test value
#'
#' [pz_get_shiny_value()] returns one value from the Shiny session of the
#' page's current document, as an ordinary R value. Name exactly one of
#' `input`, `output`, or `export`. It ends the chain: it returns the
#' value, not the context.
#'
#' The three kinds are:
#' * `input`: a Shiny input, as `input$name` would hold it in the app's
#'   server. Inputs don't need any app setup.
#' * `output`: the value an output last sent to the browser. An output
#'   whose render function failed gives Shiny's description of the error
#'   as the value, not an R error.
#' * `export`: an **app-defined test value**, registered by the app with
#'   `session$exportTestValues()`. Paparazzi can't read a value the app
#'   doesn't register.
#'
#' Names are passed to Shiny unchanged, so a name inside a module is the
#' fully qualified one: `"editor-priority"` for an input or output, and
#' `"editor-provider_calls"` for an export registered from the module
#' session of `moduleServer("editor", ...)`. Nested modules concatenate
#' their prefixes. A name can't be `"1"` or contain a comma, because
#' Shiny's endpoint reads every value for the former and splits names at
#' the latter.
#'
#' Every call resolves the current document's session again and reads the
#' value afresh; nothing is cached. After a navigation that keeps the
#' session, values are still there. After a reload or navigation that
#' starts a new session, you read the new session.
#'
#' A name that isn't present is an error naming the kind and name: an
#' input before the browser has sent its first value, an output before
#' its first render, or an export the app hasn't registered yet. A
#' present value of `NULL` is not absent, and comes back as `NULL`.
#'
#' Reading relies on Shiny's test mode. Apps launched by [pz_open()] and
#' [pz_serve_shiny()] run with `test.mode = TRUE` unless `shiny_options`
#' sets `test.mode` itself. For an app you started
#' yourself, run it with `shiny::runApp(test.mode = TRUE)`. Test mode
#' exposes server state, and every read evaluates the app's exported
#' expressions in the live session, so exports must be free of side
#' effects. It belongs in tests, not production apps. Reading a value
#' needs shiny 1.0.4 or later installed.
#'
#' @inheritParams pz_act_click
#' @param input,output,export One name, as a single non-empty string, of
#'   the Shiny input, output, or app-defined test value to read. Supply
#'   exactly one of the three.
#'
#' @return The value as R holds it in the app, after Shiny's snapshot
#'   preprocessing for inputs and outputs. Integers, doubles, factors,
#'   data frames, and lists keep their types.
#'
#' @seealso [pz_expect_shiny_value()] to wait for a value to match. To check
#'   an exact value once, read it with [pz_get_shiny_value()] and pass it to
#'   a testthat expectation.
#'
#' @examplesIf paparazzi:::examples_run("shiny")
#' page <- pz_open(pz_example("tasks-app"))
#' pz_get_shiny_value(page, input = "title")
#'
#' page |> pz_set_shiny_input("title", "Buy milk")
#' pz_get_shiny_value(page, input = "title")
#'
#' # An output holds what the app last sent to the browser
#' pz_get_shiny_value(page, output = "summary")
#' pz_close(page)
#'
#' @export
pz_get_shiny_value <- function(
  ctx,
  input = NULL,
  output = NULL,
  export = NULL,
  ...
) {
  check_dots_empty()
  check_context(ctx)
  selector <- check_shiny_value_selector(input, output, export)
  res <- shiny_read_value(ctx, selector$kind, selector$name)
  if (!res$present) {
    shiny_value_absent_error(selector$kind, selector$name)
  }
  res$value
}

#' Expect a Shiny input, output, or app-defined test value
#'
#' @description
#' [pz_expect_shiny_value()] passes when one Shiny value, read from the
#' page's session the way [pz_get_shiny_value()] reads it, matches
#' `value`. Name exactly one of `input`, `output`, or `export`. It works
#' from any context, scoped or root: the session belongs to the page.
#'
#' Expectations retry until they pass or `timeout` elapses, then return
#' `ctx` invisibly. Every attempt resolves the current document's session
#' and reads the value afresh, so an expectation can wait for a value to
#' change, or for a new session after a reload. Outside of testthat, a
#' failure aborts with a classed error of class
#' `"paparazzi_expectation_failure"`; inside testthat, the failure is
#' reported as a test failure instead. See [pz_expect_exists()] for the
#' retry, timeout, and bridge behavior shared by all expectations.
#'
#' A name that isn't present never matches, and an attempt that finds it
#' absent is retried. That includes `not = TRUE`: it requires the name to
#' be present and negates only the comparison, so it can't check that a
#' name is absent. A present value of `NULL` is not absent, so
#' `value = NULL` matches a registered `NULL` export. At the timeout, the
#' failure names the kind and name and shows either the last value read
#' with the comparator's description of the difference, or that the name
#' never appeared.
#'
#' A page that has loaded but whose session hasn't connected yet, as
#' after a reload that waited only for the page to load, is also retried
#' until the timeout. After a reload that waited for nothing, call
#' [pz_wait_for_shiny_idle()] first. Problems that retrying can't fix fail at
#' once instead of waiting out the timeout: a page that isn't a Shiny app,
#' an app without test mode, a session that has disconnected, and a bad
#' `compare`. See
#' [pz_get_shiny_value()] for how names, kinds, and test mode work.
#'
#' @section Polling and one-shot checks:
#' An expectation passes at the first read that matches. That suits a
#' value you're waiting for: a render that lands, an export the app
#' registers late, or the value a click is about to set. Poll for the
#' positive condition you expect, such as `"3 tasks"`, rather than for
#' what it replaces.
#'
#' Passing once doesn't show that the value has stopped changing. For a
#' counter that reaches `2` by way of `1`, an expectation for `1` can pass
#' on the way to `2`. When a test needs an exact count, first wait for
#' something that happens after the last change, such as the text
#' the page shows ([pz_expect_text()]) or [pz_wait_for_shiny_idle()]. Idle
#' only means Shiny's busy signal has cleared, so prefer content you can
#' see when you have it. Then check once, either with `timeout = 0`, or by
#' reading the value with [pz_get_shiny_value()] and comparing it with a
#' testthat expectation such as [testthat::expect_identical()].
#'
#' With `not = TRUE`, an expectation passes at the first read of a present
#' value that differs, which can be a value on its way to the one you
#' want. To check that a name is absent, read it once after the app has
#' settled and expect [pz_get_shiny_value()] to fail, as in the examples.
#'
#' @inheritParams pz_get_shiny_value
#' @param value The expected value, as R holds it in the app: `NULL`, a
#'   vector, a list, a data frame, anything `compare` accepts.
#' @param compare A function called as `compare(actual, expected)`, where
#'   `actual` is the value read and `expected` is `value`. It returns
#'   `TRUE` or `FALSE`, or a character vector of differences where an
#'   empty vector means equal. That covers [all.equal()], the default,
#'   which tolerates numeric differences below `1.5e-8`, [identical()],
#'   which requires the same type (`3L` doesn't match `3`), and
#'   `waldo::compare()`. A function you write, such as a regular
#'   expression match, must return one `TRUE` or `FALSE` or a character
#'   vector, so wrap a vectorised test in [all()]. When it returns
#'   differences, they appear in the failure message; `TRUE` or `FALSE`
#'   leaves only "compare() returned FALSE". Any other return value, or an
#'   error from `compare`, fails immediately rather than retrying.
#' @param not Invert the comparison. The name still has to be present.
#' @param timeout Seconds to wait for the expectation to pass; `NULL`
#'   (default) uses the session default, `0` checks once.
#'
#' @return `ctx`, invisibly.
#'
#' @examplesIf paparazzi:::examples_run("shiny")
#' page <- pz_open(pz_example("tasks-app"))
#' page |> pz_expect_shiny_value("", input = "title")
#'
#' page |>
#'   pz_set_shiny_input("title", "Buy milk") |>
#'   pz_expect_shiny_value("Buy milk", input = "title")
#'
#' # Compare with identical() for an exact match
#' page |>
#'   pz_expect_shiny_value("Buy milk", input = "title", compare = identical)
#'
#' # An output: wait for the server to render the new summary
#' page |>
#'   pz_set_value("Renew library card", target = "#title") |>
#'   pz_act_click("#add") |>
#'   pz_expect_shiny_value("3 tasks", output = "summary")
#'
#' # Your own comparator returns character() when equal, or describes the
#' # differences, which the failure message shows
#' matches <- function(actual, expected) {
#'   if (grepl(expected, actual)) {
#'     return(character())
#'   }
#'   paste0("\"", actual, "\" doesn't match /", expected, "/")
#' }
#' page |>
#'   pz_expect_shiny_value(
#'     "^[0-9]+ tasks$",
#'     output = "summary",
#'     compare = matches
#'   )
#'
#' # One check, without retrying
#' page |>
#'   pz_expect_shiny_value("3 tasks", output = "summary", timeout = 0)
#'
#' # With not = TRUE the name must still be present
#' page |>
#'   pz_expect_shiny_value("2 tasks", output = "summary", not = TRUE)
#' try(pz_get_shiny_value(page, input = "no_such_input"))
#' pz_close(page)
#'
#' \dontrun{
#' # Against an app that registers test values in its server with
#' # session$exportTestValues(provider_calls = provider_calls(), nothing = NULL)
#' # A registered NULL is present, so it matches NULL
#' page |> pz_expect_shiny_value(NULL, export = "nothing")
#'
#' # For an exact count, wait for what the page shows after the last call,
#' # then check once
#' page |>
#'   pz_act_click("#call_provider") |>
#'   pz_act_click("#call_provider") |>
#'   pz_expect_count(2, target = ".reply")
#' testthat::expect_identical(
#'   pz_get_shiny_value(page, export = "provider_calls"),
#'   2L
#' )
#' }
#'
#' @export
pz_expect_shiny_value <- function(
  ctx,
  value,
  input = NULL,
  output = NULL,
  export = NULL,
  ...,
  compare = all.equal,
  not = FALSE,
  timeout = NULL
) {
  check_dots_empty()
  force(value)
  check_context(ctx)
  selector <- check_shiny_value_selector(input, output, export)
  check_shiny_value_comparator(compare)
  expect_shiny_value_impl(
    ctx = ctx,
    expected = value,
    kind = selector$kind,
    name = selector$name,
    compare = compare,
    not = not,
    timeout = timeout
  )
}

shiny_value_min_version <- function() "1.0.4"

# Read one value from the current document's Shiny session. Returns
# `list(present, value)`; absence is a result, not an error, so callers
# that retry can tell it from `NULL`. Failures that no retry can fix
# (non-Shiny page, test mode off, undecodable payload) abort.
shiny_read_value <- function(ctx, kind, name, call = caller_env()) {
  rlang::check_installed(
    "shiny",
    version = shiny_value_min_version(),
    reason = "to read Shiny values.",
    call = call
  )
  res <- pz_evaluate(ctx, shiny_value_fetch_js(kind, name))
  state <- res$state
  if (identical(state, "no-shiny")) {
    cli::cli_abort(
      "This is not a Shiny page; Shiny values can only be read from a Shiny app.",
      class = "paparazzi_error_unsupported",
      call = call
    )
  }
  if (identical(state, "no-session")) {
    cli::cli_abort(
      c(
        "The page has no connected Shiny session to read from.",
        i = "Call {.fn pz_wait_for_shiny_idle} first if the page is still loading."
      ),
      class = c(
        "paparazzi_error_shiny_no_session",
        "paparazzi_error_shiny_value"
      ),
      call = call
    )
  }
  if (identical(state, "disconnected")) {
    cli::cli_abort(
      c(
        "The page's Shiny session has disconnected, so its values can't be read.",
        i = "The app may have closed the session or stopped; check its logs."
      ),
      class = "paparazzi_error_shiny_value",
      call = call
    )
  }
  if (identical(state, "old-shiny")) {
    cli::cli_abort(
      c(
        "This page's Shiny app is too old to expose test values.",
        i = "Reading values needs Shiny {shiny_value_min_version()} or later in the app."
      ),
      class = "paparazzi_error_unsupported",
      call = call
    )
  }
  if (identical(state, "http") && identical(as.integer(res$status), 404L)) {
    cli::cli_abort(
      c(
        "This page's Shiny app is not running in test mode, so its values can't be read.",
        i = "Apps opened by paparazzi run in test mode unless {.arg shiny_options} sets {.code test.mode = FALSE}.",
        i = "For an app you started yourself, run it with {.code shiny::runApp(test.mode = TRUE)} or set {.code options(shiny.testmode = TRUE)} first.",
        i = "Exported values are defined by the app with {.code session$exportTestValues()}."
      ),
      class = "paparazzi_error_unsupported",
      call = call
    )
  }
  if (!identical(state, "ok")) {
    detail <- if (identical(state, "http")) {
      "Shiny's test endpoint answered with HTTP status {res$status}."
    } else {
      "The request failed: {res$message}"
    }
    cli::cli_abort(
      c(
        "Can't read Shiny {kind} {.val {name}}.",
        i = detail,
        i = if (identical(kind, "export")) {
          "An exported expression that fails when it is evaluated is one possible cause."
        }
      ),
      class = "paparazzi_error_shiny_value",
      call = call
    )
  }
  shiny_decode_value(res$data, kind, name, call = call)
}

shiny_decode_value <- function(data, kind, name, call = caller_env()) {
  values <- tryCatch(
    {
      con <- gzcon(rawConnection(jsonlite::base64_dec(data)))
      on.exit(close(con), add = TRUE)
      readRDS(con)
    },
    error = function(cnd) {
      cli::cli_abort(
        c(
          "Can't decode Shiny {kind} {.val {name}}.",
          i = "Shiny's response is not a readable R serialization: {conditionMessage(cnd)}"
        ),
        class = "paparazzi_error_shiny_value",
        call = call
      )
    }
  )
  if (!is.list(values) || !is.list(values[[kind]])) {
    cli::cli_abort(
      c(
        "Can't decode Shiny {kind} {.val {name}}.",
        i = "Shiny's response has no {.field {kind}} values."
      ),
      class = "paparazzi_error_shiny_value",
      call = call
    )
  }
  found <- values[[kind]]
  if (!name %in% names(found)) {
    return(list(present = FALSE, value = NULL))
  }
  list(present = TRUE, value = found[[name]])
}

shiny_value_absent_error <- function(kind, name, call = caller_env()) {
  hint <- switch(
    kind,
    input = "Inputs are present once the browser has sent their first value.",
    output = "Outputs are present once the server has sent their first render.",
    export = "Exports are app-defined: the app registers them with {.code session$exportTestValues()}, once its session has set up."
  )
  cli::cli_abort(
    c(
      "Shiny {kind} {.val {name}} is not present in the page's session.",
      i = hint,
      i = "Names are passed to Shiny unchanged, so a name inside a module carries its module ids as a prefix, as in {.val module-name}."
    ),
    class = "paparazzi_error_shiny_value",
    call = call
  )
}

shiny_value_fetch_js <- function(kind, name) {
  paste0(
    "(async () => {
  if (!window.Shiny) return {state: 'no-shiny'};
  const app = window.Shiny.shinyapp;
  if (!app || !app.config) return {state: 'no-session'};
  if (!app.$socket || app.$socket.readyState !== WebSocket.OPEN) return {state: 'disconnected'};
  if (typeof app.getTestSnapshotBaseUrl !== 'function') return {state: 'old-shiny'};
  const url = app.getTestSnapshotBaseUrl() + '&format=rds&' + ",
    js_literal(kind),
    " + '=' + encodeURIComponent(",
    js_literal(name),
    ");
  let res;
  try {
    res = await fetch(url, {cache: 'no-store'});
  } catch (e) {
    return {state: 'fetch-failed', message: String(e)};
  }
  if (!res.ok) return {state: 'http', status: res.status};
  const blob = await res.blob();
  const data = await new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result));
    reader.onerror = () => reject(reader.error);
    reader.readAsDataURL(blob);
  });
  return {state: 'ok', data: data.slice(data.indexOf(',') + 1)};
})()"
  )
}

check_shiny_value_comparator <- function(
  compare,
  arg = caller_arg(compare),
  call = caller_env()
) {
  if (!is.function(compare)) {
    cli::cli_abort(
      "{.arg {arg}} must be a function, not {.obj_type_friendly {compare}}.",
      class = "paparazzi_error_input",
      call = call
    )
  }
  invisible(compare)
}

expect_shiny_value_impl <- function(
  ctx,
  expected,
  kind,
  name,
  compare,
  not,
  timeout,
  call = caller_env()
) {
  check_bool(not, call = call)
  timeout <- resolve_timeout(timeout, ctx$page, call = call)
  ever_present <- FALSE

  start <- Sys.time()
  result <- expect_retry(
    fn = function() {
      # A page that is still loading, as after a reload, has no connected
      # session yet; that is the one failure worth another attempt.
      res <- tryCatch(
        shiny_read_value(ctx, kind, name, call = call),
        paparazzi_error_shiny_no_session = function(cnd) NULL
      )
      if (is.null(res)) {
        return(list(
          pass = FALSE,
          observed = "no connected Shiny session at the last check"
        ))
      }
      if (!res$present) {
        return(list(
          pass = FALSE,
          observed = if (ever_present) {
            "not present at the last check"
          } else {
            "never appeared in the page's session"
          }
        ))
      }
      ever_present <<- TRUE
      cmp <- shiny_compare(compare, res$value, expected, call = call)
      list(
        pass = if (not) !cmp$equal else cmp$equal,
        value = res$value,
        cmp = cmp
      )
    },
    timeout = timeout,
    loop = ctx$page$child_loop
  )
  # Built once, after the last attempt: deparsing a large value on every
  # poll would slow each attempt and could overshoot the timeout.
  if (!is.null(result$cmp)) {
    result$observed <- shiny_value_observed(result$value, result$cmp, not)
  }
  waited <- round(as.numeric(difftime(Sys.time(), start, units = "secs")), 1)
  expect_report(
    ctx,
    result,
    description = expect_headline_shiny_value(kind, name, expected, not),
    target = "the page's Shiny session",
    waited = waited,
    call = call
  )
}

# Run the comparator on one read. Anything it can't be trusted to have
# decided fails the expectation outright: retrying a broken comparator
# would only wait out the timeout to say the same thing.
shiny_compare <- function(compare, actual, expected, call = caller_env()) {
  res <- tryCatch(
    compare(actual, expected),
    error = function(cnd) {
      cli::cli_abort(
        c(
          "The {.arg compare} function failed.",
          i = "It is called as {.code compare(actual, expected)}."
        ),
        class = "paparazzi_error_input",
        parent = cnd,
        call = call
      )
    }
  )
  if (isTRUE(res)) {
    return(list(equal = TRUE, differences = character()))
  }
  if (isFALSE(res)) {
    return(list(equal = FALSE, differences = character()))
  }
  if (is.character(res)) {
    return(list(equal = length(res) == 0L, differences = as.vector(res)))
  }
  cli::cli_abort(
    c(
      "The {.arg compare} function must return {.code TRUE}, {.code FALSE}, or a character vector of differences.",
      x = "It returned {.obj_type_friendly {res}}.",
      i = "An empty character vector means equal, as for {.fn all.equal} and {.fn waldo::compare}."
    ),
    class = "paparazzi_error_input",
    call = call
  )
}

shiny_value_summary <- function(x, width = 100) {
  text <- tryCatch(
    paste(deparse(x, width.cutoff = 500L), collapse = " "),
    error = function(cnd) paste0("<", class(x)[[1]], ">")
  )
  expect_truncate(text, width = width)
}

shiny_value_observed <- function(actual, cmp, not) {
  seen <- shiny_value_summary(actual)
  if (not) {
    return(paste0(seen, " (matches the expected value)"))
  }
  if (length(cmp$differences) == 0L) {
    return(paste0(seen, " (compare() returned FALSE)"))
  }
  shown <- utils::head(cmp$differences, 5L)
  more <- length(cmp$differences) - length(shown)
  paste0(
    seen,
    " (differences: ",
    paste(shown, collapse = "; "),
    if (more > 0L) paste0("; and ", more, " more"),
    ")"
  )
}

expect_headline_shiny_value <- function(kind, name, expected, not) {
  paste0(
    "Expected Shiny ",
    kind,
    ' "',
    name,
    '"',
    if (not) " not",
    " to match ",
    shiny_value_summary(expected, width = 60)
  )
}
