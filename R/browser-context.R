#' Open a browser context
#'
#' Creates an isolated container for browser-side state -- cookies,
#' localStorage, sessionStorage, IndexedDB, and cache -- and returns a
#' `PaparazziBrowserContext` handle. Pages opened in the same browser
#' context share that state the way tabs in one browser profile do;
#' separate browser contexts start independently, and a fresh context
#' starts clean even on an origin another page has dirtied.
#'
#' @details
#' Browser contexts isolate **browser-side** state only. A Shiny app's R
#' process, its server-side state, the filesystem, and the app's port are
#' not isolated by a browser context.
#'
#' Existing [pz_open()] calls keep using Chrome's default browser context;
#' browser-state isolation is opt-in through `browser_context`.
#'
#' ## Lifecycle
#'
#' A browser context can outlive any of its pages, and closing one page
#' leaves the context, its state, and its sibling pages alive. Closing the
#' context closes every page still open in it through the normal
#' [pz_close()] path, then discards the browser-side state. Closing a
#' closed context is a no-op.
#'
#' The family supports three cleanup styles; all three create the same
#' kind of resource and differ only in how cleanup is arranged:
#'
#' ```r
#' # Caller-managed: cleanup is arranged by the caller
#' browser_context <- pz_browser_context()
#' withr::defer(pz_close(browser_context))
#'
#' # Frame-managed: closes when the calling test or function exits
#' browser_context <- pz_local_browser_context()
#'
#' # Block-managed: closes when the block exits
#' pz_with_browser_context(function(browser_context) {
#'   page <- pz_open(url, browser_context = browser_context)
#' })
#' ```
#'
#' @param browser A [chromote::Chromote] browser to create the context in,
#'   or `NULL` (the default) to use paparazzi's default browser, starting
#'   it if none is running. An explicit browser is retained as the
#'   context's own, regardless of later changes to the default browser.
#'
#' @return A `PaparazziBrowserContext` handle.
#'
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' # Pages in one context share browser-side state across page lifetimes
#' browser_context <- pz_browser_context()
#' withr::defer(pz_close(browser_context))
#'
#' first <- pz_open(pz_example("tasks"), browser_context = browser_context)
#' pz_evaluate(first, "localStorage.setItem('paparazzi-example', 'one')")
#' pz_close(first)
#'
#' second <- pz_open(pz_example("tasks"), browser_context = browser_context)
#' pz_evaluate(second, "localStorage.getItem('paparazzi-example')")
#' pz_close(second)
#' pz_close(browser_context)
#' @seealso [pz_open()] for the `browser_context` argument, and
#'   [pz_close()] for closing.
#' @export
pz_browser_context <- function(browser = NULL) {
  if (is.null(browser)) {
    open_default_browser()
    browser <- chromote::default_chromote_object()
  } else {
    check_chromote(browser)
  }
  id <- browser$Target$createBrowserContext(wait_ = TRUE)$browserContextId
  PaparazziBrowserContext$new(browser, id)
}

check_browser_context <- function(
  browser_context,
  arg = caller_arg(browser_context),
  call = caller_env()
) {
  if (is.null(browser_context)) {
    return(invisible(NULL))
  }
  if (!inherits(browser_context, "PaparazziBrowserContext")) {
    stop_input_type(
      browser_context,
      "a browser context from pz_browser_context()",
      arg = arg,
      call = call
    )
  }
  if (browser_context$is_closed()) {
    cli::cli_abort(
      "{.arg {arg}} has already been closed.",
      class = "paparazzi_error_input",
      call = call
    )
  }
  invisible(browser_context)
}

check_chromote <- function(browser, call = caller_env()) {
  if (!inherits(browser, "Chromote")) {
    stop_input_type(
      browser,
      "a chromote::Chromote browser",
      arg = "browser",
      call = call
    )
  }
  invisible(browser)
}

# Attaching chromote to an existing target skips chromote's own default
# viewport setup (applied only when chromote creates the target itself), so
# paparazzi re-applies the same 992 by 1323 defaults here, before navigation
# or device overrides, to keep context-created pages visually identical to
# ordinary pages.
open_context_session <- function(context) {
  chromote <- context$chromote
  target_id <- chromote$Target$createTarget(
    url = "about:blank",
    browserContextId = context$id,
    wait_ = TRUE
  )$targetId
  # The page and its pz_open() rollback don't exist yet, so a failed attach
  # or viewport setup must close what this helper created: the attached
  # session, or the bare target. Otherwise the about:blank target stays
  # orphaned in the context until the whole context is closed.
  session <- NULL
  tryCatch(
    {
      session <- chromote::ChromoteSession$new(
        targetId = target_id,
        parent = chromote
      )
      session$set_viewport_size(992, 1323)
      session
    },
    error = function(cnd) {
      if (is.null(session)) {
        try(
          chromote$Target$closeTarget(targetId = target_id, wait_ = TRUE),
          silent = TRUE
        )
      } else {
        try(session$close(), silent = TRUE)
      }
      stop(cnd)
    }
  )
}

# A browser context is a browser-state container, deliberately not a
# PaparazziContext: page chaining state (scope, staging, recording) belongs
# to pages, while this handle owns only browser-side state, its tracked
# pages, and the close lifecycle.
PaparazziBrowserContext <- R6::R6Class(
  "PaparazziBrowserContext",
  public = list(
    initialize = function(chromote, id) {
      stopifnot(inherits(chromote, "Chromote"))
      private$chromote_ <- chromote
      private$id_ <- id
    },

    # One ordered close path: close every tracked page through the normal
    # paparazzi page-close path first -- pages deregister themselves, so no
    # recursive context close happens -- then dispose the CDP browser
    # context. Disposal closes any target paparazzi didn't track and marks
    # chromote's sessions inactive without updating their paparazzi closed
    # state, which is why pages must close first.
    close = function() {
      if (private$closed_) {
        return(invisible(self))
      }
      private$closed_ <- TRUE
      pages <- private$pages_
      for (page in pages) {
        try(page$close(), silent = TRUE)
      }
      self$chromote$Target$disposeBrowserContext(
        browserContextId = private$id_,
        wait_ = TRUE
      )
      invisible(self)
    },

    is_closed = function() {
      private$closed_
    },

    # Internal: called by PaparazziPage$new() and PaparazziPage$close().
    register_page = function(page) {
      private$pages_ <- c(private$pages_, list(page))
      invisible(page)
    },

    deregister_page = function(page) {
      private$pages_ <- Filter(
        function(tracked) !identical(tracked, page),
        private$pages_
      )
      invisible(page)
    },

    print = function(...) {
      state <- if (private$closed_) " (closed)" else ""
      cli::cat_line("<paparazzi browser context>{state}")
      invisible(self)
    }
  ),
  active = list(
    # The context's originating `Chromote` browser (read-only).
    chromote = function() {
      private$chromote_
    },

    # The CDP browser-context ID (read-only).
    id = function() {
      private$id_
    }
  ),
  private = list(
    chromote_ = NULL,
    id_ = NULL,
    pages_ = list(),
    closed_ = FALSE
  )
)
