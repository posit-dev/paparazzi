test_that("check_character passes valid input invisibly", {
  expect_invisible(check_character("a"))
  expect_invisible(check_character(c("a", "b")))
  expect_invisible(check_character(character(), min = 0))
  expect_invisible(check_character(NULL, allow_null = TRUE))
})

test_that("check_character aborts on wrong type", {
  expect_error(check_character(1), "must be a character vector")
  expect_error(check_character(NULL), "must be a character vector")
})

test_that("check_character aborts on too-short input", {
  expect_error(
    check_character(character()),
    "must have at least 1 element"
  )
  expect_error(
    check_character(character(), arg = "key"),
    "must have at least 1 element"
  )
})

test_that("check_character aborts on NA", {
  expect_error(check_character(NA_character_), "can't be `NA`")
  expect_error(check_character(c("a", NA)), "can't be `NA`")
})

test_that("annotation label and id checkers retain contracts", {
  expect_null(check_annotation_label(NULL))
  expect_true(check_annotation_label(TRUE))
  expect_identical(check_annotation_label(7), "7")
  expect_identical(check_annotation_label(""), "")
  for (bad in list(FALSE, NA, NA_character_, c("a", "b"), list("a"))) {
    expect_error(check_annotation_label(bad), "label")
  }

  expect_invisible(check_annotation_id(NULL))
  expect_error(check_annotation_id("spotlight"), "reserved|cannot be")
  expect_error(check_annotation_id("caption"), "cannot be")
  expect_invisible(check_annotation_id("caption", allow_reserved = TRUE))
  expect_invisible(check_annotation_id("spotlight", allow_reserved = TRUE))
  expect_error(check_annotation_id("", allow_reserved = TRUE), "empty string")
  expect_error(check_annotation_id(""), "empty string")
})

test_that("positive CSS pixels retain their value invisibly", {
  expect_identical(
    withVisible(check_positive_css_px(14L)),
    list(value = 14L, visible = FALSE)
  )
  expect_identical(
    withVisible(check_positive_css_px(0.5)),
    list(value = 0.5, visible = FALSE)
  )
})

test_that("positive CSS pixels reject non-positive, missing, or non-scalar values", {
  for (bad in list(
    0,
    -1,
    Inf,
    -Inf,
    NA_real_,
    NaN,
    NULL,
    numeric(),
    c(1, 2),
    TRUE,
    "14"
  )) {
    expect_error(
      check_positive_css_px(bad, arg = "font_size"),
      "font_size",
      class = "rlang_error"
    )
  }
})

test_that("positive CSS pixel errors retain caller argument and call", {
  validate_font_size <- function(font_size) check_positive_css_px(font_size)
  error <- expect_error(
    validate_font_size(0),
    "font_size.*greater than 0",
    class = "rlang_error"
  )
  expect_identical(conditionCall(error), quote(validate_font_size(0)))

  call <- quote(pz_annotate_caption(page, font_size = 0))
  error <- expect_error(
    check_positive_css_px(0, arg = "font_size", call = call),
    "font_size.*greater than 0",
    class = "rlang_error"
  )
  expect_identical(conditionCall(error), call)
})

test_that("is_pz_page identifies pages", {
  expect_true(is_pz_page(structure(list(), class = "PaparazziPage")))
  expect_false(is_pz_page("page"))
  expect_false(is_pz_page(NULL))
})

test_that("as_page unwraps contexts and passes everything else through", {
  root <- structure(list(), class = "PaparazziPage")
  ctx <- structure(list(page = root), class = "PaparazziContext")

  # A context unwraps to its root page; a page's `page` is itself.
  expect_identical(as_page(ctx), root)
  page <- PaparazziPage$new(fake_session())
  expect_identical(as_page(page), page)

  # Fake list-pages and non-pages pass through unchanged.
  fake <- structure(list(session_state = list()), class = "PaparazziPage")
  expect_identical(as_page(fake), fake)
  expect_identical(as_page("page"), "page")
  expect_identical(as_page(NULL), NULL)
})

test_that("check_shiny_value_selector returns the one kind and name chosen", {
  expect_equal(
    check_shiny_value_selector("a", NULL, NULL),
    list(kind = "input", name = "a")
  )
  expect_equal(
    check_shiny_value_selector(NULL, "mod-out", NULL),
    list(kind = "output", name = "mod-out")
  )
  expect_equal(
    check_shiny_value_selector(NULL, NULL, "mod-count"),
    list(kind = "export", name = "mod-count")
  )
})

