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

# pz_expect_shiny_value() ------------------------------------------------

# The message of the failure `code` raises outside testthat, where
# expectation failures are classed errors with the full text.
shiny_expectation_failure <- function(code) {
  local_outside_testthat()
  err <- expect_error(code, class = "paparazzi_expectation_failure")
  conditionMessage(err)
}

test_that("pz_expect_shiny_value passes after a click and returns ctx", {
  page <- local_shiny_value_page()

  pz_expect_shiny_value(page, 0L, export = "provider_calls")

  res <- withVisible(
    page |>
      pz_act_click("#call_provider") |>
      pz_expect_shiny_value(1L, export = "provider_calls")
  )
  expect_false(res$visible)
  expect_identical(res$value, page)

  page |>
    pz_act_click("#call_provider") |>
    pz_expect_shiny_value(2L, export = "provider_calls") |>
    pz_expect_shiny_value("initial", input = "title") |>
    pz_expect_shiny_value(
      "Hello inner initial",
      output = "outer-inner-greeting"
    )
})

test_that("each attempt reads the value again, across a new session", {
  page <- local_shiny_value_page()

  page |>
    pz_act_click("#call_provider") |>
    pz_expect_shiny_value(1L, export = "provider_calls")

  # A reload starts a fresh session whose counter is back at zero.
  page |> pz_nav_reload()
  pz_expect_shiny_value(page, 0L, export = "provider_calls")
})

test_that("a name that appears while waiting is read once present", {
  page <- local_shiny_value_page()
  read_value <- shiny_read_value
  absent_reads <- 0L
  local_mocked_bindings(
    shiny_read_value = function(ctx, kind, name, call) {
      res <- read_value(ctx, kind, name, call)
      if (!res$present) {
        absent_reads <<- absent_reads + 1L
        # Register the export only after an attempt found it absent.
        pz_act_click(ctx, "#register_late")
      }
      res
    }
  )

  pz_expect_shiny_value(page, "late", export = "late_value", timeout = 10)
  expect_gte(absent_reads, 1L)
})

test_that("the observed value is formatted once, not on every attempt", {
  page <- local_shiny_value_page()
  read_value <- shiny_read_value
  format_observed <- shiny_value_observed
  reads <- 0L
  formats <- 0L
  wrong_reads <- 3L
  local_mocked_bindings(
    shiny_read_value = function(ctx, kind, name, call) {
      res <- read_value(ctx, kind, name, call)
      reads <<- reads + 1L
      # Present but wrong, so each of these attempts compares and fails.
      if (reads <= wrong_reads) {
        res$value <- -1L
      }
      res
    },
    shiny_value_observed = function(actual, cmp, not) {
      formats <<- formats + 1L
      format_observed(actual, cmp, not)
    }
  )

  pz_expect_shiny_value(page, 0L, export = "provider_calls", timeout = 10)
  expect_gte(reads, 4L)
  expect_identical(formats, 1L)

  # Every attempt mismatches until the timeout.
  reads <- 0L
  formats <- 0L
  wrong_reads <- Inf
  local_outside_testthat()
  expect_error(
    pz_expect_shiny_value(page, 0L, export = "provider_calls", timeout = 1),
    class = "paparazzi_expectation_failure"
  )
  expect_gte(reads, 3L)
  expect_identical(formats, 1L)
})

test_that("the default comparison is all.equal's tolerant one", {
  page <- local_shiny_value_page()

  pz_expect_shiny_value(page, 3 + 1e-10, export = "double_value")
  # all.equal() ignores the integer/double distinction ...
  pz_expect_shiny_value(page, 3, export = "integer_value")
  # ... which identical() does not.
  testthat::expect_failure(
    pz_expect_shiny_value(
      page,
      3,
      export = "integer_value",
      compare = identical,
      timeout = 0
    )
  )
  pz_expect_shiny_value(
    page,
    3L,
    export = "integer_value",
    compare = identical
  )
  testthat::expect_failure(
    pz_expect_shiny_value(page, 3.001, export = "double_value", timeout = 0)
  )
})

test_that("a custom comparator decides the match", {
  page <- local_shiny_value_page()

  seen <- list()
  pz_expect_shiny_value(
    page,
    7L,
    input = "title",
    compare = function(actual, expected) {
      seen <<- list(actual = actual, expected = expected)
      nchar(actual) == expected
    }
  )
  # Called as compare(actual, expected).
  expect_identical(seen, list(actual = "initial", expected = 7L))

  testthat::expect_failure(
    pz_expect_shiny_value(
      page,
      8L,
      input = "title",
      compare = function(actual, expected) nchar(actual) == expected,
      timeout = 0
    )
  )
})

