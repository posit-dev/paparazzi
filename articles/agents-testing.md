# Agent guide: Testing

paparazzi tests check what a user sees in a real browser. A test runs
the same actions a screenshot or recording would, and its expectations
wait for each step’s result before the next one starts.

## Test the action and its result

Inside
[`testthat::test_that()`](https://testthat.r-lib.org/reference/test_that.html),
every `pz_expect_*()` call is a testthat expectation, and a failure
fails the test. Outside testthat, a failure is an error of class
`paparazzi_expectation_failure` that reports the target, the last value
seen and how long it waited. A passing expectation returns the context
invisibly, so it sits in the middle of a chain.

Open the page with
[`pz_local_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
so it closes when the test ends, pass or fail. Pages opened from an app
path stop their server too.

``` r

library(paparazzi)

testthat::test_that("adding a task inserts its title first", {
  page <- pz_local_page(pz_example("tasks"), width = 1000, height = 720)
  page |>
    pz_act_type("Repot the fern", target = "#task_title") |>
    pz_act_click("#add_task") |>
    pz_expect_text(
      "Repot the fern",
      target = pz_loc(".task-title", which = "first")
    ) |>
    pz_expect_count(8, target = ".task")
})
```

The click waits until the Add button can be clicked; the text
expectation waits for the save to finish. Those are two different
conditions, so expect each step’s result before starting the next.

## Choose the expectation that states the behavior

Choose the expectation that states the behavior precisely:

| Intended result | Expectation |
|----|----|
| DOM element appears or is removed | [`pz_expect_exists()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_exists.md) with `not` as needed |
| All matched elements are shown | [`pz_expect_visible()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_visible.md) |
| No match is visible | [`pz_expect_hidden()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_visible.md) |
| Collection has a size or range | `pz_expect_count(n)` or `min` / `max` |
| Displayed text changes | [`pz_expect_text()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_text.md) |
| Input value changes | [`pz_expect_value()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_value.md) |
| CSS class marks state | [`pz_expect_class()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_class.md) |
| Checkbox or radio is checked | [`pz_expect_checked()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_checked.md) |
| Control is enabled | [`pz_expect_enabled()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_enabled.md) |
| Focus or viewport placement matters | [`pz_expect_focused()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_focused.md), [`pz_expect_in_viewport()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_in_viewport.md) |
| Navigation reaches the destination | [`pz_expect_url()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_url.md), [`pz_expect_title()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_title.md) |
| App-specific DOM predicate holds | [`pz_expect_js()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_js.md) |
| Shiny input, output, or app-defined test value matches | [`pz_expect_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_shiny_value.md) |

Most element expectations need at least one match, and every match must
pass;
[`pz_expect_exists()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_exists.md)
needs just one. To check one row, target it with `match` or `within`.
[`pz_expect_hidden()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_visible.md)
also passes when the element is absent, so pair it with
[`pz_expect_exists()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_exists.md)
when presence matters.

``` r

testthat::test_that("help starts hidden and can be opened", {
  page <- pz_local_page(pz_example("tasks"))
  page |>
    pz_expect_exists(target = "#help") |>
    pz_expect_hidden(target = "#help") |>
    pz_act_click("#toggle_help") |>
    pz_expect_visible(target = "#help")
})
```

Values that live on the server rather than the page have their own
expectation.
[`pz_expect_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_shiny_value.md)
reads one Shiny input, output, or app-defined test value from the page’s
session and retries until it matches, so it can wait for the app to
register a value or for a render to land:

``` r

testthat::test_that("adding a task updates the summary", {
  page <- pz_local_page(pz_example("tasks-app"))
  page |>
    pz_set_value("Buy milk", target = "#title") |>
    pz_act_click("#add") |>
    pz_expect_shiny_value("3 tasks", output = "summary")
})
```

An expectation passes at the first matching read, so it can pass on the
way to a final value. For an exact count, wait for something the page
shows after the last change, then read once with
[`pz_get_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_get_shiny_value.md)
and compare with testthat, or pass `timeout = 0`. See Shiny for the
three kinds of values, comparators, `not = TRUE`, test mode, and what an
app registers with `exportTestValues()`.

## Match text and values

[`pz_expect_text()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_text.md)
collapses whitespace and trims on both sides. A bare string checks
exact, case-sensitive equality with the whole observed text; pass
[`pz_regex()`](https://posit-dev.github.io/paparazzi/reference/pz_regex.md)
for a pattern, or
[`pz_regex()`](https://posit-dev.github.io/paparazzi/reference/pz_regex.md)
with `fixed = TRUE` for a literal substring. One expected value applies
to every match; a character vector needs exactly that many matches and
compares them in document order.

``` r

testthat::test_that("text entry updates the input value", {
  page <- pz_local_page(pz_example("tasks"))
  page |>
    pz_act_type("Buy milk", target = "#task_title") |>
    pz_expect_value("Buy milk", target = "#task_title")
  testthat::expect_identical(pz_get_value(page, target = "#task_title"), "Buy milk")
})
```

Getters return plain values and end the chain, so compare them with
ordinary testthat expectations.
[`pz_get_count()`](https://posit-dev.github.io/paparazzi/reference/pz_get_count.md)
reads once and can return zero; use
[`pz_expect_count()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_count.md)
when the count is about to change.

Use
[`pz_regex()`](https://posit-dev.github.io/paparazzi/reference/pz_regex.md)
to share one pattern between a locator and
[`pz_expect_text()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_text.md),
[`pz_expect_value()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_value.md),
[`pz_expect_attr()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_attr.md),
[`pz_expect_url()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_url.md)
or
[`pz_expect_title()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_title.md).
The same value applies to every matched element. paparazzi collapses
whitespace and trims the text it reads before matching, but leaves regex
pattern source unchanged. With `fixed = TRUE`, it also collapses and
trims whitespace in the literal substring. An empty string can match an
empty pattern, but an absent attribute or value property never matches.
Pass one regex value rather than a vector or list of them, and don’t mix
regex values with strings inside one expected vector. paparazzi checks
the pattern when the value is used, so an invalid pattern errors at that
point, even when nothing matches the target.

``` r

pz_with_page(pz_example("tasks"), function(page) {
  label <- pz_regex("^Renew passport$", ignore_case = TRUE)
  passport_title <- pz_loc(".task-title", match = label)
  pz_expect_text(page, label, target = passport_title)
  pz_expect_attr(
    page, pz_loc(".task", match = pz_regex("passport")),
    !!!list(`data-priority` = pz_regex("^(high|normal)$"), draggable = "true")
  )
})
```

Attribute calls also accept a named list spliced with `!!!`, as above.
One pair’s value can be a bare string while another is a
[`pz_regex()`](https://posit-dev.github.io/paparazzi/reference/pz_regex.md).
Each pair accepts a character vector or one regex, not a vector of
regexes.

## Wait on conditions, not time

Expectations retry until they pass or time out. `timeout = NULL` uses
the page’s default, set with `pz_open(timeout = )` or through
[`pz_local_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md).
`timeout = 0` checks once, for when an earlier step already waited.

When there’s no particular value to expect, wait on a condition instead:
[`pz_wait_for_shiny_idle()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_shiny_idle.md)
for reactive work,
[`pz_wait_for_stable()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_stable.md)
for settled layout or text, or
[`pz_wait_for_js()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_js.md)
for a page-level JavaScript expression.
[`pz_wait()`](https://posit-dev.github.io/paparazzi/reference/pz_wait.md)
is a fixed wait that keeps the browser running, recordings included.

Pointer actions already wait for their own target to stop moving: a
click waits until the target’s bounding box is the same in two
consecutive animation frames. If the page isn’t producing frames, as in
a background tab, the click compares the box between timer ticks instead
of hanging. When the next step depends on several elements or a whole
container settling, such as a list that reflows after an insert, wait
for it with `pz_wait_for_stable(prop = "rect")` first.

``` r

pz_with_page(pz_example("tasks"), function(page) {
  page |>
    pz_wait_for_js("document.readyState === 'complete'") |>
    pz_wait_for_stable(target = ".task-list", prop = "rect", for_ms = 200) |>
    pz_expect_count(7, target = ".task", timeout = 0)
})
```

The default page timeout is ten seconds. For a slow app, raise the
timeout rather than adding fixed pauses.

## Test navigation between documents

Serve test pages over HTTP so links and history behave as they do on a
real site. This example writes two small pages joined by a link, then
tests the click, the destination and the way back. It needs httpuv. The
function owns the server and the test owns the page.

``` r

check_navigation <- function() {
  site <- tempfile("paparazzi-site-")
  dir.create(site)
  withr::defer(unlink(site, recursive = TRUE))
  writeLines(
    '<title>Start</title><a id="next" href="next.html">Continue</a>',
    file.path(site, "index.html")
  )
  writeLines('<title>Next</title><h1>Arrived</h1>', file.path(site, "next.html"))
  server <- pz_serve_static(site)
  withr::defer(server$stop())

  testthat::test_that("the link opens the next document", {
    page <- pz_local_page(server)
    page |>
      pz_act_click("#next") |>
      pz_wait_for_navigation() |>
      pz_expect_url(pz_regex("/next.html", fixed = TRUE)) |>
      pz_expect_text("Arrived", target = "h1") |>
      pz_nav_back() |>
      pz_expect_title("Start")
  })
}
check_navigation()
```

Navigation resets scopes to the root, so find the destination’s elements
again (see Locators and scopes).

## Inspect state when a test fails

[`pz_inspect()`](https://posit-dev.github.io/paparazzi/reference/pz_inspect.md)
prints the page’s state, and getters return specific values to R. A
screenshot with an explicit path saves evidence without opening a
viewer, and the chain continues.

``` r

pz_with_page(pz_example("tasks"), function(page) {
  page |> pz_expect_visible(target = "#new_task")
  pz_inspect(page)
  pz_get_elements(page, target = "#new_task input")
  pz_get_attr(page, "type", target = "#task_title")
  pz_get_style(page, "display", target = "#new_task")
  page |> pz_screenshot(tempfile(fileext = ".png"), frame = "#new_task")
})
```

For checks no built-in expectation covers,
[`pz_expect_js()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_js.md)
takes a JavaScript function that receives each matched element; the
check passes when every match returns a truthy value. At the root, the
target defaults to the page body. To read a value rather than check one,
[`pz_evaluate()`](https://posit-dev.github.io/paparazzi/reference/pz_evaluate.md)
evaluates JavaScript in the page and returns the result; it ends the
chain, so assign it instead of piping it.

``` r

pz_with_page(pz_example("tasks"), function(page) {
  page |>
    pz_expect_js("el => el.querySelectorAll('.task').length === 7")
})
```

[`pz_wait_for_js()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_js.md)
takes different JavaScript: an expression about the whole page, with no
`el` and no `target`, polled until it’s truthy. Don’t swap the two. A
function given to
[`pz_wait_for_js()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_js.md)
is truthy, so the wait passes at once without calling it; a bare
expression given to
[`pz_expect_js()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_js.md)
fails with a JavaScript error. Keep the
[`pz_expect_js()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_js.md)
function synchronous, since an `async` function returns a promise that
is always truthy. See the Shiny reference for the two side by side.

``` r

pz_with_page(pz_example("tasks"), function(page) {
  page |>
    pz_wait_for_js("document.querySelectorAll('.task').length === 7") |>
    pz_expect_js("el => el.querySelectorAll('.task').length === 7")
})
```

Browser tests need Chrome or Chromium where chromote can find it.

## Isolate browser state between tests

Two tests that visit the same origin share browser-side state — cookies,
Web Storage, IndexedDB, cache — even across fresh pages, so a value one
test leaves behind is still there when the next one opens the page. A
browser context isolates that state instead.
[`pz_local_browser_context()`](https://posit-dev.github.io/paparazzi/reference/pz_browser_context.md)
creates one that closes when the test ends, pass or fail, and
[`pz_local_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
opens the test’s page in it:

``` r

testthat::test_that("the page starts clean for a new visitor", {
  browser_context <- pz_local_browser_context()
  page <- pz_local_page(pz_example("tasks"), browser_context = browser_context)
  testthat::expect_null(pz_evaluate(page, "localStorage.getItem('visitor')"))
})
```

The same interface covers the other isolation needs. To keep state
across page closure — a returning visitor, a session that survives
navigation — close the page and open the next one in the same context.
To group several pages or viewports as one user, or to run several users
side by side, open each user’s pages in its own context. Pages in one
context share its state; separate contexts share nothing.

``` r

testthat::test_that("state survives closing the page", {
  # One server for both pages: storage is per origin, and each
  # pz_open() of an HTML file starts a server on a fresh port.
  server <- pz_serve_static(pz_example("tasks"))
  withr::defer(server$stop())
  browser_context <- pz_local_browser_context()
  first <- pz_local_page(server, browser_context = browser_context)
  pz_evaluate(first, "localStorage.setItem('visitor', 'returning')")
  pz_close(first)

  second <- pz_local_page(server, browser_context = browser_context)
  testthat::expect_identical(
    pz_evaluate(second, "localStorage.getItem('visitor')"),
    "returning"
  )
})
```

A browser context isolates browser-side state only. Shiny server state,
the app’s R process, the filesystem and ports are not isolated: pages
from different contexts that open the same app still meet in one server.
A shared Shiny server can save startup time while each page still gets
its own app session (see Shiny).
