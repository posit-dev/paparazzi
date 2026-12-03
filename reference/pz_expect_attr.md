# Expect attributes

`pz_expect_attr()` passes when at least one element matches and every
matched element satisfies every named attribute/value pair in `...`.
Missing attributes satisfy no pair. String values compare by exact
equality after whitespace normalization.

Use
[`pz_regex()`](https://posit-dev.github.io/paparazzi/reference/pz_regex.md)
as a pair's value to check a pattern instead of the complete attribute.
You can mix strings and regexes in one call. Whitespace and patterns
follow the same rules as
[`pz_expect_text()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_text.md);
a missing attribute never matches, not even an empty pattern.

A length-1 value applies to every element. A vector requires exactly
that many matches and compares pairwise, in order. With `.not = TRUE`,
the expectation passes when the combined condition does not hold,
including when no element matches.

Outside of testthat, a failure aborts with a classed error of class
`"paparazzi_expectation_failure"`; inside testthat, the failure is
reported as a test failure. See
[`pz_expect_exists()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_exists.md)
for the retry, timeout, and bridge behavior shared by all expectations.

## Usage

``` r
pz_expect_attr(ctx, .target = NULL, ..., .not = FALSE, .timeout = NULL)
```

## Arguments

- ctx:

  A paparazzi context.

- .target:

  A CSS selector string, a
  [`pz_loc()`](https://posit-dev.github.io/paparazzi/reference/pz_loc.md)
  spec, or a list of either. `NULL` selects the current context.

- ...:

  Named attribute/value pairs. Values are character vectors or single
  [`pz_regex()`](https://posit-dev.github.io/paparazzi/reference/pz_regex.md)
  values; use backticks for names such as `aria-expanded`. Dynamic dots
  support splicing a named list with `!!!`.

- .not:

  Invert the combined expectation?

- .timeout:

  Seconds to wait; `NULL` uses the session default.

## Value

`ctx`, invisibly.

## Examples

``` r
if (FALSE) { # paparazzi:::examples_run()
page <- pz_open(pz_example("tasks"))
page |> pz_expect_attr(
  pz_loc(".task", match = pz_regex("tax")),
  `data-priority` = "high"
)

page |>
  pz_act_click("#toggle_help") |>
  pz_expect_attr("#toggle_help", `aria-expanded` = "true") |>
  pz_expect_attr("#toggle_help", `aria-expanded` = pz_regex("^true$"))
pz_close(page)
}
```
