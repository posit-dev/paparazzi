# Browser-context tests assert observable browser-side state on real HTTP
# fixture origins: localStorage and cookies need a real origin, so these
# tests never use file:// for storage semantics.

context_fixture_file <- function() {
  test_path("fixtures", "browser-context.html")
}

local_context_page <- function(
  x = context_fixture_file(),
  ...,
  .env = parent.frame()
) {
  local_page(x, ..., .env = .env)
}

# A browser context that closes when the calling test exits.
local_context <- function(..., .env = parent.frame()) {
  skip_if_no_chrome()
  context <- pz_browser_context(...)
  withr::defer(try(pz_close(context), silent = TRUE), envir = .env)
  context
}

# The CDP browser context itself is gone from the browser, i.e. its
# remaining targets were disposed, not just the R handle marked closed.
expect_context_disposed <- function(context) {
  ids <- context$chromote$Target$getBrowserContexts()$browserContextIds
  expect_false(context$id %in% ids)
}

storage_set <- function(page, key, value) {
  pz_evaluate(
    page,
    sprintf("localStorage.setItem(%s, %s)", deparse(key), deparse(value))
  )
  invisible()
}

storage_get <- function(page, key) {
  pz_evaluate(page, sprintf("localStorage.getItem(%s)", deparse(key)))
}

cookie_set <- function(page, value) {
  pz_evaluate(page, sprintf("document.cookie = %s", deparse(value)))
  invisible()
}

cookie_get <- function(page) {
  pz_evaluate(page, "document.cookie")
}

test_that("pz_open keeps using Chrome's default browser context by default", {
  first <- local_context_page()
  storage_set(first, "pz-default", "one")

  second <- local_context_page()
  expect_identical(storage_get(second, "pz-default"), "one")
})

test_that("a fresh browser context starts clean on a dirtied origin", {
  dirty <- local_context_page()
  storage_set(dirty, "pz-clean", "one")
  cookie_set(dirty, "pz-clean-cookie=one")
  expect_identical(storage_get(dirty, "pz-clean"), "one")

  context <- local_context()
  page <- local_context_page(browser_context = context)
  expect_null(storage_get(page, "pz-clean"))
  expect_false(grepl("pz-clean-cookie", cookie_get(page), fixed = TRUE))
})

test_that("pages in one browser context share localStorage and cookies", {
  context <- local_context()
  first <- local_context_page(browser_context = context)
  second <- local_context_page(browser_context = context)

  storage_set(first, "pz-shared", "one")
  cookie_set(first, "pz-shared=one")
  expect_identical(storage_get(second, "pz-shared"), "one")
  expect_match(cookie_get(second), "pz-shared=one", fixed = TRUE)
})

test_that("separate browser contexts share neither storage nor cookies", {
  one <- local_context()
  two <- local_context()
  first <- local_context_page(browser_context = one)
  second <- local_context_page(browser_context = two)

  storage_set(first, "pz-separate", "one")
  cookie_set(first, "pz-separate=one")
  expect_null(storage_get(second, "pz-separate"))
  expect_false(grepl("pz-separate", cookie_get(second), fixed = TRUE))
})

test_that("browser-side state survives closing one page and opening another", {
  context <- local_context()
  first <- local_context_page(browser_context = context)
  storage_set(first, "pz-survives", "one")

  pz_close(first)
  second <- local_context_page(browser_context = context)
  expect_identical(storage_get(second, "pz-survives"), "one")
})

test_that("closing one page leaves its context and sibling pages alive", {
  context <- local_context()
  first <- local_context_page(browser_context = context)
  second <- local_context_page(browser_context = context)

  pz_close(first)
  expect_true(first$is_closed())
  expect_false(second$is_closed())
  expect_false(context$is_closed())
})

test_that("pz_close on a browser context closes its pages and disposes it", {
  skip_if_no_chrome()
  context <- pz_browser_context()
  first <- local_context_page(browser_context = context)
  second <- local_context_page(browser_context = context)
  ids <- context$chromote$Target$getBrowserContexts()$browserContextIds
  expect_true(context$id %in% ids)

  pz_close(context)
  expect_true(first$is_closed())
  expect_true(second$is_closed())
  expect_true(context$is_closed())
  ids <- context$chromote$Target$getBrowserContexts()$browserContextIds
  expect_false(context$id %in% ids)
})

test_that("closing a browser context repeatedly is safe", {
  skip_if_no_chrome()
  context <- pz_browser_context()
  page <- local_context_page(browser_context = context)

  pz_close(context)
  pz_close(context)
  pz_close(page)
  expect_true(context$is_closed())
  expect_true(page$is_closed())
})

