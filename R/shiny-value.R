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
#' @examplesIf paparazzi:::examples_run("shiny")
#' page <- pz_open(pz_example("tasks-app"))
#' pz_get_shiny_value(page, input = "title")
#'
#' page |> pz_set_shiny_input("title", "Buy milk")
#' pz_get_shiny_value(page, input = "title")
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
      class = "paparazzi_error_shiny_value",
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