test_that("check_shiny_value_selector rejects anything but one single name", {
  expect_error(
    check_shiny_value_selector(NULL, NULL, NULL),
    "exactly one.*None was supplied"
  )
  expect_error(
    check_shiny_value_selector("a", "b", NULL),
    "exactly one.*input.*output"
  )
  expect_error(
    check_shiny_value_selector(c("a", "b"), NULL, NULL),
    "`input` must be a single string"
  )
  expect_error(
    check_shiny_value_selector(NULL, NA_character_, NULL),
    "`output` must be a single string"
  )
  expect_error(check_shiny_value_selector(1, NULL, NULL), "single string")
  expect_error(
    check_shiny_value_selector(NULL, NULL, ""),
    "`export` must not be empty"
  )
})

test_that("check_chromote accepts browsers and rejects sessions and other types", {
  browser <- structure(list(), class = "Chromote")
  expect_identical(check_chromote(browser), browser)

  # A session inherits from Chromote but is one target inside a browser,
  # never the browser itself.
  session <- structure(list(), class = c("ChromoteSession", "Chromote"))
  expect_error(
    check_chromote(session),
    "ChromoteSession",
    class = "paparazzi_error_input"
  )

  expect_error(check_chromote(NULL), class = "paparazzi_error_input")
  expect_error(check_chromote("browser"), class = "paparazzi_error_input")
  expect_error(check_chromote(1), class = "paparazzi_error_input")
  expect_error(check_chromote(list()), class = "paparazzi_error_input")
})

# A browser-free Chromote stand-in: `check_browser_context()` asks only
# whether the browser is active and which browser contexts it still has.
fake_chromote <- function(active = TRUE, ids = "ctx-id") {
  structure(
    list(
      is_active = function() active,
      Target = list(
        getBrowserContexts = function(...) {
          list(browserContextIds = as.list(ids))
        },
        disposeBrowserContext = function(...) {
          stop("code: -32000\n  message: Failed to find context with id ctx-id")
        }
      )
    ),
    class = "Chromote"
  )
}

test_that("check_browser_context raises a stale-handle error once the browser is gone", {
  disconnected <- PaparazziBrowserContext$new(
    fake_chromote(active = FALSE),
    "ctx-id"
  )
  error <- expect_error(
    check_browser_context(disconnected),
    "no longer exists",
    class = "paparazzi_error_lost"
  )
  expect_s3_class(error, "paparazzi_error_closed")
  expect_true(disconnected$is_closed())
  expect_true(disconnected$is_lost())
  # The stale handle keeps failing as stale, not as an ordinary close.
  expect_error(
    check_browser_context(disconnected),
    class = "paparazzi_error_lost"
  )

  disposed <- PaparazziBrowserContext$new(
    fake_chromote(ids = "other"),
    "ctx-id"
  )
  expect_error(check_browser_context(disposed), class = "paparazzi_error_lost")
  expect_true(disposed$is_closed())
})

test_that("check_browser_context accepts NULL and open contexts and rejects other types", {
  expect_null(check_browser_context(NULL))

  context <- PaparazziBrowserContext$new(fake_chromote(), "ctx-id")
  expect_identical(check_browser_context(context), context)

  context$.__enclos_env__$private$closed_ <- TRUE
  expect_error(
    check_browser_context(context),
    "already been closed",
    class = "paparazzi_error_closed"
  )

  page <- PaparazziPage$new(fake_session())
  expect_error(check_browser_context(page), class = "paparazzi_error_input")
  expect_error(check_browser_context("ctx-id"), class = "paparazzi_error_input")
  expect_error(check_browser_context(1), class = "paparazzi_error_input")
  expect_error(check_browser_context(list()), class = "paparazzi_error_input")
})

test_that("check_shiny_value_selector refuses names the endpoint would misread", {
  expect_error(check_shiny_value_selector("1", NULL, NULL), "can't be")
  expect_error(check_shiny_value_selector(NULL, "a,b", NULL), "commas")
  expect_equal(
    check_shiny_value_selector("10", NULL, NULL),
    list(kind = "input", name = "10")
  )
})
