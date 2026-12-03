# Describe a JavaScript function

Use `pz_js()` to describe a JavaScript function in R. Supply the
function as a string of JavaScript code.

[`pz_loc()`](https://posit-dev.github.io/paparazzi/reference/pz_loc.md)
accepts this object in its `match` argument to select elements using a
JavaScript condition. See its "JavaScript conditions" section for how
paparazzi calls the function and what it must return.

## Usage

``` r
pz_js(source)
```

## Arguments

- source:

  A single string defining a JavaScript function, e.g.
  `"el => el.parentElement.matches('.ready')"` or
  `"function(el) { return el.querySelector('.status') !== null; }"`.

## Value

An object of class `paparazzi_js` containing the function code.

## See also

- [`pz_loc()`](https://posit-dev.github.io/paparazzi/reference/pz_loc.md)
  accepts the condition in `match` to select elements.

- [`pz_regex()`](https://posit-dev.github.io/paparazzi/reference/pz_regex.md)
  describes a text pattern for a locator or expectation.

- [`pz_evaluate()`](https://posit-dev.github.io/paparazzi/reference/pz_evaluate.md)
  runs JavaScript in the page and returns its result.

- [`pz_expect_js()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_js.md)
  checks a JavaScript condition on selected elements.

## Examples

``` r
ready <- pz_js('el => el.querySelector(".status")?.textContent === "Ready"')
pz_loc("tr", match = ready)
#> <paparazzi_loc> `tr` (match: pz_js("el => el.querySelector(\".status\")?.textContent === \"Ready\""))
```