test_that("pz_open rejects a closed browser context before creating a target", {
  skip_if_no_chrome()
  context <- pz_browser_context()
  pz_close(context)

  local_mocked_bindings(
    open_context_session = function(context) {
      stop("open_context_session ran for a closed context")
    }
  )
  error <- expect_error(
    local_context_page(browser_context = context),
    "already been closed",
    class = "paparazzi_error_closed"
  )
  expect_match(conditionMessage(error), "pz_browser_context", fixed = TRUE)
})

# Browser-free validation matrix: the checkers run before any browser or
# target work, so wrong types fail without starting Chrome.
test_that("pz_browser_context() rejects invalid browsers without starting one", {
  session <- structure(list(), class = c("ChromoteSession", "Chromote"))
  page <- PaparazziPage$new(fake_session())
  ctx <- structure(list(page = page), class = "PaparazziContext")

  for (bad in list(session, page, ctx, "ctx-id", 1, list())) {
    error <- expect_error(
      pz_browser_context(bad),
      class = "paparazzi_error_input"
    )
    expect_match(conditionMessage(error), "browser")
    expect_identical(conditionCall(error), quote(pz_browser_context(bad)))
  }
})

test_that("pz_local_browser_context() and pz_with_browser_context() reject invalid browsers", {
  session <- structure(list(), class = c("ChromoteSession", "Chromote"))

  error <- expect_error(
    pz_local_browser_context(browser = session),
    "ChromoteSession",
    class = "paparazzi_error_input"
  )
  expect_identical(
    conditionCall(error),
    quote(pz_local_browser_context(browser = session))
  )

  error <- expect_error(
    pz_with_browser_context(function(ctx) NULL, browser = "ctx-id"),
    class = "paparazzi_error_input"
  )
  expect_match(conditionMessage(error), "browser")
  expect_identical(
    conditionCall(error),
    quote(pz_with_browser_context(function(ctx) NULL, browser = "ctx-id"))
  )
})

test_that("pz_open validates the browser_context argument before opening anything", {
  page <- PaparazziPage$new(fake_session())
  ctx <- structure(list(page = page), class = "PaparazziContext")

  for (bad in list("ctx-id", 1, page, ctx, list())) {
    error <- expect_error(
      pz_open("about:blank", browser_context = bad),
      class = "paparazzi_error_input"
    )
    expect_match(conditionMessage(error), "browser context")
    expect_identical(
      conditionCall(error),
      quote(pz_open("about:blank", browser_context = bad))
    )
  }
})

test_that("pz_close rejects inputs that are neither pages nor browser contexts", {
  session <- structure(list(), class = c("ChromoteSession", "Chromote"))
  for (bad in list("ctx-id", 1, session, list())) {
    error <- expect_error(pz_close(bad), class = "paparazzi_error_input")
    expect_match(conditionMessage(error), "pz_browser_context", fixed = TRUE)
    expect_identical(conditionCall(error), quote(pz_close(bad)))
  }
})

test_that("pz_open rejects browser_context with a ChromoteSession before opening", {
  # A PaparazziBrowserContext-shaped object stands in for a real context so
  # the session-combination rule is proven without Chrome; the live test
  # below covers the real handle.
  context <- structure(
    list(
      reconcile = function() invisible(),
      is_lost = function() FALSE,
      is_closed = function() FALSE
    ),
    class = "PaparazziBrowserContext"
  )
  session <- structure(list(), class = c("ChromoteSession", "Chromote"))

  error <- expect_error(
    pz_open(session, browser_context = context),
    "can't be combined",
    class = "paparazzi_error_input"
  )
  expect_identical(conditionCall(error)[[1]], quote(pz_open))
})

test_that("pz_open rejects browser_context with an existing ChromoteSession", {
  skip_if_no_chrome()
  context <- local_context()
  session <- chromote::ChromoteSession$new()
  withr::defer(session$close())

  expect_error(
    pz_open(session, browser_context = context),
    "can't be combined",
    class = "paparazzi_error_input"
  )
})

test_that("pz_browser_context(browser = NULL) starts the default browser and uses it", {
  skip_if_no_chrome()
  # A default must exist so the test can restore it after swapping in the
  # browser the mocked start installs.
  baseline <- pz_browser_context()
  withr::defer(pz_close(baseline))
  default_before <- chromote::default_chromote_object()

  browser <- chromote::Chromote$new()
  withr::defer(browser$close())
  started <- FALSE
  # Restore the real default browser however the test exits, before any
  # later test can see a swapped default.
  withr::defer(chromote::set_default_chromote_object(default_before))
  local_mocked_bindings(
    open_default_browser = function() {
      started <<- TRUE
      chromote::set_default_chromote_object(browser)
    }
  )

  context <- pz_browser_context()
  expect_true(started)
  expect_identical(context$chromote, browser)
})

