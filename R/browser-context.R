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
#' [pz_local_browser_context()] defers [pz_close()] in the frame that
#' called it, or in `.env`, so the context closes when that function or
#' test exits -- whether it returns normally or errors. It mirrors
#' [pz_local_page()] and suits the common case of a single isolated test
#' page:
#'
#' ```r
#' task_count <- function() {
#'   browser_context <- pz_local_browser_context()
#'   page <- pz_open(pz_example("tasks"), browser_context = browser_context)
#'   pz_evaluate(page, "document.querySelectorAll('.task').length")
#' }
#' ```
#'
#' [pz_with_browser_context()] creates the context, evaluates `code`, and
#' closes the context when `code` finishes, including on error. It follows
#' [pz_with_page()]'s conventions: a braced `{ }` block is evaluated
#' as-is, and any other expression whose value is a function is called
#' with the new browser context as its only argument. It returns the
#' context invisibly.
#'
#' Both helpers arrange the deterministic cleanup. A garbage-collection
#' finalizer is a backstop, not the primary lifecycle contract: a context
#' handle that is simply dropped is disposed fire-and-forget, without
#' waiting or pumping the event loop, and its disposal errors -- the
#' browser may already be gone -- are handled rather than left as an
#' unhandled rejection. Contexts are also created with disposal-on-detach,
#' so Chrome itself destroys a context whose browser process exits or whose
#' CDP connection disconnects.
#'
#' ## Browser loss and stale handles
#'
#' Chrome owns the browser-side context, so process exit, a dropped
#' connection, or a context disposed outside paparazzi destroys it and
#' its browser-side state; paparazzi can't bring either back. What
#' paparazzi owns is the local side. After such a loss every page in the
#' context reports closed, and [pz_close()] on a page or on the context
#' still runs local cleanup where it can -- stopping recordings and the
#' apps the pages started -- skips the browser commands that can no longer
#' succeed, and is safe to repeat. Closing a context whose browser-side
#' context is already gone is not an error. A disposal that fails on a live
#' browser for any other reason is an error, and leaves the context open
#' so a later [pz_close()] can retry.
#'
#' A handle whose context is gone is *stale*. Passing it to [pz_open()]
#' fails with an error of class `paparazzi_error_lost` (which is also a
#' `paparazzi_error_closed`) that names the loss, as opposed to the plain
#' `paparazzi_error_closed` for a handle you closed yourself, and to
#' `paparazzi_error_input` for something that was never a browser context.
#' A stale handle is never recreated, in the same browser or another one.
#' Opening with a handle checks that the context still exists, which costs
#' one browser round trip.
#'
#' Closing a [chromote::Chromote] browser doesn't clean up paparazzi's
#' R-side objects automatically; that would need support in chromote
#' itself. Close pages or the context first, or call [pz_close()] afterward
#' to run the local cleanup.
#'
#' @param browser A [chromote::Chromote] browser to create the context in,
#'   or `NULL` (the default) to use paparazzi's default browser, starting
#'   it if none is running. An explicit browser is retained as the
#'   context's own, regardless of later changes to the default browser.
#'   A [chromote::ChromoteSession] is rejected: a session is one target
#'   inside a browser, not a browser itself; pass the browser that owns it
#'   (`session$parent`) instead.
#' @param code Code to run with the browser context open. An expression
#'   (evaluated as-is) or a function, called with the browser context as
#'   its only argument. A braced `{ }` block is always treated as an
#'   expression, even if it returns a function.
#' @param .env The frame whose exit closes the context.
#'
#' @return A `PaparazziBrowserContext` handle. [pz_with_browser_context()]
#'   returns it invisibly.
#'
#' @examplesIf paparazzi:::examples_run("httpuv", site = TRUE)
#' # Pages in one context share browser-side state across page lifetimes.
#' # Serve the app once so both pages share an origin: localStorage is
#' # per origin, and pz_open() on a file starts a new server each time.
#' server <- pz_serve_static(pz_example("tasks"))
#' # (A context abandoned midway is disposed by a finalizer when it is
#' # garbage collected.)
#' browser_context <- pz_browser_context()
#'
#' first <- pz_open(server, browser_context = browser_context)
#' pz_evaluate(first, "localStorage.setItem('paparazzi-example', 'one')")
#' pz_close(first)
#'
#' second <- pz_open(server, browser_context = browser_context)
#' pz_evaluate(second, "localStorage.getItem('paparazzi-example')")
#' pz_close(second)
#' pz_close(browser_context)
#' server$stop()
#'
#' # Frame-managed: the context closes when the calling function exits,
#' # even if it errors
#' task_count <- function() {
#'   browser_context <- pz_local_browser_context()
#'   page <- pz_open(pz_example("tasks"), browser_context = browser_context)
#'   pz_evaluate(page, "document.querySelectorAll('.task').length")
#' }
#' task_count()
#'
#' # Block-managed: the context closes when the block exits, even on error
#' pz_with_browser_context(function(browser_context) {
#'   page <- pz_open(pz_example("tasks"), browser_context = browser_context)
#'   pz_evaluate(page, "localStorage.setItem('paparazzi-example', 'one')")
#' })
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
  # disposeOnDetach is a backstop, not the lifecycle contract: Chrome
  # destroys the context itself when the browser process exits or the CDP
  # connection disconnects. Managed close still disposes explicitly.
  id <- browser$Target$createBrowserContext(
    disposeOnDetach = TRUE,
    wait_ = TRUE
  )$browserContextId
  PaparazziBrowserContext$new(browser, id)
}

