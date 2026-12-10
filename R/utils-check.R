# rlang exports no check_character().
check_character <- function(
  x,
  ...,
  min = 1,
  allow_null = FALSE,
  arg = caller_arg(x),
  call = caller_env()
) {
  if (!missing(x)) {
    if (allow_null && is.null(x)) {
      return(invisible(NULL))
    }
    if (is.character(x)) {
      if (length(x) < min) {
        cli::cli_abort(
          "{.arg {arg}} must have at least {min} element{?s}.",
          class = "paparazzi_error_input",
          call = call
        )
      }
      if (anyNA(x)) {
        cli::cli_abort(
          "{.arg {arg}} can't be `NA`.",
          class = "paparazzi_error_input",
          call = call
        )
      }
      return(invisible(NULL))
    }
  }
  stop_input_type(x, "a character vector", arg = arg, call = call)
}

check_annotation_label <- function(label, call = caller_env()) {
  if (is.null(label) || isTRUE(label)) {
    return(label)
  }
  if (
    !(is.character(label) || is.numeric(label)) ||
      length(label) != 1L ||
      is.na(label)
  ) {
    cli::cli_abort(
      "{.arg label} must be `TRUE`, one string or one number.",
      call = call
    )
  }
  as.character(label)
}

check_annotation_id <- function(
  id,
  allow_reserved = FALSE,
  call = caller_env()
) {
  if (is.null(id)) {
    return(invisible(NULL))
  }
  check_string(id, allow_empty = FALSE, call = call)
  if (!allow_reserved && id %in% c("spotlight", "caption")) {
    cli::cli_abort(
      "{.arg id} cannot be {.val spotlight} or {.val caption}.",
      call = call
    )
  }
  invisible(NULL)
}

check_positive_css_px <- function(
  x,
  arg = caller_arg(x),
  call = caller_env()
) {
  check_number_decimal(
    x,
    min = 0,
    allow_infinite = FALSE,
    arg = arg,
    call = call
  )
  if (x == 0) {
    cli::cli_abort("{.arg {arg}} must be greater than 0.", call = call)
  }
  invisible(x)
}

check_page <- function(
  page,
  what = "a page from {.fn pz_open}",
  arg = caller_arg(page),
  call = caller_env()
) {
  if (!is_pz_page(page)) {
    cli::cli_abort(
      "{.arg {arg}} must be {what}, not {.obj_type_friendly {page}}.",
      class = "paparazzi_error_input",
      call = call
    )
  }
  invisible(page)
}

is_pz_page <- function(x) {
  inherits(x, "PaparazziPage")
}

check_chromote <- function(
  browser,
  arg = caller_arg(browser),
  call = caller_env()
) {
  if (inherits(browser, "ChromoteSession")) {
    cli::cli_abort(
      c(
        "{.arg {arg}} must be a {.cls Chromote} browser, not a {.cls ChromoteSession}.",
        i = "A session is a single target inside a browser and can't act as the browser; pass the browser that owns it, e.g. {.code session$parent}."
      ),
      class = "paparazzi_error_input",
      call = call
    )
  }
  if (!inherits(browser, "Chromote")) {
    cli::cli_abort(
      "{.arg {arg}} must be a {.cls Chromote} browser, not {.obj_type_friendly {browser}}.",
      class = "paparazzi_error_input",
      call = call
    )
  }
  invisible(browser)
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
    cli::cli_abort(
      "{.arg {arg}} must be a browser context from {.fn pz_browser_context}, not {.obj_type_friendly {browser_context}}.",
      class = "paparazzi_error_input",
      call = call
    )
  }
  browser_context$reconcile()
  if (browser_context$is_lost()) {
    cli::cli_abort(
      c(
        "{.arg {arg}} refers to a browser context that no longer exists.",
        x = "Its browser disconnected or exited, or the context was disposed outside paparazzi.",
        i = "A stale handle never moves to another browser. Create a new browser context with {.fn pz_browser_context}."
      ),
      class = c("paparazzi_error_lost", "paparazzi_error_closed"),
      call = call
    )
  }
  if (browser_context$is_closed()) {
    cli::cli_abort(
      c(
        "{.arg {arg}} has already been closed.",
        i = "Create a new browser context with {.fn pz_browser_context}."
      ),
      class = "paparazzi_error_closed",
      call = call
    )
  }
  invisible(browser_context)
}

# Unwrap a context to its root page: a PaparazziPage's `page` is
# itself, a derived context's is the root page. Real R6 objects carry
# the context class; the fake list-pages unit tests build pass through
# unchanged.
as_page <- function(x) {
  if (inherits(x, "PaparazziContext")) x$page else x
}

check_positive_number <- function(
  x,
  arg = caller_arg(x),
  call = caller_env()
) {
  if (is.null(x)) {
    return(NULL)
  }
  check_number_decimal(x, min = 0, arg = arg, call = call)
  if (x <= 0) {
    cli::cli_abort(
      "{.arg {arg}} must be positive, not {x}.",
      class = "paparazzi_error_input",
      call = call
    )
  }
  x
}

# Validate the `input =`, `output =`, `export =` selector family and
# return the one kind and name chosen. The endpoint splits names on
# commas and treats "1" as "everything", so those can't be selected
# one at a time.
check_shiny_value_selector <- function(
  input,
  output,
  export,
  call = caller_env()
) {
  selectors <- list(input = input, output = output, export = export)
  for (arg in names(selectors)) {
    value <- selectors[[arg]]
    check_string(value, allow_null = TRUE, arg = arg, call = call)
    if (!is.null(value) && !nzchar(value)) {
      cli::cli_abort(
        "{.arg {arg}} must not be empty.",
        class = "paparazzi_error_input",
        call = call
      )
    }
  }
  given <- names(selectors)[!map_lgl(selectors, is.null)]
  if (length(given) != 1L) {
    cli::cli_abort(
      c(
        "Supply exactly one of {.arg input}, {.arg output}, or {.arg export}.",
        i = if (length(given) == 0L) {
          "None was supplied."
        } else {
          "Supplied: {.arg {given}}."
        }
      ),
      class = "paparazzi_error_input",
      call = call
    )
  }
  name <- selectors[[given]]
  if (identical(name, "1") || grepl(",", name, fixed = TRUE)) {
    cli::cli_abort(
      c(
        "{.arg {given}} can't be {.val {name}}.",
        i = "Shiny's test endpoint reads every value for the name {.val 1} and splits names at commas, so it can't select this name."
      ),
      class = "paparazzi_error_input",
      call = call
    )
  }
  list(kind = given, name = name)
}