test_that("a later default-browser change does not alter an existing context's pages", {
  skip_if_no_chrome()
  baseline <- pz_browser_context()
  withr::defer(pz_close(baseline))
  default_before <- chromote::default_chromote_object()

  browser <- chromote::Chromote$new()
  withr::defer(browser$close())
  context <- pz_browser_context(browser = browser)
  withr::defer(pz_close(context))

  # Pretend the default changed after the context was constructed.
  other <- chromote::Chromote$new()
  withr::defer(other$close())
  chromote::set_default_chromote_object(other)
  withr::defer(chromote::set_default_chromote_object(default_before))

  expect_identical(context$chromote, browser)
  page <- local_context_page(browser_context = context)
  expect_identical(page$session$parent, browser)
})

test_that("pz_browser_context() accepts an explicit browser", {
  skip_if_no_chrome()
  browser <- chromote::Chromote$new()
  withr::defer(browser$close())
  context <- local_context(browser = browser)

  page <- local_context_page(browser_context = context)
  expect_identical(page$session$parent, browser)
})

test_that("pz_local_page() forwards browser_context and leaves it open", {
  skip_if_no_chrome()
  context <- local_context()

  local({
    page <- local_context_page(browser_context = context)
    storage_set(page, "pz-forwarded", "one")
  })

  # The page closed with the frame, but the context and its state remain.
  expect_false(context$is_closed())
  page <- local_context_page(browser_context = context)
  expect_identical(storage_get(page, "pz-forwarded"), "one")
})

test_that("pz_local_browser_context closes on normal exit and on error", {
  skip_if_no_chrome()
  contexts <- list()

  expect_identical(
    local({
      context <- pz_local_browser_context()
      contexts[[1]] <<- context
      expect_false(context$is_closed())
      "ok"
    }),
    "ok"
  )
  expect_true(contexts[[1]]$is_closed())
  expect_context_disposed(contexts[[1]])

  expect_error(
    local({
      context <- pz_local_browser_context()
      contexts[[2]] <<- context
      stop("boom")
    }),
    "boom"
  )
  expect_true(contexts[[2]]$is_closed())
  expect_context_disposed(contexts[[2]])
})

test_that("pz_local_browser_context() accepts an explicit browser", {
  skip_if_no_chrome()
  browser <- chromote::Chromote$new()
  withr::defer(browser$close())

  context <- local(pz_local_browser_context(browser = browser))
  expect_identical(context$chromote, browser)
  expect_true(context$is_closed())
})

test_that("pz_with_browser_context runs a function and returns the context invisibly", {
  skip_if_no_chrome()
  result <- withVisible(pz_with_browser_context(function(browser_context) {
    expect_s3_class(browser_context, "PaparazziBrowserContext")
    expect_false(browser_context$is_closed())
    page <- local_context_page(browser_context = browser_context)
    storage_set(page, "pz-block", "one")
  }))

  expect_false(result$visible)
  expect_s3_class(result$value, "PaparazziBrowserContext")
  expect_true(result$value$is_closed())
  expect_context_disposed(result$value)
})

test_that("pz_with_browser_context evaluates braced blocks like pz_with_page()", {
  skip_if_no_chrome()

  # A block runs as-is and its value does not change the return value.
  ran <- FALSE
  context <- pz_with_browser_context({
    ran <- TRUE
  })
  expect_true(ran)
  expect_s3_class(context, "PaparazziBrowserContext")
  expect_true(context$is_closed())
  expect_context_disposed(context)

  # A block returning a function is never called, matching pz_with_page().
  called <- FALSE
  pz_with_browser_context({
    function(browser_context) called <<- TRUE
  })
  expect_false(called)
})

test_that("pz_with_browser_context closes the context even when code errors", {
  skip_if_no_chrome()
  captured <- NULL

  expect_error(
    pz_with_browser_context(function(browser_context) {
      captured <<- browser_context
      page <- local_context_page(browser_context = browser_context)
      stop("boom")
    }),
    "boom"
  )
  expect_true(captured$is_closed())
  expect_context_disposed(captured)
})

