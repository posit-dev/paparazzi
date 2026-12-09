#' Open a page
#'
#' Opens a URL, local file, local server, or existing
#' [chromote::ChromoteSession] as a paparazzi page: the root context that
#' starts every `|>` chain.
#'
#' @param x What to open:
#'   * a URL string (any scheme, including `file://`, `about:`, `data:`);
#'   * a Shiny app directory or runnable app file (`app.R`, `app-*.R`,
#'     `*_app.R`, etc.);
#'   * a `.qmd` or `.Rmd` file, or a Quarto project directory;
#'   * a directory of static files, served over HTTP;
#'   * an `.html` file, served over HTTP when the httpuv package is
#'     installed (as `file://` otherwise). The file's directory is the
#'     server root, so pages that reference assets outside it, such as
#'     `../deps/styles.css`, need an explicit `file://` URL or a handle
#'     from [pz_serve_static()] on the right root;
#'   * any other existing local file, opened as `file://` (use
#'     [pz_serve_static()] to serve a page over HTTP);
#'   * a handle from [pz_serve_shiny()], [pz_serve_quarto()],
#'     [pz_serve_static()], or [pz_serve_command()], shared across pages;
#'   * an existing `ChromoteSession` (wrapped as-is; nothing is navigated).
#'
#'   Path detection checks Shiny first (directories containing `app.R` or
#'   `server.R`, or named app files), then Quarto (`.qmd`, `.Rmd`, or a
#'   directory containing `_quarto.yml`), then static sites: other
#'   directories and, when httpuv is installed, `.html` files. `ui.R` and
#'   `server.R` passed alone open as files.
#'   A path starts a one-off server using the backend defaults; closing the
#'   page stops it. Closing a page opened from a handle leaves its server
#'   running. Shiny app **objects** are not supported; supply an app path
#'   or a running app's URL instead.
#' @param ... Forwarded to [pz_device()] as device settings (e.g.
#'   `width = 390, mobile = TRUE`); they must be named. The dots are
#'   dynamic: splice a list of settings with `!!!` to reuse one device
#'   profile across calls.
#' @param browser_context A browser context from [pz_browser_context()] to
#'   open the page in, borrowing the caller's context: the page shares
#'   browser-side state (cookies, localStorage, and friends) with its
#'   sibling pages, and closing the page leaves the context, its state,
#'   and its other pages alive. `NULL` (the default) opens the page in
#'   Chrome's default browser context. Supplying `browser_context` with an
#'   existing [chromote::ChromoteSession] is an error: that session
#'   already belongs to a browser target and can't be moved into another
#'   browser context. A browser context that has already been closed is
#'   also an error, and so is a stale one: its browser disconnected or
#'   exited, or the context was disposed outside paparazzi. A stale handle
#'   never moves to another browser; create a new context with
#'   [pz_browser_context()] (the error also has class
#'   `paparazzi_error_lost`). See [pz_browser_context()].
#' @param wait What to wait for before returning. `"auto"` (the default)
#'   waits for Shiny idle on app paths and handles, and for load on other
#'   pages. `"load"` waits for the page to load. `"shiny"` explicitly waits
#'   for Shiny to connect and become idle; non-Shiny pages error. `"none"`
#'   returns without waiting. An existing `ChromoteSession` isn't
#'   navigated, so only `"shiny"` waits there.
#' @param timeout Session default timeout in seconds; defaults to 10.
#'   Per-call `timeout = NULL` in waits and expectations uses this default.
#' @param shiny_options,envvars Passed to [pz_serve_shiny()] when opening an app path.
#'   `shiny_options` runs the app with `test.mode = TRUE` unless it sets
#'   `test.mode` itself; see [pz_serve_shiny()]. `envvars = NULL` adds no
#'   process environment overrides.
#'
#' @return A `PaparazziPage` (the root context).
#'
#' @section Browser:
#' `pz_open()` opens pages in chromote's default browser
#' ([chromote::default_chromote_object()]) and starts it if none is running,
#' or in the browser that owns a supplied `browser_context`. A browser
#' paparazzi starts keeps its profile in [tempdir()], so the
#' profile is removed when R exits, unless a `--user-data-dir` is already set
#' with [chromote::set_chrome_args()]. A default set with
#' [chromote::set_default_chromote_object()] is used as-is.
#'
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' # An HTML file is served over HTTP so the page gets bfcache and other
#' # HTTP-only behavior
#' page <- pz_open(pz_example("tasks"))
#' pz_get_url(page)
#' pz_close(page)
#'
#' # Named arguments in `...` set up the device before the page loads
#' phone <- pz_open(pz_example("tasks"), width = 390, height = 844, mobile = TRUE)
#' pz_evaluate(phone, "window.innerWidth")
#' pz_screenshot(phone, frame = pz_frame("#new_task", pad = 16))
#' pz_close(phone)
#'
#' # Splice a shared device profile into each call with `!!!`
#' still <- list(width = 1000, height = 720, color_scheme = "light")
#' tall <- modifyList(still, list(height = 1200))
#' page <- pz_open(pz_example("tasks"), !!!still)
#' pz_evaluate(page, "[window.innerWidth, window.innerHeight]")
#' pz_close(page)
#'
#' @examplesIf paparazzi:::examples_run("shiny")
#' # An app directory runs in a background R process that the page owns.
#' # pz_open() returns once Shiny has connected and gone idle.
#' page <- pz_open(pz_example("tasks-app"))
#' pz_get_text(page, target = "#summary")
#' pz_close(page) # also stops the app
#'
#' @export
pz_open <- function(
  x,
  ...,
  browser_context = NULL,
  wait = c("auto", "load", "shiny", "none"),
  timeout = 10,
  shiny_options = list(),
  envvars = NULL
) {
  device_dots <- device_check_dots(list2(...))
  check_number_decimal(timeout, min = 0)
  wait <- arg_match(wait)
  if (!is.list(shiny_options)) {
    stop_input_type(shiny_options, "a list")
  }
  if (!is.null(envvars) && !is.character(envvars)) {
    stop_input_type(envvars, "a character vector")
  }

  browser_context <- check_browser_context(browser_context)
  if (!is.null(browser_context) && inherits(x, "ChromoteSession")) {
    cli::cli_abort(
      c(
        "{.arg browser_context} can't be combined with an existing {.cls ChromoteSession}.",
        i = "The session already belongs to a browser target and can't be moved into another browser context."
      ),
      class = "paparazzi_error_input"
    )
  }

  if (inherits(x, "ChromoteSession")) {
    page <- PaparazziPage$new(session = x, timeout = timeout)
    device_open(page, device_dots)
    if (identical(wait, "shiny")) {
      pz_wait_for_shiny_idle(page, timeout = page$default_timeout)
    }
    return(page)
  }

  owned_app <- NULL
  shared_app <- if (inherits(x, "PaparazziServe")) x else NULL
  kind <- if (inherits(x, "PaparazziServe")) x$backend else serve_kind(x)
  is_app <- if (inherits(x, "PaparazziServe")) {
    identical(x$wait, "shiny")
  } else {
    identical(kind, "shiny")
  }
  if (inherits(x, "PaparazziServe")) {
    url <- x$url
  } else if (!is.null(kind)) {
    owned_app <- serve_open(x, kind, shiny_options, envvars, timeout)
    withr::defer(if (!is.null(owned_app)) owned_app$stop())
    url <- owned_app$url
  } else {
    url <- open_target_url(x)
  }
  wait <- open_wait_mode(wait, is_app)
  session <- if (is.null(browser_context)) {
    open_default_browser()
    chromote::ChromoteSession$new()
  } else {
    open_context_session(browser_context)
  }
  page <- PaparazziPage$new(
    session = session,
    timeout = timeout,
    owned_app = owned_app,
    shared_app = shared_app,
    browser_context = browser_context
  )
  owned_app <- NULL
  ok <- FALSE
  withr::defer(if (!ok) try(page$close(), silent = TRUE))

  device_open(page, device_dots)

  navigated <- if (identical(wait, "shiny")) {
    session$Page$frameNavigated(wait_ = FALSE)
  } else if (identical(wait, "load")) {
    resolve_navigated <- NULL
    event <- promises::promise(function(resolve, reject) {
      resolve_navigated <<- resolve
    })
    cancel_navigated <- session$Page$frameNavigated(
      callback_ = resolve_navigated
    )
    # A same-document navigation emits no frameNavigated event; unlike the
    # event promise, a callback can be removed before the session closes.
    withr::defer(cancel_navigated())
    event
  }
  nav <- session$Page$navigate(url)
  nav_check_response(nav, url)
  if (wait %in% c("load", "shiny") && !is.null(nav$loaderId)) {
    nav_await(page, navigated, what = "page navigation")
  }
  if (identical(wait, "load")) {
    wait_for_load(page, timeout = page$default_timeout)
    device_css_reapply(page)
  } else if (identical(wait, "shiny")) {
    pz_wait_for_shiny_idle(page, timeout = page$default_timeout)
    device_css_reapply(page)
  }

  ok <- TRUE
  page
}

