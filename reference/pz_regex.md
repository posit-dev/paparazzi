# Share a regular expression across locators and expectations

Use `pz_regex()` to describe a text pattern for a locator or
expectation. Set `ignore_case = TRUE` to match "Save", "save", and
"SAVE" alike. For a literal substring rather than a regex pattern, use
`fixed = TRUE`.

Before comparing text, paparazzi replaces runs of whitespace with a
single space and removes whitespace at the start and end. It leaves your
regex pattern unchanged. Missing values never match, even with an empty
pattern.

Pass the pattern to a locator or an expectation to use it; the same
pattern applies to every selected element. paparazzi checks regex syntax
when you use the pattern, so an invalid pattern raises an error then,
even if no elements match your selector.

## Usage

``` r
pz_regex(pattern, ..., ignore_case = FALSE, fixed = FALSE)
```

## Arguments

- pattern:

  A single string containing a regular expression, or a literal
  substring when `fixed = TRUE`. Patterns use JavaScript regular
  expression syntax in Unicode-aware mode, not R's regex syntax. An
  empty pattern is valid. Use R string escaping, e.g. `"\\d+"` for
  digits.

- ...:

  Checked empty; reserved for future use.

- ignore_case:

  Ignore case differences when matching?

- fixed:

  Match `pattern` as a literal substring rather than a regular
  expression? With `fixed = TRUE`, characters such as `(`, `.`, and `*`
  match themselves rather than having their regex meanings. paparazzi
  collapses and trims whitespace in the substring as well as the text
  being checked. For exact literal matching, use a bare string instead
  of `pz_regex()`.

## Value

A regular expression object of class `paparazzi_regex`. Supply this
object on its own, not in a vector or list of patterns.

## See also

- [`pz_loc()`](https://posit-dev.github.io/paparazzi/reference/pz_loc.md)
  accepts a regex in `match` to find elements by their text.

- [`pz_expect_text()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_text.md),
  [`pz_expect_value()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_value.md),
  and
  [`pz_expect_attr()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_attr.md)
  accept regexes to check element text, input values, and attributes.

- [`pz_expect_url()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_url.md)
  and
  [`pz_expect_title()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_title.md)
  accept regexes to check the page's URL and title.

## Examples

``` r
ready <- pz_regex("^Report \\d+ ready$", ignore_case = TRUE)
pz_loc(".report", match = ready)
#> <paparazzi_loc> `.report` (match: pz_regex("^Report \\d+ ready$", ignore_case = TRUE))
pz_loc("button", match = "Save")
#> <paparazzi_loc> `button` (match: "Save")
pz_loc("button", match = pz_regex("Save (draft)", fixed = TRUE))
#> <paparazzi_loc> `button` (match: pz_regex("Save (draft)", fixed = TRUE))
```