# Stub the CDP disposal on the context's own browser so the finalizer path
# can be driven deterministically instead of relying on GC timing. Returns
# an environment whose `calls` field records every disposal invocation.
local_dispose_stub <- function(context, .env = parent.frame()) {
  disposals <- new.env(parent = emptyenv())
  disposals$calls <- list()
  chromote <- context$chromote
  real <- chromote$Target$disposeBrowserContext
  stub <- function(browserContextId, error_ = NULL, wait_ = TRUE, ...) {
    disposals$calls[[length(disposals$calls) + 1]] <<- list(
      id = browserContextId,
      wait_ = wait_,
      has_error_callback = !is.null(error_)
    )
    if (wait_) {
      # Only the finalizer's fire-and-forget path is stubbed; a managed
      # close must still really dispose the CDP browser context.
      return(real(browserContextId = browserContextId, wait_ = TRUE))
    }
    if (!is.null(error_)) {
      # A real background disposal rejects when the browser is gone; the
      # finalizer's error callback must absorb that without raising.
      error_(list(code = -32601, message = "browser is gone"))
    }
    invisible()
  }
  withr::defer(chromote$Target$disposeBrowserContext <- real, envir = .env)
  chromote$Target$disposeBrowserContext <- stub
  disposals
}

# Drives the R6 finalizer directly: GC timing would make the test flaky.
finalize_context <- function(context) {
  context$.__enclos_env__$private$finalize()
  invisible()
}

test_that("the last-resort finalizer disposes fire-and-forget without waiting", {
  skip_if_no_chrome()
  context <- local_context()
  disposals <- local_dispose_stub(context)

  finalize_context(context)

  expect_length(disposals$calls, 1)
  expect_identical(disposals$calls[[1]]$id, context$id)
  # Fire-and-forget: no synchronous wait, no event-loop pump.
  expect_false(disposals$calls[[1]]$wait_)
  # The error callback is in place, so a failed disposal can't become an
  # unhandled rejection; the stub above already exercised it.
  expect_true(disposals$calls[[1]]$has_error_callback)
})

test_that("the finalizer does nothing after a managed close", {
  skip_if_no_chrome()
  context <- local_context()
  disposals <- local_dispose_stub(context)

  pz_close(context)
  expect_length(disposals$calls, 1)
  expect_true(disposals$calls[[1]]$wait_)

  finalize_context(context)
  expect_length(disposals$calls, 1)
})

test_that("browser contexts are created with disposal-on-detach", {
  skip_if_no_chrome()
  browser <- chromote::Chromote$new()
  withr::defer(browser$close())

  chromote <- browser
  real <- chromote$Target$createBrowserContext
  flags <- list()
  withr::defer(chromote$Target$createBrowserContext <- real)
  chromote$Target$createBrowserContext <- function(
    disposeOnDetach = NULL,
    ...
  ) {
    flags <<- c(flags, list(list(disposeOnDetach = disposeOnDetach)))
    real(disposeOnDetach = disposeOnDetach, ...)
  }

  context <- local_context(browser = browser)
  expect_identical(flags[[1]]$disposeOnDetach, TRUE)
})

test_that("context-created pages match ordinary pages' initial viewport", {
  skip_if_no_chrome()
  context <- local_context()

  expect_equal(
    unlist(pz_evaluate(
      local_context_page(),
      "[window.innerWidth, window.innerHeight]"
    )),
    c(992, 1323)
  )
  page <- local_context_page(browser_context = context)
  expect_equal(
    unlist(pz_evaluate(page, "[window.innerWidth, window.innerHeight]")),
    c(992, 1323)
  )

  # Device overrides apply the same way on a context-created target.
  sized <- local_context_page(browser_context = context, width = 390)
  expect_equal(pz_evaluate(sized, "window.innerWidth"), 390)
})

# The context also collects Chrome's own service workers and browser_ui
# targets, so assert on page targets only; the target list can lag the
# closeTarget response, so poll rather than sample once. The final
# expectation fails loudly, naming the leaked targets, when the poll
# gives up.
expect_no_pages_in_context <- function(context, timeout = 2) {
  pages_in_context <- function() {
    remaining <- Filter(
      function(info) {
        identical(info$type, "page") &&
          identical(info$browserContextId, context$id)
      },
      context$chromote$Target$getTargets()$targetInfos
    )
    list(pass = length(remaining) == 0, remaining = remaining)
  }
  expect_retry(
    pages_in_context,
    timeout = timeout,
    loop = context$chromote$get_child_loop()
  )
  expect_equal(
    lapply(pages_in_context()$remaining, `[[`, "url"),
    list()
  )
}

test_that("a failed attach leaves no orphan target in the context", {
  skip_if_no_chrome()
  context <- local_context()

  local_mocked_bindings(
    ChromoteSession = list(new = function(...) stop("attach failed")),
    .package = "chromote"
  )
  expect_error(
    pz_open(context_fixture_file(), browser_context = context),
    "attach failed"
  )

  expect_no_pages_in_context(context)
})

