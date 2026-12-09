# Browser-context tests assert observable browser-side state on real HTTP
# fixture origins: localStorage and cookies need a real origin, so these
# tests never use file:// for storage semantics.

context_fixture_file <- function() {
  test_path("fixtures", "browser-context.html")
}

local_context_page <- function(..., .env = parent.frame()) {
  local_page(context_fixture_file(), ..., .env = .env)
}

# A browser context that closes when the calling test exits.
local_context <- function(..., .env = parent.frame()) {
  skip_if_no_chrome()
  context <- pz_browser_context(...)
  withr::defer(try(pz_close(context), silent = TRUE), envir = .env)
  context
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

test_that("pz_open rejects a closed browser context", {
  skip_if_no_chrome()
  context <- pz_browser_context()
  pz_close(context)

  expect_error(
    local_context_page(browser_context = context),
    "already been closed",
    class = "paparazzi_error_input"
  )
})

test_that("pz_open validates the browser_context argument", {
  expect_error(
    pz_open(context_fixture_file(), browser_context = "context"),
    "must be a browser context"
  )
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

  targets <- context$chromote$Target$getTargets()$targetInfos
  # The context also collects Chrome's own service workers and browser_ui
  # targets, so assert on page targets only; the target list can lag the
  # closeTarget response, so poll rather than sample once.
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
    timeout = 2,
    loop = context$chromote$get_child_loop()
  )
})