#' Close a page or browser context
#'
#' Closes the page's browser session and any server it started. A page
#' opened from a shared serving handle leaves the server running.
#' Closing an already-closed page is a no-op.
#' Closing a browser context from [pz_browser_context()] closes every
#' page still open in it, then discards the browser-side state; closing
#' a closed context is a no-op.
#'
#' Closing also works after the browser side is gone. A page whose tab was
#' closed outside paparazzi, whose browser context was disposed, or whose
#' browser disconnected or exited already reports closed; `pz_close()`
#' still stops its recording and the app it started, and skips the browser
#' commands that can no longer succeed. Closing a browser context whose
#' browser is gone, or that was disposed outside paparazzi, closes its pages
#' and marks the handle closed without error. A browser-side failure on a
#' live browser still raises, and leaves the context open so a later
#' `pz_close()` can retry.
#'
#' @param page A `PaparazziPage` from [pz_open()], or any context on it
#'   (such as the end of a chain), or a browser context from
#'   [pz_browser_context()]. A chain from [pz_record_start()] whose
#'   recording is still running stops and writes it first.
#'
#' @return The page, invisibly.
#'
#' @examplesIf paparazzi:::examples_run()
#' page <- pz_open(pz_example("tasks"))
#' pz_close(page)
#'
#' # Closing a closed page does nothing
#' pz_close(page)
#'
#' @export
pz_close <- function(page) {
  if (inherits(page, "PaparazziBrowserContext")) {
    page$close()
    return(invisible(page))
  }
  if (inherits(page, "PaparazziContext")) {
    recording <- ctx_recording(page)
    ctx <- page
    page <- page$page
    # A lost page can't encode anything; page$close() below still stops
    # and discards its recorder.
    if (recording && !page$is_closed()) {
      on.exit(page$close(), add = TRUE)
      pz_record_stop(ctx)
    }
  }
  check_page(
    page,
    what = "a page from {.fn pz_open} or a browser context from {.fn pz_browser_context}"
  )
  page$close()
  invisible(page)
}

