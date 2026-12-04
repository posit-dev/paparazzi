shiny_value_fixture <- function() test_path("fixtures", "shiny-value")

local_shiny_value_page <- function(..., .env = parent.frame()) {
  skip_if_no_chrome()
  skip_if_no_shiny()
  page <- pz_open(shiny_value_fixture(), ..., timeout = 8)
  withr::defer(pz_close(page), envir = .env)
  page
}

# Poll `fn` until it returns TRUE, failing with `what` and the last
# observation if it never does. pz_get_shiny_value() has no waiting
# counterpart yet.
poll_shiny_value <- function(page, what, fn, timeout = 15) {
  last <- NULL
  pz_poll(
    function() {
      last <<- fn()
      isTRUE(last)
    },
    timeout = timeout,
    loop = page$child_loop,
    what = what,
    detail = function() paste("last observation:", format(last))
  )
}

shiny_payload <- function(values) {
  path <- withr::local_tempfile(fileext = ".rds")
  saveRDS(values, path)
  jsonlite::base64_enc(readBin(path, "raw", file.size(path)))
}

test_that("reads inputs, outputs, and exports, including nested module names", {
  page <- local_shiny_value_page()

  expect_equal(pz_get_shiny_value(page, input = "title"), "initial")
  expect_equal(
    pz_get_shiny_value(page, input = "outer-inner-name"),
    "inner initial"
  )
  expect_equal(
    pz_get_shiny_value(page, output = "outer-inner-greeting"),
    "Hello inner initial"
  )
  expect_equal(pz_get_shiny_value(page, export = "title_length"), 7L)
  expect_equal(pz_get_shiny_value(page, export = "outer-inner-clicks"), 0L)
})

test_that("values keep their R types", {
  page <- local_shiny_value_page()

  integer_value <- pz_get_shiny_value(page, export = "integer_value")
  expect_type(integer_value, "integer")
  expect_equal(integer_value, 3L)

  double_value <- pz_get_shiny_value(page, export = "double_value")
  expect_type(double_value, "double")
  expect_equal(double_value, 3)

  expect_identical(
    pz_get_shiny_value(page, export = "factor_value"),
    factor(c("a", "b", "a"), levels = c("b", "a"))
  )
  expect_identical(
    pz_get_shiny_value(page, export = "frame_value"),
    data.frame(x = 1:2, y = c("u", "v"))
  )
  expect_identical(
    pz_get_shiny_value(page, export = "list_value"),
    list(a = 1L, b = list(c = "d"))
  )
})

test_that("a registered NULL export is present and absent names error", {
  page <- local_shiny_value_page()

  expect_null(pz_get_shiny_value(page, export = "nothing"))

  expect_error(
    pz_get_shiny_value(page, export = "never_registered"),
    class = "paparazzi_error_shiny_value"
  )
  expect_error(
    pz_get_shiny_value(page, export = "never_registered"),
    "export.*never_registered.*not present"
  )
  expect_error(
    pz_get_shiny_value(page, input = "no_such_input"),
    "input.*no_such_input.*not present"
  )
  expect_error(
    pz_get_shiny_value(page, output = "no_such_output"),
    "output.*no_such_output.*not present"
  )
  # A module's names are fully qualified, never resolved for the caller.
  expect_error(
    pz_get_shiny_value(page, export = "clicks"),
    "not present"
  )
})

test_that("a failing output returns Shiny's description, not an R error", {
  page <- local_shiny_value_page()

  value <- pz_get_shiny_value(page, output = "failing")
  expect_type(value, "list")
  expect_equal(value$message, "boom")
})

test_that("selectors and dots are validated", {
  page <- local_shiny_value_page()

  expect_error(
    pz_get_shiny_value(page),
    class = "paparazzi_error_input"
  )
  expect_error(pz_get_shiny_value(page), "exactly one")
  expect_error(
    pz_get_shiny_value(page, input = "a", export = "b"),
    "exactly one"
  )
  expect_error(
    pz_get_shiny_value(page, input = c("a", "b")),
    "must be a single string"
  )
  expect_error(
    pz_get_shiny_value(page, output = ""),
    class = "paparazzi_error_input"
  )
  expect_error(
    pz_get_shiny_value(page, input = "title", extra = 1),
    class = "rlib_error_dots_nonempty"
  )
})

test_that("exports are read afresh: a provider counter starts at 0 and follows clicks", {
  page <- local_shiny_value_page()
  expect_equal(pz_get_shiny_value(page, export = "provider_calls"), 0L)

  page |> pz_act_click("#call_provider")
  poll_shiny_value(page, "provider_calls to reach 1", function() {
    pz_get_shiny_value(page, export = "provider_calls") == 1L
  })

  page |> pz_act_click("#call_provider")
  poll_shiny_value(page, "provider_calls to reach 2", function() {
    pz_get_shiny_value(page, export = "provider_calls") == 2L
  })
})

