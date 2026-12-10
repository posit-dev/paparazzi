test_that("page state bindings start empty", {
  page <- PaparazziPage$new(fake_session())

  expect_identical(page$session_state, list())
  expect_null(page$staging)
  expect_null(page$recorder)
  expect_null(page$pre_action_loader)
  expect_null(page$app)
})

test_that("nested session-state assignments persist and preserve other settings", {
  page <- PaparazziPage$new(fake_session())
  page$session_state <- list(
    cursor = list(x = 1),
    caption = list(text = "Ready")
  )

  page$session_state$cursor$x <- 3
  page$session_state$annotate_init_id <- "init-1"

  expect_identical(
    page$session_state,
    list(
      cursor = list(x = 3),
      caption = list(text = "Ready"),
      annotate_init_id = "init-1"
    )
  )
})

test_that("session state can be replaced and reset", {
  page <- PaparazziPage$new(fake_session())
  page$session_state <- list(cursor = list(x = 1))
  page$session_state <- list(caption = list(text = "Ready"))

  expect_identical(page$session_state, list(caption = list(text = "Ready")))

  page$session_state <- list()
  expect_identical(page$session_state, list())
})

test_that("derived contexts carry staging, the page never does", {
  page <- PaparazziPage$new(fake_session())

  staged <- ctx_derive(
    page,
    list(),
    staging = list(overrides = list(pause = 2), frame = list(zoom = 3))
  )
  expect_identical(staged$page, page)
  expect_identical(ctx_stage(staged)$pause, 2)
  expect_identical(ctx_frame(staged)$zoom, 3)

  # Scope derivation, pops, and resets all inherit staging
  scoped <- ctx_derive(staged, list(pinned = 1))
  expect_identical(ctx_stage(scoped)$pause, 2)
  popped <- ctx_derive(scoped, list())
  expect_identical(ctx_stage(popped)$pause, 2)

  # The empty case: the root page has no staging, and accessors
  # still resolve the built-in defaults.
  expect_null(page$staging)
  expect_identical(ctx_stage(page), STAGE_DEFAULTS)
  expect_null(ctx_frame(page))
})

test_that("recorder assignments persist and can be cleared", {
  page <- PaparazziPage$new(fake_session())
  page$recorder <- list(active = TRUE, files = "first.png")

  page$recorder$files <- c("first.png", "second.png")

  expect_identical(
    page$recorder,
    list(active = TRUE, files = c("first.png", "second.png"))
  )

  page$recorder <- NULL
  expect_null(page$recorder)
})

test_that("pre-action loader can be stored and reset", {
  page <- PaparazziPage$new(fake_session())

  page$pre_action_loader <- "loader-1"
  expect_identical(page$pre_action_loader, "loader-1")

  page$pre_action_loader <- NULL
  expect_null(page$pre_action_loader)
})

test_that("page state assignments do not leak into other pages", {
  session <- fake_session()
  page <- PaparazziPage$new(session)
  other <- PaparazziPage$new(session)

  page$session_state$caption <- list(text = "Hi")
  page$recorder <- list(active = TRUE)
  page$pre_action_loader <- "loader-1"
  page <- ctx_derive(page, list(), staging = list(overrides = list(pause = 1)))

  expect_identical(other$session_state, list())
  expect_null(other$recorder)
  expect_null(other$pre_action_loader)
  expect_null(other$staging)
})

test_that("app exposes the owned app before the shared app", {
  session <- fake_session()
  owned <- new.env(parent = emptyenv())
  shared <- new.env(parent = emptyenv())
  owned_page <- PaparazziPage$new(session, owned_app = owned)
  shared_page <- PaparazziPage$new(session, shared_app = shared)
  both_page <- PaparazziPage$new(
    session,
    owned_app = owned,
    shared_app = shared
  )

  expect_identical(owned_page$app, owned)
  expect_identical(shared_page$app, shared)
  expect_identical(both_page$app, owned)
})

test_that("app cannot be replaced through its binding", {
  session <- fake_session()
  app <- new.env(parent = emptyenv())
  page <- PaparazziPage$new(session, shared_app = app)

  expect_error(page$app <- NULL)
  expect_identical(page$app, app)
})