#' Open a page that closes when a block or calling frame exits
#'
#' [pz_with_page()] evaluates `code` with the page open and closes it on exit,
#' including on error. [pz_local_page()] opens a page and closes it when the
#' calling frame (e.g. a test) exits, via [withr::defer()]. Both accept an
#' already-open page or context (e.g. the staged result of [pz_stage()]) or
#' anything [pz_open()] accepts, and always close the underlying page on
#' exit: the block owns the resource. A context is passed through as itself,
#' so its staged settings reach the code it flows into.
#'
#' @param x An open page or context, or anything [pz_open()] accepts.
#' @param code Code to run while the page is open. An expression (evaluated
#'   as-is; useful when `x` is an already-open page the code can reference)
#'   or a function, called with the page (or context) as its only argument. A
#'   braced `{ }` block is always treated as an expression, even if it
#'   returns a function.
#' @param ... Passed to [pz_open()] when `x` is not already a page or
#'   context, including `browser_context` from [pz_browser_context()].
#'   The helpers manage the page only: a browser context passed through
#'   `...` keeps its own lifecycle.
#' @param .env The frame whose exit closes the page.
#'
#' @return [pz_with_page()] returns the page (or context) invisibly;
#'   [pz_local_page()] returns it visibly.
#'
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' path <- file.path(tempdir(), "task-list.png")
#'
#' # The page closes when the function returns, even if it errors
#' pz_with_page(pz_example("tasks"), function(page) {
#'   pz_screenshot(page, path, frame = ".task-list")
#' })
#' file.exists(path)
#'
#' # pz_local_page() ties the page to the calling function, e.g. a test
#' count_tasks <- function() {
#'   page <- pz_local_page(pz_example("tasks"))
#'   pz_get_count(page, target = ".task")
#' }
#' count_tasks()
#'
#' @export
pz_with_page <- function(x, code, ...) {
  # A context (e.g. the staged result of pz_stage()) manages the
  # lifetime of its root page but flows through `code` as itself, so
  # staging survives into the block.
  if (inherits(x, "PaparazziContext")) {
    page <- x$page
  } else {
    page <- x <- pz_open(x, ...)
  }
  withr::defer(pz_close(page))
  expr <- substitute(code)
  value <- eval(expr, envir = parent.frame())
  is_block <- is.call(expr) && identical(expr[[1]], quote(`{`))
  if (!is_block && is_function(value)) {
    value <- value(x)
  }
  invisible(x)
}