test_that("a comparator may return differences as a character vector", {
  page <- local_shiny_value_page()

  pz_expect_shiny_value(
    page,
    "anything",
    input = "title",
    compare = function(actual, expected) character()
  )
  testthat::expect_failure(
    pz_expect_shiny_value(
      page,
      "anything",
      input = "title",
      compare = function(actual, expected) "they differ",
      timeout = 0
    )
  )
})

test_that("a failure names the kind and name and keeps the differences", {
  page <- local_shiny_value_page()

  msg <- shiny_expectation_failure(
    pz_expect_shiny_value(page, 4, export = "double_value", timeout = 0)
  )
  expect_match(msg, "Shiny export", fixed = TRUE)
  expect_match(msg, "double_value", fixed = TRUE)
  expect_match(msg, "Last seen: 3", fixed = TRUE)
  # all.equal()'s description of the difference.
  expect_match(msg, "differences: Mean relative difference", fixed = TRUE)

  msg <- shiny_expectation_failure(
    pz_expect_shiny_value(
      page,
      "other",
      input = "title",
      compare = function(actual, expected) {
        c("title is not other", "second difference")
      },
      timeout = 0
    )
  )
  expect_match(msg, "Shiny input", fixed = TRUE)
  expect_match(msg, "Last seen: \"initial\"", fixed = TRUE)
  expect_match(
    msg,
    "(differences: title is not other; second difference)",
    fixed = TRUE
  )

  msg <- shiny_expectation_failure(
    pz_expect_shiny_value(
      page,
      "other",
      output = "title_out",
      compare = function(actual, expected) FALSE,
      timeout = 0
    )
  )
  expect_match(msg, "Shiny output", fixed = TRUE)
  expect_match(msg, "title_out", fixed = TRUE)
  expect_match(msg, "compare() returned FALSE", fixed = TRUE)
})

test_that("a name that never appears fails saying so", {
  page <- local_shiny_value_page()

  msg <- shiny_expectation_failure(
    pz_expect_shiny_value(
      page,
      1L,
      export = "never_registered",
      timeout = 0.3
    )
  )
  expect_match(msg, "Shiny export", fixed = TRUE)
  expect_match(msg, "never_registered", fixed = TRUE)
  expect_match(msg, "never appeared", fixed = TRUE)
  expect_no_match(msg, "differences")
})

test_that("absence never matches, not even NULL or not = TRUE", {
  page <- local_shiny_value_page()

  testthat::expect_failure(
    pz_expect_shiny_value(page, NULL, export = "never_registered", timeout = 0),
    "never appeared"
  )
  testthat::expect_failure(
    pz_expect_shiny_value(
      page,
      "x",
      export = "never_registered",
      not = TRUE,
      timeout = 0
    ),
    "never appeared"
  )
})

test_that("a present NULL matches NULL and nothing else", {
  page <- local_shiny_value_page()

  pz_expect_shiny_value(page, NULL, export = "nothing")
  testthat::expect_failure(
    pz_expect_shiny_value(page, 0L, export = "nothing", timeout = 0)
  )
  testthat::expect_failure(
    pz_expect_shiny_value(page, NULL, export = "title_length", timeout = 0)
  )
  # not = TRUE negates the comparison of a present NULL.
  pz_expect_shiny_value(page, 0L, export = "nothing", not = TRUE)
  testthat::expect_failure(
    pz_expect_shiny_value(
      page,
      NULL,
      export = "nothing",
      not = TRUE,
      timeout = 0
    )
  )
})

test_that("not = TRUE negates the comparison of a present value", {
  page <- local_shiny_value_page()

  pz_expect_shiny_value(page, "other", input = "title", not = TRUE)
  testthat::expect_failure(
    pz_expect_shiny_value(
      page,
      "initial",
      input = "title",
      not = TRUE,
      timeout = 0
    )
  )

  local_outside_testthat()
  msg <- conditionMessage(expect_error(
    pz_expect_shiny_value(
      page,
      "initial",
      input = "title",
      not = TRUE,
      timeout = 0
    ),
    class = "paparazzi_expectation_failure"
  ))
  expect_match(msg, "not to match", fixed = TRUE)
  expect_match(msg, "(matches the expected value)", fixed = TRUE)
})

test_that("a comparator that misbehaves fails at once, without retrying", {
  page <- local_shiny_value_page()
  calls <- 0L
  count_calls <- function(result) {
    function(actual, expected) {
      calls <<- calls + 1L
      result
    }
  }

  for (bad in list(NULL, NA, 1, NA_integer_, list(TRUE), c(TRUE, FALSE))) {
    expect_error(
      pz_expect_shiny_value(
        page,
        "initial",
        input = "title",
        compare = function(actual, expected) bad,
        timeout = 30
      ),
      class = "paparazzi_error_input"
    )
  }
  expect_error(
    pz_expect_shiny_value(
      page,
      "initial",
      input = "title",
      compare = count_calls(NULL),
      timeout = 30
    ),
    "must return"
  )
  expect_identical(calls, 1L)

  err <- expect_error(
    pz_expect_shiny_value(
      page,
      "initial",
      input = "title",
      compare = function(actual, expected) stop("comparator broke"),
      timeout = 30
    ),
    class = "paparazzi_error_input"
  )
  expect_match(conditionMessage(err), "compare", fixed = TRUE)
  expect_match(conditionMessage(err$parent), "comparator broke", fixed = TRUE)
})