# Device controls, navigation waits, Shiny waits, and app ownership must not
# change merely because chromote attached to an existing target in an
# explicit browser context. Each scenario compares a context-created page
# with the behavior the default-context tests already pin.

test_that("device overrides apply identically on default and context pages", {
  skip_if_no_chrome()
  context <- local_context()

  plain <- local_context_page(width = 800, height = 600)
  isolated <- local_context_page(
    browser_context = context,
    width = 800,
    height = 600
  )
  for (page in list(plain, isolated)) {
    expect_equal(pz_evaluate(page, "innerWidth"), 800)
    expect_equal(pz_evaluate(page, "innerHeight"), 600)
    # Setting a dimension switches the scale to 2 for sharp captures.
    expect_equal(pz_evaluate(page, "devicePixelRatio"), 2)
  }

  # Mobile emulation flips a page without a viewport meta to Chrome's
  # classic 980px fallback viewport, the observable the device tests pin
  # for the metrics override's mobile flag.
  pz_device(isolated, mobile = TRUE)
  expect_equal(pz_evaluate(isolated, "innerWidth"), 980)

  # Color emulation applies in the context regardless of the host's own
  # scheme, which the test cannot assume.
  pz_device(isolated, color_scheme = "dark")
  expect_true(
    pz_evaluate(isolated, "matchMedia('(prefers-color-scheme: dark)').matches")
  )
})

test_that("css zoom and viewport on a context page survive navigation", {
  skip_if_no_chrome()
  context <- local_context()
  # Applied through pz_open()'s dots: the destination document must arrive
  # zoomed and sized, not just the about:blank that was current at apply.
  # No mobile emulation here: the nav fixtures have no viewport meta, so a
  # mobile page renders at Chrome's 980px fallback width, not the override.
  page <- local_context_page(
    nav_fixture_url("a"),
    browser_context = context,
    width = 390,
    height = 844,
    zoom = 2,
    zoom_method = "css"
  )
  expect_identical(pz_evaluate(page, "document.title"), "paparazzi nav A")
  expect_equal(
    pz_evaluate(page, "getComputedStyle(document.documentElement).zoom"),
    "2"
  )
  expect_equal(pz_evaluate(page, "innerWidth"), 390)
  expect_equal(pz_evaluate(page, "innerHeight"), 844)

  pz_nav_goto(page, nav_fixture_url("b"))
  expect_identical(pz_evaluate(page, "document.title"), "paparazzi nav B")
  expect_equal(
    pz_evaluate(page, "getComputedStyle(document.documentElement).zoom"),
    "2"
  )
  expect_equal(pz_evaluate(page, "innerWidth"), 390)

  pz_nav_reload(page)
  expect_equal(
    pz_evaluate(page, "getComputedStyle(document.documentElement).zoom"),
    "2"
  )

  # zoom = 1 removes the effect, including for future documents.
  pz_device(page, zoom = 1)
  expect_equal(pz_evaluate(page, "document.documentElement.style.zoom"), "")
  pz_nav_goto(page, nav_fixture_url("a"))
  expect_identical(pz_evaluate(page, "document.title"), "paparazzi nav A")
  expect_equal(
    pz_evaluate(page, "getComputedStyle(document.documentElement).zoom"),
    "1"
  )
})

test_that("a failed open closes the page and leaves the context reusable", {
  skip_if_no_chrome()
  context <- local_context()

  expect_error(
    pz_open("http://127.0.0.1:1/", browser_context = context),
    class = "paparazzi_error_navigation"
  )
  # A device-setting failure fails even later in the same open path.
  expect_error(
    pz_open(
      context_fixture_file(),
      browser_context = context,
      timezone = "Mars/Olympus"
    ),
    "Invalid timezone"
  )
  # Both rollbacks must leave no partially created page behind. The
  # browser target list is the observable half; the registry half has no
  # behavioral proxy, so read the context's tracked pages directly.
  expect_no_pages_in_context(context)
  expect_equal(length(context$.__enclos_env__$private$pages_), 0)

  page <- local_context_page(browser_context = context)
  expect_equal(length(context$.__enclos_env__$private$pages_), 1)
  expect_equal(
    pz_evaluate(page, "document.getElementById('marker').innerText"),
    "browser context"
  )
})