#' @rdname pz_with_page
#' @export
pz_local_page <- function(x, ..., .env = caller_env()) {
  if (inherits(x, "PaparazziContext")) {
    page <- x$page
  } else {
    page <- x <- pz_open(x, ...)
  }
  withr::defer(pz_close(page), envir = .env)
  x
}

# Chrome deletes its default headless profile (a scoped_dir* under the user's
# Chrome-headless directory) only on a graceful Browser.close, so a browser
# that exits any other way leaks it. A profile under tempdir() goes away with
# the R session. Checked on every open because chromote's
# default_chromote_object() would silently replace a dead default without
# the profile. Remove once chromote passes its own --user-data-dir
# (rstudio/chromote#239).
open_default_browser <- function() {
  if (chromote::has_default_chromote_object()) {
    return(invisible())
  }
  # Explicit args, not set_chrome_args(): a global --user-data-dir would be
  # reused by any later Chromote$new(), and Chrome allows one browser per
  # profile.
  args <- chromote::get_chrome_args()
  if (!any(startsWith(args, "--user-data-dir"))) {
    profile <- tempfile("chrome-profile-")
    args <- c(args, paste0("--user-data-dir=", profile))
  }
  browser <- chromote::Chromote$new(browser = chromote::Chrome$new(args = args))
  chromote::set_default_chromote_object(browser)
  invisible()
}

open_wait_mode <- function(wait, is_shiny_app) {
  if (!identical(wait, "auto")) {
    return(wait)
  }
  if (is_shiny_app) {
    return("shiny")
  }
  "load"
}

open_target_url <- function(x, call = caller_env()) {
  if (inherits(x, "shiny.appobj")) {
    cli::cli_abort(
      c(
        "Shiny app objects can't be opened directly.",
        i = "Use {.fn pz_serve_shiny} with an app directory or R file, or pass a running app's URL to {.fn pz_open}."
      ),
      class = "paparazzi_error_unsupported",
      call = call
    )
  }
  if (!is_string(x)) {
    cli::cli_abort(
      "{.arg x} must be a URL, a supported local path, a serving handle, or a ChromoteSession; not {.obj_type_friendly {x}}.",
      class = "paparazzi_error_input",
      call = call
    )
  }
  if (file.exists(x)) {
    return(file_url(x))
  }
  # Real schemes have 2+ characters; single-letter "schemes" are drive letters.
  if (grepl("^[a-zA-Z][a-zA-Z0-9+.-]+:", x)) {
    return(x)
  }
  cli::cli_abort(
    c(
      "{.arg x} is neither a URL nor an existing file: {.val {x}}",
      i = "URLs need a scheme, e.g. \"https://example.com\"."
    ),
    class = "paparazzi_error_input",
    call = call
  )
}

is_shiny_app_file <- function(name) {
  if (name %in% c("app.R", "app.r")) {
    return(TRUE)
  }

  grepl("^(app[_-].+|.+[_-]app)[.]R$", name)
}

file_url <- function(path) {
  path <- normalizePath(path, winslash = "/", mustWork = TRUE)
  segs <- strsplit(path, "/", fixed = TRUE)[[1]]
  enc <- map_chr(
    segs,
    function(seg) {
      if (grepl("^[A-Za-z]:$", seg)) {
        seg
      } else {
        utils::URLencode(seg, reserved = TRUE, repeated = TRUE)
      }
    }
  )
  path <- paste(enc, collapse = "/")
  if (!startsWith(path, "/")) {
    path <- paste0("/", path)
  }
  paste0("file://", path)
}

wait_for_load <- function(page, timeout, call = caller_env()) {
  deadline <- Sys.time() + timeout
  pz_poll(
    fn = function() {
      remaining <- as.numeric(difftime(deadline, Sys.time(), units = "secs"))
      isTRUE(tryCatch(
        pz_evaluate(
          page,
          "document.readyState === 'complete'",
          timeout = max(remaining, 0.1)
        ),
        error = function(e) FALSE
      ))
    },
    timeout = timeout,
    # Load settles in milliseconds; the default 0.1s poll interval would
    # dominate the wait on every page open.
    interval = 0.02,
    loop = page$child_loop,
    what = "page load",
    call = call
  )
  invisible(page)
}