#' @rdname pz_browser_context
#' @export
pz_local_browser_context <- function(browser = NULL, .env = caller_env()) {
  if (!is.null(browser)) {
    check_chromote(browser)
  }
  context <- pz_browser_context(browser)
  withr::defer(pz_close(context), envir = .env)
  context
}

#' @rdname pz_browser_context
#' @export
pz_with_browser_context <- function(code, browser = NULL) {
  if (!is.null(browser)) {
    check_chromote(browser)
  }
  context <- pz_browser_context(browser)
  withr::defer(pz_close(context))
  expr <- substitute(code)
  value <- eval(expr, envir = parent.frame())
  is_block <- is.call(expr) && identical(expr[[1]], quote(`{`))
  if (!is_block && is_function(value)) {
    value <- value(context)
  }
  invisible(context)
}

# Chrome's CDP errors for a target or browser context that no longer exists.
# These are the "already gone" cases cleanup treats as done; chromote
# surfaces the CDP message in the error text.
cdp_target_gone <- function(cnd) {
  grepl("No target with given id found", conditionMessage(cnd), fixed = TRUE)
}

cdp_context_gone <- function(cnd) {
  grepl("Failed to find context with id", conditionMessage(cnd), fixed = TRUE)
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
    #
    # Chrome owns the browser-side context, so a context that is already
    # gone -- its browser disconnected or exited, or it was disposed outside
    # paparazzi -- counts as disposed: local cleanup above still ran, and
    # the handle is marked closed (and lost). A disposal that fails on a
    # live browser for any other reason raises and leaves the context open,
    # so a later close can retry. A page that fails to close for a reason
    # other than being gone does not stop the rest: the first such error is
    # raised after every page closed and the context was disposed. If
    # disposal fails too, that error is raised instead.
    close = function() {
      if (private$closed_) {
        return(invisible(self))
      }
      private$closed_ <- TRUE
      pages <- private$pages_
      page_error <- NULL
      for (page in pages) {
        # A page that is already gone closes quietly (PaparazziPage$close()
        # absorbs a lost browser or target), so an error here is a real
        # failure. Keep closing the rest and dispose, then raise the first
        # one so the leak is visible.
        tryCatch(
          page$close(),
          error = function(cnd) {
            page_error <<- page_error %||% cnd
          }
        )
      }
      private$dispose()
      if (!is.null(page_error)) {
        stop(page_error)
      }
      invisible(self)
    },

    # A context whose browser is gone reports closed even before close()
    # ran; close() still runs local cleanup for it.
    is_closed = function() {
      private$closed_ || !self$chromote$is_active()
    },

    # Internal: did close() find the browser-side context already gone,
    # rather than disposing it? Lost handles are stale, not just closed.
    is_lost = function() {
      private$lost_
    },

    # Internal: reconcile the handle with the browser before it is reused.
    # A disconnected browser or an externally disposed context closes the
    # handle through the ordinary close path, which runs the local cleanup.
    # An externally disposed context in a live browser has no CDP event, so
    # it takes one synchronous query; never call this from a finalizer.
    reconcile = function() {
      if (private$closed_) {
        return(invisible(self))
      }
      if (self$chromote$is_active()) {
        ids <- self$chromote$Target$getBrowserContexts(
          wait_ = TRUE
        )$browserContextIds
        if (private$id_ %in% unlist(ids)) {
          return(invisible(self))
        }
      }
      self$close()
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
      state <- if (self$is_closed()) " (closed)" else ""
      cli::cat_line("<paparazzi browser context>", state)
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
    closed_ = FALSE,
    lost_ = FALSE,

    # Dispose the CDP browser context, treating "already gone" as done.
    dispose = function() {
      chromote <- private$chromote_
      if (!chromote$is_active()) {
        private$lost_ <- TRUE
        return(invisible())
      }
      tryCatch(
        chromote$Target$disposeBrowserContext(
          browserContextId = private$id_,
          wait_ = TRUE
        ),
        error = function(cnd) {
          if (cdp_context_gone(cnd) || !chromote$is_active()) {
            private$lost_ <- TRUE
          } else {
            private$closed_ <- FALSE
            stop(cnd)
          }
        }
      )
      invisible()
    },

    # The finalizer's disposal must stay fire-and-forget: a synchronous
    # chromote wait there can pump the event loop at an unsafe time. The
    # error callback absorbs failures (the browser is often already gone)
    # so the background promise can't become an unhandled rejection.
    dispose_background = function() {
      if (!self$chromote$is_active()) {
        return(invisible())
      }
      try(
        self$chromote$Target$disposeBrowserContext(
          browserContextId = private$id_,
          error_ = function(err) invisible(NULL),
          wait_ = FALSE
        ),
        silent = TRUE
      )
      invisible()
    },

    finalize = function() {
      if (private$closed_) {
        return(invisible())
      }
      private$dispose_background()
    }
  )
)