test_that("staged contexts delegate app to the root page", {
  session <- fake_session()
  # A static handle captures no logs; see pz_serve_static().
  app <- structure(
    list(logs = function() character()),
    class = "PaparazziServe"
  )
  page <- PaparazziPage$new(session, shared_app = app)
  staged <- pz_stage(page, pause = 1)

  expect_identical(staged$app, app)
  expect_identical(staged$page$app, app)
  expect_identical(staged$app$logs(), character())
  expect_error(staged$app <- NULL)
})

test_that("contexts delegate close(), view(), and is_closed() to the root page", {
  mock <- R6::R6Class(
    "MockRoot",
    public = list(
      viewed = FALSE,
      closed = FALSE,
      view = function() self$viewed <- TRUE,
      close = function() self$closed <- TRUE,
      is_closed = function() self$closed
    )
  )$new()
  ctx <- PaparazziContext$new(mock)

  expect_false(ctx$is_closed())

  ctx$view()
  expect_true(mock$viewed)

  ctx$close()
  expect_true(mock$closed)
  expect_true(ctx$is_closed())

  # A page's own bindings win R6 dispatch, so pages keep their
  # page-specific close() (recorder cleanup, object release).
  expect_false(identical(
    PaparazziPage$public_methods$close,
    PaparazziContext$public_methods$close
  ))
  expect_false(identical(
    PaparazziPage$public_methods$view,
    PaparazziContext$public_methods$view
  ))
  expect_false(identical(
    PaparazziPage$public_methods$is_closed,
    PaparazziContext$public_methods$is_closed
  ))
})

# A browser-free ChromoteSession stand-in. `parent_active` is whether the
# owning browser is up; `close_error` makes the session's own close fail.
fake_page_session <- function(
  active = FALSE,
  parent_active = FALSE,
  close_error = NULL
) {
  state <- new.env(parent = emptyenv())
  state$closes <- 0L
  session <- structure(
    list(
      is_active = function() active,
      parent = list(is_active = function() parent_active),
      close = function() {
        state$closes <- state$closes + 1L
        if (!is.null(close_error)) {
          stop(close_error)
        }
      }
    ),
    class = "ChromoteSession"
  )
  list(session = session, state = state)
}

test_that("a page whose session is inactive reports closed before close() runs", {
  inactive <- fake_page_session(active = FALSE)
  page <- PaparazziPage$new(inactive$session)
  expect_true(page$is_closed())

  active <- fake_page_session(active = TRUE, parent_active = TRUE)
  expect_false(PaparazziPage$new(active$session)$is_closed())
})

test_that("closing a page whose browser is gone still runs local cleanup", {
  fake <- fake_page_session(active = FALSE, parent_active = FALSE)
  stopped <- FALSE
  context <- PaparazziBrowserContext$new(
    structure(list(is_active = function() FALSE), class = "Chromote"),
    "ctx-id"
  )
  page <- PaparazziPage$new(
    fake$session,
    owned_app = list(stop = function() stopped <<- TRUE),
    browser_context = context
  )

  expect_no_error(page$close())
  expect_no_error(page$close())

  expect_true(stopped)
  # The impossible CDP close is skipped, not attempted and swallowed.
  expect_identical(fake$state$closes, 0L)
  expect_length(context$.__enclos_env__$private$pages_, 0)
})

test_that("closing a page treats an already-gone target as closed but not other failures", {
  gone <- fake_page_session(
    active = TRUE,
    parent_active = TRUE,
    close_error = "code: -32602\n  message: No target with given id found"
  )
  expect_no_error(PaparazziPage$new(gone$session)$close())

  stopped <- FALSE
  failing <- fake_page_session(
    active = TRUE,
    parent_active = TRUE,
    close_error = "code: -32000\n  message: something else broke"
  )
  page <- PaparazziPage$new(
    failing$session,
    owned_app = list(stop = function() stopped <<- TRUE)
  )
  expect_error(page$close(), "something else broke")
  # The failure surfaces, but the owned app is still stopped.
  expect_true(stopped)
})
