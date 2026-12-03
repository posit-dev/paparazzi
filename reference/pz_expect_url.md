# Expect the page URL

`pz_expect_url()` passes when the page's URL satisfies `url`. It works
from any context, scoped or root: the URL belongs to the page, not to an
element.

Outside of testthat, a failure aborts with a classed error of class
`"paparazzi_expectation_failure"`; inside testthat, the failure is
reported as a test failure instead. See
[`pz_expect_exists()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_exists.md)
for the retry, timeout, and bridge behavior shared by all expectations.

## Usage

``` r
pz_expect_url(ctx, url, ..., not = FALSE, timeout = NULL)
```

## Arguments

- ctx:

  A paparazzi context.

- url:

  The expected complete URL as a single string, or a single
  [`pz_regex()`](https://posit-dev.github.io/paparazzi/reference/pz_regex.md)
  pattern. Strings compare exactly after whitespace normalization. Use
  `pz_regex(..., fixed = TRUE)` for a literal substring, so punctuation
  such as `.` matches itself.

- ...:

  Checked empty; reserved for future use.

- not:

  Invert the check.

- timeout:

  Seconds to wait for the expectation to pass; `NULL` (default) uses the
  session default, `0` checks once.

## Value

`ctx`, invisibly.

## Examples

``` r
if (FALSE) { # paparazzi:::examples_run()
page <- pz_open(pz_example("tasks"))
page |> pz_expect_url(pz_regex("tasks.html", fixed = TRUE))

page |>
  pz_act_click(pz_loc(".filters a", match = "Done")) |>
  pz_expect_url(pz_regex("#done$"))
pz_close(page)
}
```
