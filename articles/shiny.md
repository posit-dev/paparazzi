# Shiny apps

In this article, we’ll open, test, and record a Shiny version of the
task tracker that comes with paparazzi. A Shiny app is still a web page.
Actions, expectations, screenshots, and recordings work on it exactly as
they do on any other page. Shiny only adds a few things for you to
learn.

Those few things come from how Shiny apps work. We first have to start
up a Shiny server to run the app before a browser can open it. And the
app isn’t ready when the browser finishes loading the page: you have to
wait for the outputs from the server to settle. You wait again each time
a change to an input makes the server update an output. Also some
inputs, like selectize dropdowns and sliders, are awkward to set by
clicking, and some results stay in the server and never appear on the
page. We’ll see how paparazzi handles each of these, then use the same
code to both test the app *and* grab a screen recording.

If you haven’t used paparazzi before, start with the [Get started
article](https://posit-dev.github.io/paparazzi/articles/paparazzi.md),
which introduces actions, expectations, and scopes on a static page.
You’ll need Chrome or another Chromium-based browser, the shiny package,
and, for the recording at the end, the gifski and png packages.

``` r

library(paparazzi)
```

## Open an app

[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
opens a Shiny app when you give it the app’s directory or `app.R` file.
paparazzi starts the app in a background R process, opens it in the
browser, and waits until Shiny is ready. `pz_example("tasks-app")`
returns the path to the example app, a simple Shiny version of the task
tracker from the Get started article:

``` r

page <- pz_open(
  pz_example("tasks-app"),
  width = 720,
  height = 640
)

page |> pz_screenshot()
```

![The Shiny task app: a title input, a priority dropdown, an Add button,
and a list of two tasks.](shiny_files/figure-html/unnamed-chunk-2-1.png)

paparazzi considers Shiny ready when it’s **idle**: the browser has
connected to the app, and Shiny hasn’t been busy or recalculating any
outputs for at least 200 milliseconds. The list is already in the
screenshot because
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
waited the half second the app takes to render it.

Because paparazzi started a Shiny server for this page, `pz_close(page)`
both closes the page in the browser *and* stops the app. The app runs in
a separate R process and can’t see objects in your R session. If the app
needs settings, pass them to
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
as environment variables with `envvars`, or as
[`shiny::runApp()`](https://rdrr.io/pkg/shiny/man/runApp.html) options
with `shiny_options`.

## Wait for the server

Because a Shiny app typically does its work on the server, the page
updates a moment after a person using the app changes an input. When a
person using the app clicks Add, the browser sends a message to the
server, which adds the task, recalculates the summary, and re-renders
the list. Until the server finishes, the page still shows the old list.

[`pz_wait_for_shiny_idle()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_shiny_idle.md)
waits until Shiny is idle again. Use it when you need the app to catch
up but don’t need to check a specific value:

``` r

page |>
  pz_set_value("Buy milk", target = "#title") |>
  pz_act_click("#add") |>
  pz_wait_for_shiny_idle()

pz_get_text(page, target = "#summary")
#> [1] "3 tasks"
```

[`pz_set_value()`](https://posit-dev.github.io/paparazzi/reference/pz_set_value.md)
works the same on any page by setting the input’s value and firing the
`input` and `change` events that Shiny listens for.

When you know what the page should show, use an expectation instead. An
expectation waits for exactly what you care about. It retries until the
page shows the value you expect. If the value never appears, the error
message shows the value you expected and the last value paparazzi found:

``` r

page |>
  pz_set_value("Renew library card", target = "#title") |>
  pz_act_click("#add") |>
  pz_expect_text("4 tasks", target = "#summary")
```

## Set inputs through Shiny

Some Shiny inputs are hard to set by clicking. The priority input in
this app is a selectize input: Shiny hides the `<select>` element and
builds the dropdown that a person using the app sees from other
elements. Shiny reads and updates each input through its **input
binding**, a JavaScript object with the code that gets and sets values
for that kind of input.

[`pz_set_shiny_input()`](https://posit-dev.github.io/paparazzi/reference/pz_set_shiny_input.md)
sets an input through its binding. It takes the input’s ID and a value,
then waits for Shiny to go idle before the next step runs. The dropdown
on the page shows the new value, and the server receives it:

``` r

page |>
  pz_set_shiny_input("priority", "high") |>
  pz_screenshot(frame = pz_frame(".selectize-control", pad = 8))
```

![The priority dropdown showing
high.](shiny_files/figure-html/unnamed-chunk-5-1.png)

[`pz_set_shiny_input()`](https://posit-dev.github.io/paparazzi/reference/pz_set_shiny_input.md)
works with inputs whose binding can set a value, including sliders and
date ranges. For file inputs and action buttons, which it can’t set, use
[`pz_set_files()`](https://posit-dev.github.io/paparazzi/reference/pz_set_files.md)
and
[`pz_act_click()`](https://posit-dev.github.io/paparazzi/reference/pz_act_click.md).

For inputs that are easy to reach, like text boxes and buttons,
[`pz_act_type()`](https://posit-dev.github.io/paparazzi/reference/pz_act_type.md),
[`pz_set_value()`](https://posit-dev.github.io/paparazzi/reference/pz_set_value.md),
and
[`pz_act_click()`](https://posit-dev.github.io/paparazzi/reference/pz_act_click.md)
are closer to what a person using the app does. In a recording,
[`pz_act_type()`](https://posit-dev.github.io/paparazzi/reference/pz_act_type.md)
types one character at a time, while
[`pz_set_shiny_input()`](https://posit-dev.github.io/paparazzi/reference/pz_set_shiny_input.md)
and
[`pz_set_value()`](https://posit-dev.github.io/paparazzi/reference/pz_set_value.md)
change the value at once. Prefer actions in anything you record.

## Read values from the server

The page shows only part of the app’s state. When an app runs in Shiny’s
**test mode**, you can also read three kinds of values from the app’s
server: inputs, outputs, and values that the app exports for its tests.
paparazzi runs the apps it starts in test mode, so we can read from this
one right away.

[`pz_get_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_get_shiny_value.md)
reads one value from the page’s Shiny session and returns it as an R
value. You name the value with exactly one of the `input`, `output`, or
`export` arguments. We’ll read the summary output:

``` r

pz_get_shiny_value(page, output = "summary")
#> [1] "4 tasks"
```

The server last sent “4 tasks” to the browser for the summary, which is
the text the page shows.

You don’t need to change the app to read its inputs and outputs. With
`input = "title"`, paparazzi returns the value of `input$title` in the
app’s server. With `output`, paparazzi returns what the output’s render
function last sent to the browser. If that render function failed,
[`pz_get_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_get_shiny_value.md)
doesn’t throw an error; it returns Shiny’s description of the error as
the value.

The third kind, an **export**, is a value that the app defines for its
tests. In the app’s server, you register exports with
`session$exportTestValues()`. An export can make any server state
readable, including state that the page never shows. For example, an app
that calls a model provider can count those calls and export the count:

``` r

# In the app's server
provider_calls <- shiny::reactiveVal(0L)
# Wherever the app calls the provider:
provider_calls(provider_calls() + 1L)

# Registered once, during server setup
session$exportTestValues(provider_calls = provider_calls())

# In the test, against an app that registers it
pz_get_shiny_value(page, export = "provider_calls")
```

`session$exportTestValues()` registers the expression
`provider_calls()`, not the count at the moment of registration. Shiny
evaluates that expression in the live session each time paparazzi reads
the export, including on every retry of an expectation. Keep exported
expressions free of side effects, so that reading a value never changes
the app.

paparazzi passes names to Shiny unchanged. For a value inside a module,
write the full name, which starts with the module’s ID:
`"editor-priority"` for an input or output, and
`"editor-provider_calls"` for an export registered inside
`moduleServer("editor", ...)`. Inside nested modules, the name starts
with the ID of each enclosing module in turn.

If the session doesn’t have the value yet,
[`pz_get_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_get_shiny_value.md)
throws an error that names the kind of value and its name. An input is
missing until the browser sends its first value, an output until the
server sends its first render, and an export until the app registers it.
A value of `NULL` isn’t missing: when the app holds `NULL`,
[`pz_get_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_get_shiny_value.md)
returns `NULL`.

To wait for a value instead of reading it once, use
[`pz_expect_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_shiny_value.md).
It reads the value again and again until the value matches the one you
expect or the timeout runs out. It keeps reading while the name is
missing, too, so it can wait for an export that the app registers late.
If the value never matches, the failure message names the input, output,
or export and shows the last value paparazzi read, or says that the name
never appeared. Here we set the priority and expect the server to have
it:

``` r

page |>
  pz_set_shiny_input("priority", "normal") |>
  pz_expect_shiny_value("normal", input = "priority")
```

The expectation passed, so the chunk prints nothing.

By default,
[`pz_expect_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_shiny_value.md)
compares the two values with
[`all.equal()`](https://rdrr.io/r/base/all.equal.html), which tolerates
small numeric differences and treats `2` and `2L` as equal. To compare
them another way, pass a function as `compare`. paparazzi calls it with
the value it read and the value you expect.
[`identical()`](https://rdrr.io/r/base/identical.html) requires an exact
match, including the type, so an integer count needs `2L`. The summary
is text, so an exact check here looks like this:

``` r

page |>
  pz_expect_shiny_value("4 tasks", output = "summary", compare = identical)
```

`compare` can also be a function you write, for matching a pattern or
part of a structured value. It returns `TRUE` or `FALSE`, or a character
vector that describes the differences, where an empty vector means the
values are equal. Returning the differences lets the failure message say
what didn’t match, while a bare `TRUE` or `FALSE` leaves it with only
“compare() returned FALSE”. Here `matches()` treats the expected value
as a regular expression:

``` r

matches <- function(actual, expected) {
  if (grepl(expected, actual)) {
    return(character())
  }
  paste0("\"", actual, "\" doesn't match /", expected, "/")
}

page |>
  pz_expect_shiny_value("^[0-9]+ tasks$", output = "summary", compare = matches)
```

When the pattern doesn’t match, the failure message shows the last value
paparazzi read and the differences that `matches()` returned:

``` r

page |>
  pz_expect_shiny_value(
    "^[0-9]+ items$",
    output = "summary",
    compare = matches,
    timeout = 1
  )
#> Error in `pz_expect_shiny_value()`:
#> ! Expected Shiny output "summary" to match "^[0-9]+ items$"
#> Target: the page's Shiny session
#> Last seen: "4 tasks" (differences: "4 tasks" doesn't match /^[0-9]+ items$/)
#> Waited 1s.
```

`compare` must return one `TRUE` or `FALSE`, or a character vector, so a
test that works on every element of a vector, like
[`grepl()`](https://rdrr.io/r/base/grep.html) on a value with several
elements, needs [`all()`](https://rdrr.io/r/base/all.html) around it. If
`compare` returns anything else or fails with an error, the expectation
fails at once instead of retrying, because retrying wouldn’t change the
answer.

Test mode exposes the app’s server state to anyone who can reach the
app, so use it for test apps rather than production ones. To start an
app with paparazzi but without test mode, pass `test.mode = FALSE` in
`shiny_options`. For an app you started outside paparazzi, run it with
`shiny::runApp(test.mode = TRUE)` before you read its values.

paparazzi doesn’t cache values. Each time it reads one, it finds the
page’s current Shiny session and asks that session for the value. If the
page keeps the same session after a navigation, its values are still
there. After a reload, or a navigation that starts a new session,
paparazzi reads the new session, where a value is missing until the app
sends or registers it again. If you reload without waiting, call
[`pz_wait_for_shiny_idle()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_shiny_idle.md)
before reading.

Neither waiting for Shiny to go idle nor reading a value tells you
whether the app has written anything to disk or to any other store
outside the session.

## Poll for a value or check it once

[`pz_expect_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_shiny_value.md)
polls: it passes at the first read that matches. That’s what you want
when a value is on its way, such as the summary after a click or an
export the app registers late. Poll for the positive condition you
expect, like `"4 tasks"`, rather than for the old value to go away, and
the expectation also waits for the app to catch up.

Passing at the first match has a cost. The expectation shows that the
value matched once, not that it has stopped changing. Suppose each click
in an app makes two provider calls, one after the other, and we expect
the export to reach `1`:

``` r

# This can pass between the first call and the second
page |>
  pz_act_click("#ask") |>
  pz_expect_shiny_value(1L, export = "provider_calls")
```

The count passes through `1` on its way to `2`, so the expectation can
pass while the second call is still running. A passing poll like this
doesn’t show that the app made exactly one call.

For an exact count, we wait for something that only happens after the
last change and then check the value once. A reply that the page shows
is the best signal, because the page shows what a person using the app
sees.
[`pz_wait_for_shiny_idle()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_shiny_idle.md)
also works, but idle only means Shiny’s busy signal has cleared. Once
the app has settled, read the value with
[`pz_get_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_get_shiny_value.md)
and compare it with an ordinary testthat expectation:

``` r

page |>
  pz_act_click("#ask") |>
  pz_expect_count(2, target = ".reply")

testthat::expect_identical(
  pz_get_shiny_value(page, export = "provider_calls"),
  2L
)
```

To keep paparazzi’s failure message, call
[`pz_expect_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_shiny_value.md)
with `timeout = 0` instead. It reads the value once and fails at once if
the value doesn’t match:

``` r

pz_expect_shiny_value(page, 2L, export = "provider_calls", timeout = 0)
```

A value of `NULL` is still a value. An export that the app registers as
`NULL`, for example a `last_error` that starts empty, is present, so
`pz_expect_shiny_value(page, NULL, export = "last_error")` passes. A
name the app hasn’t registered is absent, and absence never matches, not
even `NULL`: the expectation retries until the timeout and then reports
that the name never appeared.

`not = TRUE` also needs the name to be present, and it negates only the
comparison. It passes at the first read of a present value that differs,
which may be a value on its way to the one you want, so it can’t wait
for a name to disappear. To check that a name isn’t there, read it once
after the app has settled and expect the read to fail. Here we confirm
that the app never registers a `retry_count`:

``` r

testthat::expect_error(
  pz_get_shiny_value(page, export = "retry_count"),
  "not present"
)
```

## Share one app across pages

Each time you give
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
an app path, paparazzi starts another copy of the app in its own R
process, and starting an app takes time.

When you want the same app in several browser windows at once, like a
desktop window and a phone-sized one, start the app once with
[`pz_serve_shiny()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_shiny.md)
and pass the handle it returns to each
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
call. Printing the handle shows the app’s URL and whether it’s running:

``` r

app <- pz_serve_shiny(pz_example("tasks-app"))
app
#> <paparazzi app> http://127.0.0.1:5048/ -- running (pid 13671)

desktop <- pz_open(app, width = 1024, height = 640)
phone <- pz_open(app, width = 390, height = 640, mobile = TRUE)
```

Each page gets its own Shiny session and its own task list. When we add
a task on the desktop page, the phone page still shows the two tasks the
app starts with:

``` r

desktop |>
  pz_set_value("Buy milk", target = "#title") |>
  pz_act_click("#add") |>
  pz_expect_text("3 tasks", target = "#summary")

pz_get_text(phone, target = "#summary")
#> [1] "2 tasks"
```

Closing a page opened from a handle leaves the app running, and you stop
the app yourself when you’re done. Before stopping it, `app$logs()`
returns the app’s stdout and stderr, which helps when an app fails to
start or errors partway through:

``` r

pz_close(desktop)
pz_close(phone)

head(app$logs())
#> [1] "Loading required package: shiny"    "Running application in test mode." 
#> [3] ""                                   "Listening on http://127.0.0.1:5048"
app$stop()
```

In a script, `withr::defer(app$stop())` stops the app even if a later
step fails.

Pages opened from the same handle share the server, but each one opens
in Chrome’s default browser context, so they also share its cookies and
Web Storage with every other page that has visited the origin. To treat
several pages as one user, open them in one browser context: they share
the browser-side state the way one person’s tabs do. A second context is
a second user, and the two groups share nothing.

``` r

# app$stop() ran above, so this chunk shows the pattern rather than running it.
other_user <- pz_browser_context()
withr::defer(pz_close(other_user))

page <- pz_open(app, browser_context = other_user, width = 1024, height = 640)
page |> pz_expect_text("2 tasks", target = "#summary")
```

Closing a browser context closes the pages in it. In a function or a
test,
[`pz_local_browser_context()`](https://posit-dev.github.io/paparazzi/reference/pz_browser_context.md)
does the deferred close for you, and
[`pz_with_browser_context()`](https://posit-dev.github.io/paparazzi/reference/pz_browser_context.md)
closes the context when its code finishes.
[`pz_local_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
and
[`pz_with_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
do the same for a page.

A browser context isolates browser-side state only: cookies, Web
Storage, IndexedDB and cache. The app’s R process and its server-side
state are not isolated, so pages from different contexts that open the
same app still meet in one server.

## Test an app

You can write tests for a Shiny app with the same functions we’ve used
so far. When paparazzi’s expectations run inside a
[testthat](https://testthat.r-lib.org/) test, each one counts as a
testthat expectation, and a failed one fails the test.
[`pz_local_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
opens a page and closes it when the test ends. Given an app path, it
also starts the app and stops it when the test ends. Here’s the “Buy
milk” step from earlier as a test:

``` r

test_that("adding a task updates the summary", {
  browser_context <- pz_local_browser_context()
  page <- pz_local_page(pz_example("tasks-app"), browser_context = browser_context)

  page |>
    pz_set_value("Buy milk", target = "#title") |>
    pz_act_click("#add") |>
    pz_expect_text("3 tasks", target = "#summary")
})
```

The browser context gives each test a clean start. Browser-side state
such as cookies, Web Storage, IndexedDB and cache outlives pages, and
the app’s client-side JavaScript runs on load, before your first
expectation. State a previous test left behind on the app’s origin can
act before your test gets control, so a test can fail before any of its
own steps run.
[`pz_local_browser_context()`](https://posit-dev.github.io/paparazzi/reference/pz_browser_context.md)
creates a fresh context that closes when the test ends, after
[`pz_local_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
has closed the page and stopped the app.

A context isolates browser-side state only. Shiny server state, the
app’s R process and its port are shared: pages from different contexts
that open the same app still reach the same server.

A page opened from an app path owns the app paparazzi started for it,
and
[`pz_local_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
stops that app when the test ends. While the test runs, the handle is
reachable as `page$app`: `page$app$logs()` returns the app’s stdout and
stderr, which helps when a test fails for a reason the page doesn’t
show, such as an error inside the server.

For your own app, give
[`pz_local_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
the path to the app’s directory. To share one running app across tests,
start it with
[`pz_serve_shiny()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_shiny.md)
in a setup file and pass the handle to
[`pz_local_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
instead. Then you stop the app yourself, for example with
`withr::defer(app$stop(), testthat::teardown_env())` in the same setup
file.

[shinytest2](https://rstudio.github.io/shinytest2/) is also built for
testing Shiny apps, and it works differently. With shinytest2, you check
the app’s reactive logic by comparing the app’s inputs, outputs, and
screenshots against saved snapshots. With paparazzi, you check what a
person using the app sees and does: you describe elements with CSS
selectors, and paparazzi uses the page with the same mouse and keyboard
events as that person. When the result you need to check is server state
rather than something on the page, you can read it directly with
[`pz_get_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_get_shiny_value.md).
Both can live in the same test suite.

## Test development package code

When a package’s browser tests exercise an app that uses the package
under development, the app must load the development sources in its own
R process. Calling
[`pkgload::load_all()`](https://pkgload.r-lib.org/reference/load_all.html)
in the test process does not affect the separate app process that
paparazzi starts.

You can pass the package root to the app with an environment variable.
Put this bootstrap at the top of `app.R`, before
[`library(mypackage)`](https://rdrr.io/r/base/library.html) and other
package-dependent code. If `global.R` or `R/` helpers use the package,
put the bootstrap at the start of `global.R` instead:

``` r

if (nzchar(Sys.getenv("MYPACKAGE_DEV_ROOT"))) {
  pkgload::load_all(
    Sys.getenv("MYPACKAGE_DEV_ROOT"),
    export_all = FALSE,
    attach_testthat = FALSE
  )
}
library(mypackage)
```

These settings attach the package’s NAMESPACE exports without attaching
internal objects or testthat helpers. As with
[`library(mypackage)`](https://rdrr.io/r/base/library.html), package
imports are not attached as app globals. The package running the tests
should list `pkgload` in `Suggests`.

Your test passes the package root, or an empty string during R CMD
check, when the version to test is the installed package that the check
built:

``` r

dev_root <- if (testthat::is_checking()) {
  ""
} else {
  normalizePath(testthat::test_path("../.."), winslash = "/", mustWork = TRUE)
}
page <- pz_local_page(
  app_path,
  envvars = c(MYPACKAGE_DEV_ROOT = dev_root)
)
```

Here, `app_path` points to the test app and
`testthat::test_path("../..")` finds the package root from
`tests/testthat/`.
[`normalizePath()`](https://rdrr.io/r/base/normalizePath.html) makes
that root absolute so it remains valid when Shiny changes the working
directory to source the app. You can pass the same `envvars` to
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
or
[`pz_serve_shiny()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_shiny.md).
A package with several test apps can share the bootstrap through a
helper.

If the app directory is also the package root, add
`R/_disable_autoload.r`. With this file in place, Shiny doesn’t source
the package’s `R/` files a second time as app helpers after `load_all()`
has loaded them.

## Test startup and protocol behavior

Actions like
[`pz_act_click()`](https://posit-dev.github.io/paparazzi/reference/pz_act_click.md)
and
[`pz_act_type()`](https://posit-dev.github.io/paparazzi/reference/pz_act_type.md)
do what a person using the app can do once the page is interactive. Some
behavior is out of that person’s reach:

- what the page does before its Shiny connection is ready
- a message box that the app keeps locked until the server answers
- a connection that a test needs to hold open
- a packet that a real server would never send
- an input that has no control on the page

For these, the test sets up the state through Shiny’s protocol instead.
That doesn’t replace the actions: once the state exists, the test goes
back to expectations about what the page shows.

An input with no control is the simplest case.
[`pz_set_shiny_input()`](https://posit-dev.github.io/paparazzi/reference/pz_set_shiny_input.md)
sets an input through its binding, so for a name that no control on the
page has bound, it fails with an error of class
`paparazzi_error_binding`:

``` r

page |> pz_set_shiny_input("probe", "hi")
#> Error in `pz_set_shiny_input()`:
#> ! Input "probe" in scope "document" has no bound Shiny input binding.
```

The page still has Shiny’s own JavaScript API. `Shiny.setInputValue()`
sends a value for any input name, bound or not.
[`pz_evaluate()`](https://posit-dev.github.io/paparazzi/reference/pz_evaluate.md)
runs that call in the page. It returns the value of the JavaScript
instead of the context, so we wrap it in
[`invisible()`](https://rdrr.io/r/base/invisible.html) and start a new
chain to check the result. The server’s side is what
[`pz_expect_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_shiny_value.md)
reads:

``` r

invisible(pz_evaluate(page, "Shiny.setInputValue('probe', 'hi')"))

page |> pz_expect_shiny_value("hi", input = "probe")
```

Instrumenting the page before the app starts needs one more tool. The
Shiny client opens its WebSocket while the page loads, so a script added
after
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
returns runs too late.
[`pz_chromote()`](https://posit-dev.github.io/paparazzi/reference/pz_chromote.md)
gives you the page’s Chrome session, and Chrome can register a script to
run in every new document before the page’s own scripts. We use that to
hold the server’s messages in the browser until the test lets them
through.

Our example is an app with a Send button that starts out disabled. The
server enables it when it first answers:

``` r

# In the app
ui <- fluidPage(
  textInput("message", "Message"),
  actionButton("send", "Send", disabled = TRUE)
)

server <- function(input, output, session) {
  updateActionButton(session, "send", disabled = FALSE)
}
```

By the time
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
returns, the button is already enabled. To see it locked, the test has
to stop the enabling message from reaching the page, then let it
through:

``` r

hold_server_messages <- "
(() => {
  const queue = [];
  window.__hold = {
    held: true,
    release() {
      this.held = false;
      queue.splice(0).forEach((deliver) => deliver());
    }
  };
  window.WebSocket = class extends WebSocket {
    set onmessage(handler) {
      super.onmessage = (event) =>
        window.__hold.held ? queue.push(() => handler(event)) : handler(event);
    }
  };
})()
"

test_that("Send stays locked until the server's first message arrives", {
  app <- pz_serve_shiny(test_path("apps/chat"))
  withr::defer(app$stop())

  # [1] Install the hold before the app's page exists
  page <- pz_local_page("about:blank")
  pz_chromote(page)$Page$addScriptToEvaluateOnNewDocument(
    source = hold_server_messages
  )

  # [2] Load the app and check the locked state
  page |>
    pz_nav_goto(app$url, wait = "load") |>
    pz_expect_enabled(target = "#send", not = TRUE)

  # [3] Release the messages and check the unlocked state
  invisible(pz_evaluate(page, "window.__hold.release()"))
  page |>
    pz_wait_for_shiny_idle() |>
    pz_expect_enabled(target = "#send")
})
```

1.  **Install the hold before the app’s page exists.** The test opens a
    blank page, which owns no app, and asks Chrome to run
    `hold_server_messages` in every document the page loads from then
    on. The script replaces `WebSocket` with a subclass that queues each
    message the client’s `onmessage` handler would receive until
    `window.__hold.release()` runs.
2.  **Load the app and check the locked state.**
    [`pz_nav_goto()`](https://posit-dev.github.io/paparazzi/reference/pz_nav_goto.md)
    with `wait = "load"` returns when the document has loaded, without
    waiting for Shiny to go idle. The server’s message is waiting in the
    queue, so Send is still disabled.
3.  **Release the messages and check the unlocked state.** Releasing
    delivers the queue in order.
    [`pz_wait_for_shiny_idle()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_shiny_idle.md)
    lets the page settle, and the expectation checks the result a person
    using the app would see: an enabled button.

Because
[`pz_local_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
opened the blank page, closing it doesn’t stop the app, so the test
stops the app itself with `withr::defer(app$stop())`.

The hold relies on the Shiny client assigning `onmessage` on its
WebSocket, which is how the client works today. If a later version of
Shiny changes that, update the hold; the rest of the test stays the
same. A held connection or a malformed message delivered to the app
works the same way: a script that runs before the document sets up the
state, written against the Shiny client you test. Keep the script to
that setup, and write the expectations in terms of what the page shows.

## Check a JavaScript condition

[`pz_expect_js()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_js.md)
and
[`pz_wait_for_js()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_js.md)
both run JavaScript you write, but they take different JavaScript, which
makes them easy to mix up.

[`pz_expect_js()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_js.md)
is an expectation about elements. Its `expr` is a function that receives
one element, and `target` says which elements. The expectation needs at
least one match, and the function must be true for every match. It
retries until the function holds or the timeout runs out, and
`not = TRUE` inverts the check. Here every task in the list carries one
of the three priorities:

``` r

page |>
  pz_expect_js(
    "el => ['low', 'normal', 'high'].includes(el.dataset.priority)",
    target = ".task"
  )
```

[`pz_wait_for_js()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_js.md)
is a wait on the page. Its `expr` is an expression, not a function. The
expression has no `el` and no `target`, so it can look at anything on
the page. paparazzi evaluates it again and again until the result is
truthy, and it awaits a promise that the expression returns, so a
condition can be asynchronous. When the timeout runs out first, it
throws an error. Here we wait until the list shows at least two tasks:

``` r

page |>
  pz_wait_for_js("document.querySelectorAll('.task').length >= 2")
```

Passing each function the other’s kind of JavaScript fails in different
ways.
[`pz_expect_js()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_js.md)
with a bare expression has nothing to call, so it fails with a
JavaScript error (`predicate is not a function`).
[`pz_wait_for_js()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_js.md)
with a function raises no error at all. A function is truthy, so the
wait passes at its first poll and never calls the function:

``` r

# Passes at once, without checking any priority
page |> pz_wait_for_js("el => el.dataset.priority === 'nope'")
```

For the same reason, the function that
[`pz_expect_js()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_js.md)
calls must be synchronous. An `async` function returns a promise, which
is also truthy, so the expectation passes whatever the promise would
have resolved to. Put a condition that needs `await` in
[`pz_wait_for_js()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_js.md).

Reach for
[`pz_expect_js()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_js.md)
when the check is a property of selected elements that the built-in
expectations don’t cover, and for
[`pz_wait_for_js()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_js.md)
when you’re waiting on a condition that belongs to the page as a whole.
To wait on a value in the Shiny server rather than on the page, use
[`pz_expect_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_shiny_value.md).

## Record a demo

You record a Shiny app the same way as any other page. Here, we’ll stage
the page so the cursor glides in from the left and each step pauses for
0.4 seconds, then wrap the steps in
[`pz_record()`](https://posit-dev.github.io/paparazzi/reference/pz_record.md).
We assign the staged page back to `page` so that the staged settings
also apply to the steps inside
[`pz_record()`](https://posit-dev.github.io/paparazzi/reference/pz_record.md):

``` r

page <- page |> pz_stage(enter = "left", pause = 0.4)

page |>
  pz_record(
    code = {
      page |>
        pz_act_type("Water the plants", target = "#title") |>
        pz_act_click("#add") |>
        pz_expect_text("5 tasks", target = "#summary") |>
        pz_cursor_leave()
    },
    format = "gif",
    scale = 0.6
  )
```

![A cursor glides to the title input, types Water the plants, and clicks
Add. The task count changes from 4 to 5 and the new task appears at the
end of the list.](shiny_files/figure-html/unnamed-chunk-19-1.gif)

The video shows the new task at the end of the list because
[`pz_expect_text()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_text.md)
waits for the server to add it before the recording ends.