test_that("pz_expect_shiny_value reports through testthat and outside it", {
  page <- local_shiny_value_page()

  testthat::expect_success(
    pz_expect_shiny_value(page, "initial", input = "title")
  )
  testthat::expect_failure(
    pz_expect_shiny_value(page, "other", input = "title", timeout = 0)
  )

  local_outside_testthat()
  expect_error(
    pz_expect_shiny_value(page, "other", input = "title", timeout = 0),
    class = "paparazzi_expectation_failure"
  )
  expect_identical(
    pz_expect_shiny_value(page, "initial", input = "title"),
    page
  )
})

test_that("a non-Shiny page fails at once as an unsupported page", {
  page <- local_page()

  expect_error(
    pz_expect_shiny_value(page, "x", input = "title", timeout = 30),
    class = "paparazzi_error_unsupported"
  )
})

test_that("pz_expect_shiny_value validates its arguments", {
  page <- local_shiny_value_page()

  expect_error(
    pz_expect_shiny_value(page, "x"),
    class = "paparazzi_error_input"
  )
  expect_error(
    pz_expect_shiny_value(page, "x", input = "a", output = "b"),
    "exactly one"
  )
  expect_error(
    pz_expect_shiny_value(page, input = "title"),
    "value"
  )
  expect_error(
    pz_expect_shiny_value(page, "x", input = "title", compare = "identical"),
    class = "paparazzi_error_input"
  )
  expect_error(pz_expect_shiny_value(page, "x", input = "title", not = NA))
  expect_error(
    pz_expect_shiny_value(page, "x", input = "title", timeout = -1)
  )
  expect_error(
    pz_expect_shiny_value(page, "x", input = "title", extra = 1),
    class = "rlang_error"
  )
  expect_error(
    pz_expect_shiny_value(page, "x", input = "1"),
    class = "paparazzi_error_input"
  )
})

test_that("waldo::compare() works as a comparator", {
  skip_if_not_installed("waldo")
  page <- local_shiny_value_page()

  pz_expect_shiny_value(
    page,
    list(a = 1L, b = list(c = "d")),
    export = "list_value",
    compare = waldo::compare
  )

  msg <- shiny_expectation_failure(
    pz_expect_shiny_value(
      page,
      list(a = 2L, b = list(c = "d")),
      export = "list_value",
      compare = waldo::compare,
      timeout = 0
    )
  )
  expect_match(msg, "differences:", fixed = TRUE)
  expect_match(msg, "`old$a`", fixed = TRUE)
})

test_that("a page without a connected session yet is retried", {
  page <- local_shiny_value_page()
  read_value <- shiny_read_value
  calls <- 0L
  local_mocked_bindings(
    shiny_read_value = function(ctx, kind, name, call) {
      calls <<- calls + 1L
      if (calls <= 2L) {
        cli::cli_abort(
          "The page has no connected Shiny session to read from.",
          class = c(
            "paparazzi_error_shiny_no_session",
            "paparazzi_error_shiny_value"
          )
        )
      }
      read_value(ctx, kind, name, call)
    }
  )

  pz_expect_shiny_value(page, "initial", input = "title", timeout = 10)
  expect_gte(calls, 3L)
})

test_that("a session that never connects fails as an expectation", {
  page <- local_shiny_value_page()
  local_mocked_bindings(
    shiny_read_value = function(ctx, kind, name, call) {
      cli::cli_abort(
        "The page has no connected Shiny session to read from.",
        class = c(
          "paparazzi_error_shiny_no_session",
          "paparazzi_error_shiny_value"
        )
      )
    }
  )

  msg <- shiny_expectation_failure(
    pz_expect_shiny_value(page, "initial", input = "title", timeout = 0)
  )
  expect_match(msg, "no connected Shiny session", fixed = TRUE)
})

test_that("an expectation straight after an unsettled reload waits for the new session", {
  page <- local_shiny_value_page()

  page |>
    pz_act_click("#call_provider") |>
    pz_expect_shiny_value(1L, export = "provider_calls")
  page |> pz_nav_reload(wait = "load")
  pz_expect_shiny_value(page, 0L, export = "provider_calls", timeout = 10)
})