test_that("requested Shiny waits behave the same in a browser context", {
  skip_if_no_chrome()
  skip_if_no_shiny()
  app <- local_shiny_app(shiny_app_fixture_dir())
  context <- local_context()

  page <- local_context_page(
    app,
    browser_context = context,
    wait = "shiny",
    timeout = 5
  )
  expect_true(wait_until(function() {
    grepl("hello paparazzi", pz_evaluate(page, "document.body.innerText"))
  }))
  # Closing one page leaves the borrowed context alive for its siblings.
  pz_close(page)
  expect_false(context$is_closed())

  # The requested wait rejects non-Shiny targets in a context, too.
  expect_error(
    pz_open(
      context_fixture_file(),
      browser_context = context,
      wait = "shiny",
      timeout = 3
    ),
    "not a Shiny page",
    class = "paparazzi_error_unsupported"
  )
})

test_that("closing a context stops recordings and owned apps, not shared apps", {
  skip_if_no_chrome()
  skip_if_no_shiny()
  skip_if_no_av()
  context <- local_context()
  shared <- local_shiny_app(shiny_app_fixture_dir())

  owned <- pz_open(
    shiny_app_fixture_dir(),
    browser_context = context,
    width = 390,
    shiny_options = list(quiet = TRUE)
  )
  shared_page <- local_context_page(shared, browser_context = context)
  recording_page <- local_context_page(browser_context = context)
  # The recorder must be active before the close: context close stops the
  # page's recording through the normal page-close path.
  out <- tempfile(fileext = ".webm")
  pz_record_start(recording_page, out)
  rec <- page_recorder(recording_page)
  expect_true(rec$active)
  owned_port <- as.integer(pz_evaluate(owned, "location.port"))

  for (page in list(owned, shared_page)) {
    expect_true(wait_until(function() {
      grepl("hello paparazzi", pz_evaluate(page, "document.body.innerText"))
    }))
  }

  pz_close(context)
  for (page in list(owned, shared_page, recording_page)) {
    expect_true(page$is_closed())
  }
  expect_false(rec$active)
  expect_null(page_recorder(recording_page))
  # The page-owned app process stops through the normal page-close path...
  expect_true(wait_until(function() !app_port_reachable(owned_port)))
  # ...while the shared PaparazziServe outlives every page in the context.
  expect_true(shared$is_running())
  expect_true(app_port_reachable(shared$port))
  expect_context_disposed(context)
  expect_no_pages_in_context(context)
})

# --- Browser loss and external disposal ------------------------------------
#
# Chrome owns the browser-side context; paparazzi owns truthful local
# cleanup. These tests destroy things behind paparazzi's back on dedicated
# explicit browsers, never the shared default browser.

# A dedicated explicit browser that is shut down even if a test already
# killed or disconnected it.
local_explicit_browser <- function(.env = parent.frame()) {
  skip_if_no_chrome()
  browser <- chromote::Chromote$new()
  withr::defer(
    {
      # A disconnected-but-running browser would make chromote reconnect on
      # its next command, so only shut down an active one gracefully.
      if (browser$is_active()) {
        try(browser$close(wait = 2), silent = TRUE)
      }
      process <- browser$get_browser()$get_process()
      if (process$is_alive()) {
        process$kill()
      }
    },
    envir = .env
  )
  browser
}

# Poll until `fn()` holds, with a browser round trip each time so chromote
# processes pending events (a disposed context's sessions detach through
# one). A round trip is only sent while the browser is active: on a dropped
# connection to a running browser, chromote would answer a command by
# reconnecting, which hides the very state under test.
wait_for_browser_state <- function(browser, fn, timeout = 10) {
  wait_until(
    function() {
      if (browser$is_active()) {
        try(browser$Browser$getVersion(wait_ = TRUE), silent = TRUE)
      }
      isTRUE(fn())
    },
    timeout = timeout
  )
}

# Park a page in `context` that owns a Shiny app, so cleanup after loss has
# something observable to stop. Returns the page and the app's port.
open_owned_app_page <- function(context) {
  page <- pz_open(
    shiny_app_fixture_dir(),
    browser_context = context,
    shiny_options = list(quiet = TRUE)
  )
  withr::defer(try(pz_close(page), silent = TRUE), envir = parent.frame())
  list(page = page, port = as.integer(pz_evaluate(page, "location.port")))
}

expect_stale_open_error <- function(context) {
  error <- expect_error(
    pz_open(context_fixture_file(), browser_context = context),
    "no longer exists",
    class = "paparazzi_error_lost"
  )
  expect_s3_class(error, "paparazzi_error_closed")
  expect_identical(error$call[[1]], quote(pz_open))
  expect_match(conditionMessage(error), "pz_browser_context", fixed = TRUE)
}

