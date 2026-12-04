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
be present and negates only the comparison. A present value of `NULL` is
not absent, so `value = NULL` matches a registered `NULL` export. At the
timeout, the failure names the kind and name and shows either the last
value read with the comparator's description of the difference, or that
the name never appeared.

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
  which tolerates numeric differences below `1.5e-8`,
  [`identical()`](https://rdrr.io/r/base/identical.html), and
  [`waldo::compare()`](https://waldo.r-lib.org/reference/compare.html).
  Any other return value, or an error from `compare`, fails immediately
  rather than retrying. The differences appear in the failure message.

- not:

  Invert the comparison. The name still has to be present.

- timeout:

  Seconds to wait for the expectation to pass; `NULL` (default) uses the
  session default, `0` checks once.

## Value

`ctx`, invisibly.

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
pz_close(page)
}
```