test_that("inputs set through the page are read back", {
  page <- local_shiny_value_page()

  page |> pz_set_shiny_input("title", "changed")
  poll_shiny_value(page, "title input to read 'changed'", function() {
    identical(pz_get_shiny_value(page, input = "title"), "changed")
  })
  poll_shiny_value(page, "title_out to read 'changed'", function() {
    identical(pz_get_shiny_value(page, output = "title_out"), "changed")
  })
  expect_equal(pz_get_shiny_value(page, input = "title"), "changed")
})

test_that("same-session navigation keeps values and a reload reads the new session", {
  page <- local_shiny_value_page()
  page |> pz_set_shiny_input("title", "changed")
  page |> pz_act_click("#call_provider")
  poll_shiny_value(page, "provider_calls to reach 1", function() {
    pz_get_shiny_value(page, export = "provider_calls") == 1L
  })

  pz_evaluate(page, "history.pushState({}, '', '#elsewhere'); true")
  expect_equal(pz_get_shiny_value(page, input = "title"), "changed")
  expect_equal(pz_get_shiny_value(page, export = "provider_calls"), 1L)

  pz_nav_reload(page)
  expect_equal(pz_get_shiny_value(page, input = "title"), "initial")
  expect_equal(pz_get_shiny_value(page, export = "provider_calls"), 0L)
})

test_that("an app run without test mode points to how to enable it", {
  page <- local_shiny_value_page(shiny_options = list(test.mode = FALSE))

  expect_error(
    pz_get_shiny_value(page, input = "title"),
    class = "paparazzi_error_unsupported"
  )
  expect_error(
    pz_get_shiny_value(page, input = "title"),
    "test.mode = TRUE",
    fixed = TRUE
  )
  expect_error(
    pz_get_shiny_value(page, input = "title"),
    "exportTestValues",
    fixed = TRUE
  )
})

test_that("a closed session is reported as disconnected, not as missing test mode", {
  page <- local_shiny_value_page()
  expect_equal(pz_get_shiny_value(page, input = "title"), "initial")

  page |> pz_act_click("#close_session")
  poll_shiny_value(page, "the session to report as disconnected", function() {
    message <- tryCatch(
      {
        pz_get_shiny_value(page, input = "title")
        "read succeeded"
      },
      paparazzi_error_shiny_value = function(cnd) conditionMessage(cnd),
      # Until the browser notices the close, the session's endpoint
      # already answers 404.
      paparazzi_error_unsupported = function(cnd) conditionMessage(cnd)
    )
    grepl("disconnected", message)
  })
})

test_that("a non-Shiny page is an actionable error", {
  page <- local_page()

  expect_error(
    pz_get_shiny_value(page, input = "title"),
    "not a Shiny page"
  )
  expect_error(
    pz_get_shiny_value(page, input = "title"),
    class = "paparazzi_error_unsupported"
  )
})

test_that("a Shiny too old for the value API fails from the getter", {
  page <- local_page()
  withr::local_options(rlang_interactive = FALSE)
  local_mocked_bindings(shiny_value_min_version = function() "999.0.0")

  expect_error(
    pz_get_shiny_value(page, input = "title"),
    "shiny.*999[.]0[.]0"
  )
})

test_that("selector names that Shiny's endpoint would misread are rejected", {
  page <- local_shiny_value_page()

  expect_error(
    pz_get_shiny_value(page, input = "1"),
    class = "paparazzi_error_input"
  )
  expect_error(
    pz_get_shiny_value(page, export = "a,b"),
    class = "paparazzi_error_input"
  )
})

test_that("decoding separates present, absent, and NULL values", {
  payload <- shiny_payload(list(
    export = list(zero = 0L, nothing = NULL, flag = FALSE)
  ))

  expect_equal(
    shiny_decode_value(payload, "export", "zero"),
    list(present = TRUE, value = 0L)
  )
  expect_equal(
    shiny_decode_value(payload, "export", "nothing"),
    list(present = TRUE, value = NULL)
  )
  expect_equal(
    shiny_decode_value(payload, "export", "missing"),
    list(present = FALSE, value = NULL)
  )
  expect_equal(
    shiny_decode_value(shiny_payload(list(export = list())), "export", "zero"),
    list(present = FALSE, value = NULL)
  )
})

test_that("an undecodable or unexpected payload fails clearly", {
  garbage <- jsonlite::base64_enc(charToRaw("not an rds file"))
  expect_error(
    shiny_decode_value(garbage, "input", "x"),
    class = "paparazzi_error_shiny_value"
  )
  expect_error(
    shiny_decode_value(garbage, "input", "x"),
    "Can't decode Shiny input"
  )

  wrong_shape <- shiny_payload(list(output = list(x = 1)))
  expect_error(
    shiny_decode_value(wrong_shape, "input", "x"),
    "no input values"
  )
})