test_that("a context disposed outside paparazzi closes its pages and goes stale", {
  skip_if_no_shiny()
  browser <- local_explicit_browser()
  context <- pz_browser_context(browser)
  withr::defer(try(pz_close(context), silent = TRUE))
  owned <- open_owned_app_page(context)
  plain <- pz_open(context_fixture_file(), browser_context = context)

  browser$Target$disposeBrowserContext(
    browserContextId = context$id,
    wait_ = TRUE
  )
  expect_true(wait_for_browser_state(browser, function() {
    owned$page$is_closed() && plain$is_closed()
  }))
  expect_error(pz_evaluate(plain, "1 + 1"), class = "paparazzi_error_closed")

  # Closing still runs local cleanup, and is idempotent.
  expect_no_error(pz_close(context))
  expect_no_error(pz_close(context))
  expect_true(context$is_closed())
  expect_true(wait_until(function() !app_port_reachable(owned$port)))
  expect_stale_open_error(context)
  # The stale handle never recreates the context in this or any browser.
  ids <- browser$Target$getBrowserContexts()$browserContextIds
  expect_false(context$id %in% ids)
})

test_that("reusing an externally disposed context closes it and reports it stale", {
  browser <- local_explicit_browser()
  context <- pz_browser_context(browser)
  page <- pz_open(context_fixture_file(), browser_context = context)

  browser$Target$disposeBrowserContext(
    browserContextId = context$id,
    wait_ = TRUE
  )
  # No pz_close() first: the reuse check itself notices the loss.
  expect_stale_open_error(context)
  expect_true(context$is_closed())
  expect_true(page$is_closed())
})

test_that("a lost target closes its page without disturbing siblings or the context", {
  skip_if_no_shiny()
  skip_if_no_av()
  browser <- local_explicit_browser()
  context <- pz_browser_context(browser)
  withr::defer(try(pz_close(context), silent = TRUE))
  owned <- open_owned_app_page(context)
  sibling <- pz_open(context_fixture_file(), browser_context = context)
  out <- tempfile(fileext = ".webm")
  pz_record_start(owned$page, out)
  rec <- page_recorder(owned$page)
  expect_true(rec$active)

  browser$Target$closeTarget(
    targetId = owned$page$session$get_target_id(),
    wait_ = TRUE
  )
  expect_true(wait_for_browser_state(browser, function() {
    owned$page$is_closed()
  }))
  expect_false(sibling$is_closed())
  expect_false(context$is_closed())

  pz_close(owned$page)
  expect_false(rec$active)
  expect_null(page_recorder(owned$page))
  expect_true(wait_until(function() !app_port_reachable(owned$port)))
  # The context and its sibling are untouched.
  expect_identical(pz_evaluate(sibling, "1 + 1"), 2L)
  pz_close(context)
  expect_true(sibling$is_closed())
})

test_that("a page on the default context with a lost target reports closed", {
  browser <- local_explicit_browser()
  session <- chromote::ChromoteSession$new(parent = browser)
  page <- PaparazziPage$new(session)

  browser$Target$closeTarget(targetId = session$get_target_id(), wait_ = TRUE)
  expect_true(wait_for_browser_state(browser, function() page$is_closed()))
  expect_no_error(pz_close(page))
  expect_no_error(pz_close(page))
})

# Each browser-loss mode must leave the same observable result: pages and
# the context closed and lost, owned apps stopped, CDP disposal skipped, and
# the shared default browser untouched.
expect_browser_loss_cleanup <- function(lose) {
  skip_if_no_shiny()
  bystander <- local_page(context_fixture_file())
  browser <- local_explicit_browser()
  context <- pz_browser_context(browser)
  withr::defer(try(pz_close(context), silent = TRUE))
  owned <- open_owned_app_page(context)
  disposals <- local_dispose_stub(context)

  lose(browser)
  expect_true(wait_for_browser_state(browser, function() !browser$is_active()))
  expect_true(owned$page$is_closed())
  expect_true(context$is_closed())

  expect_no_error(pz_close(context))
  expect_no_error(pz_close(context))
  expect_no_error(pz_close(owned$page))
  expect_true(context$is_lost())
  # Disposal is impossible after loss and is skipped, not attempted.
  expect_length(disposals$calls, 0)
  expect_true(wait_until(function() !app_port_reachable(owned$port)))
  expect_stale_open_error(context)

  # Unrelated browsers are untouched.
  expect_false(bystander$is_closed())
  expect_identical(pz_evaluate(bystander, "1 + 1"), 2L)
}

test_that("an orderly browser shutdown leaves clean local state", {
  expect_browser_loss_cleanup(function(browser) browser$close(wait = 2))
})

test_that("a dropped CDP connection leaves clean local state", {
  expect_browser_loss_cleanup(function(browser) {
    browser$.__enclos_env__$private$ws$close()
  })
})

