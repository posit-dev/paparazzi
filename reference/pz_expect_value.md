# Expect element values

`pz_expect_value()` passes when at least one element matches and the
`value` property of every match satisfies `value`. Elements without a
value property (paragraphs, divs) read as missing and satisfy no
`value`. Checkbox and radio values come from their `value` attribute
(the default is `"on"`), whatever their checked state.

A length-1 `value` applies to every match. A length-`n` `value` requires
exactly `n` matches and compares pairwise, in order. With `not = TRUE`,
the expectation passes when no match satisfies `value`, including when
nothing matches.

A string checks the complete value;
[`pz_regex()`](https://posit-dev.github.io/paparazzi/reference/pz_regex.md)
checks a pattern. Whitespace and patterns follow the same rules as
[`pz_expect_text()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_text.md).
A missing value never matches, not even an empty pattern.

Outside of testthat, a failure aborts with a classed error of class
`"paparazzi_expectation_failure"`; inside testthat, the failure is
reported as a test failure instead. See
[`pz_expect_exists()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_exists.md)
for the retry, timeout, and bridge behavior shared by all expectations.

## Usage

``` r
pz_expect_value(ctx, value, target = NULL, ..., not = FALSE, timeout = NULL)
```

## Arguments

- ctx:

  A paparazzi context.

- value:

  A character vector of expected values: length 1 applies to every
  match, length `n` is compared pairwise in order. Strings compare by
  exact equality after whitespace normalization. Or a single
  [`pz_regex()`](https://posit-dev.github.io/paparazzi/reference/pz_regex.md)
  value to check the same pattern against every element.

- target:

  A CSS selector string, a
  [`pz_loc()`](https://posit-dev.github.io/paparazzi/reference/pz_loc.md)
  spec, or a list of specs and strings (a union matching any of them).
  `NULL` means the current context: the pinned set at a scoped context,
  or the page body at the root, so `pz_expect_text(page, "Welcome")`
  checks the page text.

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
page |> pz_expect_value("normal", target = "#task_priority")
page |>
  pz_expect_value(pz_regex("^(low|normal|high)$"), target = "#task_priority")

page |>
  pz_act_type("Buy milk", target = "#task_title") |>
  pz_expect_value(pz_regex("milk"), target = "#task_title")
pz_close(page)
}
```
