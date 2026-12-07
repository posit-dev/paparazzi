# Expect a Shiny input, output, or app-defined test value

`pz_expect_shiny_value()` passes when one Shiny value, read from the
page's session the way
[`pz_get_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_get_shiny_value.md)
reads it, matches `value`. Name exactly one of `input`, `output`, or
`export`. It works from any context, scoped or root: the session belongs
to the page.

Expectations retry until they pass or `timeout` elapses, then return
`ctx` invisibly. Every attempt resolves the current document's session
and reads the value afresh, so an expectation can wait for a value to
change, or for a new session after a reload. Outside of testthat, a
failure aborts with a classed error of class
`"paparazzi_expectation_failure"`; inside testthat, the failure is
reported as a test failure instead. See
[`pz_expect_exists()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_exists.md)
for the retry, timeout, and bridge behavior shared by all expectations.

A name that isn't present never matches, and an attempt that finds it
absent is retried. That includes `not = TRUE`: it requires the name to
be present and negates only the comparison, so it can't check that a
name is absent. A present value of `NULL` is not absent, so
`value = NULL` matches a registered `NULL` export. At the timeout, the
failure names the kind and name and shows either the last value read
with the comparator's description of the difference, or that the name
never appeared.

A page that has loaded but whose session hasn't connected yet, as after
a reload that waited only for the page to load, is also retried until
the timeout. After a reload that waited for nothing, call
[`pz_wait_for_shiny_idle()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_shiny_idle.md)
first. Problems that retrying can't fix fail at once instead of waiting
out the timeout: a page that isn't a Shiny app, an app without test
mode, a session that has disconnected, and a bad `compare`. See
[`pz_get_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_get_shiny_value.md)
for how names, kinds, and test mode work.

## Usage

``` r
pz_expect_shiny_value(
  ctx,
  value,
  input = NULL,
  output = NULL,
  export = NULL,
  ...,
  compare = all.equal,
  not = FALSE,
  timeout = NULL
)
```

## Arguments

- ctx:

  A paparazzi context.

- value:

  The expected value, as R holds it in the app: `NULL`, a vector, a
  list, a data frame, anything `compare` accepts.

- input, output, export:

  One name, as a single non-empty string, of the Shiny input, output, or
  app-defined test value to read. Supply exactly one of the three.

- ...:

  Checked empty; reserved for future use.

- compare:

  A function called as `compare(actual, expected)`, where `actual` is
  the value read and `expected` is `value`. It returns `TRUE` or
  `FALSE`, or a character vector of differences where an empty vector
  means equal. That covers
  [`all.equal()`](https://rdrr.io/r/base/all.equal.html), the default,
  which tolerates numeric differences below `1.5e-8`;
  [`identical()`](https://rdrr.io/r/base/identical.html), which requires
  the same type (`3L` doesn't match `3`); and
  [`waldo::compare()`](https://waldo.r-lib.org/reference/compare.html).
  A function you write must return one `TRUE` or `FALSE`, or a character
  vector, so wrap a vectorised test such as
  [`grepl()`](https://rdrr.io/r/base/grep.html) in
  [`all()`](https://rdrr.io/r/base/all.html). Differences appear in the
  failure message, while `TRUE` or `FALSE` leaves only "compare()
  returned FALSE". Any other return value, or an error from `compare`,
  fails immediately rather than retrying.

- not:

  Invert the comparison. The name still has to be present.

- timeout:

  Seconds to wait for the expectation to pass; `NULL` (default) uses the
  session default, `0` checks once.

## Value

`ctx`, invisibly.

## Polling and one-shot checks

An expectation passes at the first read that matches, which suits a
value you're waiting for: a render that lands, an export the app
registers late, or the value a click is about to set. Poll for the
positive condition you expect, such as `"3 tasks"`, rather than for what
it replaces.

Passing once doesn't show that the value has stopped changing. For a
counter that reaches `2` by way of `1`, an expectation for `1` can pass
on the way to `2`. When a test needs an exact count, first wait for
something that happens after the last change, such as the text the page
shows
([`pz_expect_text()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_text.md))
or
[`pz_wait_for_shiny_idle()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_shiny_idle.md).
Idle only means Shiny's busy signal has cleared, so prefer content you
can see. Then check once, either with `timeout = 0`, or by reading the
value with
[`pz_get_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_get_shiny_value.md)
and comparing it with a testthat expectation such as
[`testthat::expect_identical()`](https://testthat.r-lib.org/reference/equality-expectations.html).

With `not = TRUE`, an expectation passes at the first read of a present
value that differs, which can be a value on its way to the one you want.
To check that a name is absent, read it once after the app has settled
and expect
[`pz_get_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_get_shiny_value.md)
to fail, as in the examples.

## Examples

``` r
if (FALSE) { # paparazzi:::examples_run("shiny")
page <- pz_open(pz_example("tasks-app"))
page |> pz_expect_shiny_value("", input = "title")

page |>
  pz_set_shiny_input("title", "Buy milk") |>
  pz_expect_shiny_value("Buy milk", input = "title")

# Compare with identical() for an exact match
page |>
  pz_expect_shiny_value("Buy milk", input = "title", compare = identical)

# An output: wait for the server to render the new summary
page |>
  pz_set_value("Renew library card", target = "#title") |>
  pz_act_click("#add") |>
  pz_expect_shiny_value("3 tasks", output = "summary")

# Your own comparator returns character() when equal, or describes the
# differences, which the failure message shows
matches <- function(actual, expected) {
  if (grepl(expected, actual)) {
    return(character())
  }
  paste0("\"", actual, "\" doesn't match /", expected, "/")
}
page |>
  pz_expect_shiny_value(
    "^[0-9]+ tasks$",
    output = "summary",
    compare = matches
  )

# One check, without retrying
page |>
  pz_expect_shiny_value("3 tasks", output = "summary", timeout = 0)

# With not = TRUE the name must still be present
page |>
  pz_expect_shiny_value("2 tasks", output = "summary", not = TRUE)
try(pz_get_shiny_value(page, input = "no_such_input"))
pz_close(page)

if (FALSE) { # \dontrun{
# Against an app that registers test values in its server with
# session$exportTestValues(provider_calls = provider_calls(), nothing = NULL)
# A registered NULL is present, so it matches NULL
page |> pz_expect_shiny_value(NULL, export = "nothing")

# For an exact count, wait for what the page shows after the last call,
# then check once
page |>
  pz_act_click("#call_provider") |>
  pz_act_click("#call_provider") |>
  pz_expect_count(2, target = ".reply")
testthat::expect_identical(
  pz_get_shiny_value(page, export = "provider_calls"),
  2L
)
} # }
}
```