test_that("a killed browser process leaves clean local state", {
  expect_browser_loss_cleanup(function(browser) {
    browser$get_browser()$get_process()$kill()
  })
})

test_that("the finalizer makes no disposal call once the browser is gone", {
  browser <- local_explicit_browser()
  context <- pz_browser_context(browser)
  disposals <- local_dispose_stub(context)

  browser$get_browser()$get_process()$kill()
  expect_true(wait_for_browser_state(browser, function() !browser$is_active()))

  expect_no_error(finalize_context(context))
  expect_length(disposals$calls, 0)
})

test_that("a disposal failure on a live browser surfaces and leaves the context open", {
  browser <- local_explicit_browser()
  context <- pz_browser_context(browser)
  page <- pz_open(context_fixture_file(), browser_context = context)

  real <- browser$Target$disposeBrowserContext
  withr::defer(browser$Target$disposeBrowserContext <- real)
  browser$Target$disposeBrowserContext <- function(...) {
    stop("code: -32000\n  message: disposal refused")
  }
  expect_error(pz_close(context), "disposal refused")
  # Pages still closed, but the browser-side context was not disposed, so
  # the handle must not claim it was; a later close retries.
  expect_true(page$is_closed())
  expect_false(context$is_closed())
  expect_false(context$is_lost())

  browser$Target$disposeBrowserContext <- real
  expect_no_error(pz_close(context))
  expect_true(context$is_closed())
  expect_false(context$is_lost())
  expect_context_disposed(context)
})

test_that("a page that fails to close surfaces after the rest of the context closes", {
  browser <- local_explicit_browser()
  context <- pz_browser_context(browser)
  withr::defer(try(pz_close(context), silent = TRUE))

  # A tracked page whose live session refuses to close: a CDP failure that
  # is not a lost target. It is registered first, so the loop meets it
  # before the real page.
  refusing <- structure(
    list(
      parent = list(is_active = function() TRUE),
      Runtime = list(releaseObjectGroup = function(...) invisible()),
      close = function(...) stop("code: -32000\n  message: closeTarget refused")
    ),
    class = "ChromoteSession"
  )
  failing <- PaparazziPage$new(refusing, browser_context = context)
  healthy <- pz_open(context_fixture_file(), browser_context = context)

  expect_error(pz_close(context), "closeTarget refused")
  # The failure didn't stop the loop or the disposal: the later page is
  # closed, the context is closed and disposed, and nothing stays tracked.
  expect_true(healthy$is_closed())
  expect_true(context$is_closed())
  expect_false(context$is_lost())
  expect_context_disposed(context)
  # The error was raised once; closing again is silent.
  expect_no_error(pz_close(context))
})

test_that("a context lost to a dropped connection stays stale after chromote reconnects", {
  browser <- local_explicit_browser()
  context <- pz_browser_context(browser)
  page <- pz_open(context_fixture_file(), browser_context = context)

  browser$.__enclos_env__$private$ws$close()
  expect_true(wait_for_browser_state(browser, function() !browser$is_active()))
  # The next command reconnects chromote to the still-running browser, and
  # chromote retires the old sessions. Chrome disposed the context when the
  # connection dropped, so the reconnected browser no longer has it.
  suppressMessages(browser$Browser$getVersion(wait_ = TRUE))
  expect_true(browser$is_active())
  expect_true(page$is_closed())

  expect_stale_open_error(context)
  expect_true(context$is_lost())
  expect_context_disposed(context)
})

test_that("closing a recording chain after its target is lost does not error", {
  skip_if_no_av()
  browser <- local_explicit_browser()
  context <- pz_browser_context(browser)
  withr::defer(try(pz_close(context), silent = TRUE))
  page <- pz_open(context_fixture_file(), browser_context = context)
  chain <- pz_record_start(page, tempfile(fileext = ".webm"))
  rec <- page_recorder(page)
  expect_true(rec$active)

  browser$Target$closeTarget(
    targetId = page$session$get_target_id(),
    wait_ = TRUE
  )
  expect_true(wait_for_browser_state(browser, function() page$is_closed()))

  expect_no_error(pz_close(chain))
  expect_false(rec$active)
  expect_null(page_recorder(page))
})

test_that("a context prints as closed once its browser is gone", {
  browser <- local_explicit_browser()
  context <- pz_browser_context(browser)
  expect_output(print(context), "<paparazzi browser context>$")

  browser$get_browser()$get_process()$kill()
  expect_true(wait_for_browser_state(browser, function() !browser$is_active()))
  expect_output(print(context), "(closed)", fixed = TRUE)
})
