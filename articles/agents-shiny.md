# Agent guide: Shiny

This reference covers Shiny apps: starting the app process, waiting for
reactive work, setting bound inputs and checking what the user sees. The
examples run in order and need the shiny package.

## Open the app

Give
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
a Shiny app directory or app file. It starts the app in a separate R
process, opens it and waits until Shiny is ready. The page owns that
process, so
[`pz_close()`](https://posit-dev.github.io/paparazzi/reference/pz_close.md)
stops both.

``` r

library(paparazzi)
page <- pz_open(pz_example("tasks-app"), width = 720, height = 640)
page |>
  pz_expect_text("2 tasks", target = "#summary") |>
  pz_expect_count(2, target = ".task")
```

“Ready” means the Shiny connection is open and the page isn’t
`shiny-busy`, both holding for at least 200 milliseconds. An output
suspended on a hidden tab stays `.recalculating` until the tab shows and
doesn’t block readiness. App paths and Shiny handles wait for this
automatically; for an app that’s already running, use
`pz_open(url, wait = "shiny")`. This wait does not prove that initial
rendering has finished; expect the content you need.

The app process inherits environment variables but none of your R
session’s objects. Load what the app needs in its own code, and pass
configuration with `envvars` or `shiny_options`, which both
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
and
[`pz_serve_shiny()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_shiny.md)
accept.

## Expect the result of reactive work

A click can start output work that finishes after the action returns.
Expect the visible result so the next step waits for it. This app delays
rendering the list on purpose, and the expectation absorbs the delay.

``` r

page |>
  pz_set_value("Buy milk", target = "#title") |>
  pz_act_click("#add") |>
  pz_expect_text("3 tasks", target = "#summary") |>
  pz_expect_visible(pz_loc(".task", match = "Buy milk"))
```

[`pz_wait_for_shiny_idle()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_shiny_idle.md)
observes Shiny’s connection and busy signal, not just page loading. It
does not acknowledge a particular input update or wait for a particular
output. Expect new content before reading or capturing the result.

``` r

page |>
  pz_set_value("Renew library card", target = "#title") |>
  pz_act_click("#add") |>
  pz_wait_for_shiny_idle() |>
  pz_expect_text("4 tasks", target = "#summary")
pz_get_text(page, target = "#summary")
```

An output can also stay busy past the flush: an `ExtendedTask` or
`req(cancelOutput = "progress")` keeps its output `.recalculating` until
the result arrives, while the app is otherwise idle. For a long-running
output whose progress state you can observe — a plot with no text to
expect is the common case — confirm the class is present, then wait for
it to clear.

``` r

page |>
  pz_expect_class("recalculating", target = "#plot") |>
  pz_expect_class("recalculating", target = "#plot", not = TRUE)
```

This waits for an observable recalculation to finish, not for every
update triggered by an action. A fast output can finish before you
observe the class, making the first expectation time out. An idle wait
alone does not prove that invalidation reached the output either. When
you know the expected new output, expect its content instead; that
states what the script relies on, and its failure says what was missing.

## Choose user actions or direct setters

[`pz_act_type()`](https://posit-dev.github.io/paparazzi/reference/pz_act_type.md)
and
[`pz_act_click()`](https://posit-dev.github.io/paparazzi/reference/pz_act_click.md)
go through the page the way a user does, which is what a recording
should show.
[`pz_set_value()`](https://posit-dev.github.io/paparazzi/reference/pz_set_value.md)
sets a standard form control and fires its input and change events,
which is faster for setup. For widgets such as selectize inputs and
sliders,
[`pz_set_shiny_input()`](https://posit-dev.github.io/paparazzi/reference/pz_set_shiny_input.md)
goes through the Shiny input binding, so the widget and the server
agree.

``` r

page |>
  pz_set_shiny_input("priority", "high") |>
  pz_set_value("Water the plants", target = "#title") |>
  pz_act_click("#add") |>
  pz_expect_text("5 tasks", target = "#summary")

plants <- pz_loc(".task", match = "Water the plants")
stopifnot(identical(pz_get_attr(page, "data-priority", target = plants), "high"))
```

`pz_set_shiny_input(ctx, id, value)` takes the input’s full DOM ID,
including any module prefix (`"editor-priority"`), not a CSS selector.
It looks inside the current scope, the scope element included. Values
follow the binding’s `setValue()`: date ranges take a pair of ISO date
strings, as do date sliders.

Click buttons with
[`pz_act_click()`](https://posit-dev.github.io/paparazzi/reference/pz_act_click.md)
and fill file inputs with
[`pz_set_files()`](https://posit-dev.github.io/paparazzi/reference/pz_set_files.md).

## Set several inputs at once

Each
[`pz_set_shiny_input()`](https://posit-dev.github.io/paparazzi/reference/pz_set_shiny_input.md)
waits for Shiny to go idle. To set several inputs before one result,
pass `wait = FALSE` and end with an idle wait or an expectation.

``` r

page |>
  pz_set_shiny_input("title", "Check smoke alarms", wait = FALSE) |>
  pz_set_shiny_input("priority", "normal", wait = FALSE) |>
  pz_wait_for_shiny_idle() |>
  pz_act_click("#add") |>
  pz_expect_text("6 tasks", target = "#summary")
```

## Read and expect Shiny values

Some results live in the server rather than the page: a reactive
calculation, or a count of the requests the app has handled. Shiny makes
three kinds of test values available to tests, and
[`pz_get_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_get_shiny_value.md)
reads one of them from the page’s session. Name exactly one of
`input =`, `output =`, or `export =` per call.

``` r

pz_get_shiny_value(page, input = "title")
```

Inputs and outputs need no setup in the app. The `input` value is what
`input$title` holds in the server, and the `output` value is what the
render function last sent to the browser. A render function that failed
doesn’t error the read: Shiny describes the error as the value.

The `export` kind reads an **app-defined test value**, registered by the
app with `session$exportTestValues()`. This is how a test observes
server state the page never shows, such as how many times an app called
its model provider:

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

An export doesn’t need to appear on the page, but paparazzi can’t read a
value the app doesn’t register. Shiny evaluates the exported expression
in the live session on every read, so keep exported expressions free of
side effects; an expectation that polls a counter re-runs it each time.

Names are passed to Shiny unchanged, so a value inside a module carries
its module prefix: `"editor-priority"` for an input or output, and
`"editor-provider_calls"` for an export registered from the session of
`moduleServer("editor", ...)`. Nested modules concatenate their
prefixes. A name that isn’t present is an error naming the kind and
name: an input before the browser has sent its first value, an output
before its first render, or an export before the app registers it. A
registered value of `NULL` is present and comes back as `NULL`.

To wait for a value instead of reading once, expect it. The expectation
retries until the value matches or the timeout elapses, and it retries
an absent name too, so it can wait for an export the app registers late.
Its failure names the value and shows the last one read.

``` r

page |>
  pz_set_shiny_input("title", "Call the bank") |>
  pz_expect_shiny_value("Call the bank", input = "title")
```

The default comparison is
[`all.equal()`](https://rdrr.io/r/base/all.equal.html), which tolerates
small numeric differences and accepts `2` for the integer `2L`. To
compare another way, pass `compare`, a function of the read value and
the expected value (`compare(actual, expected)`): `identical` for an
exact, typed match, or
[`waldo::compare()`](https://waldo.r-lib.org/reference/compare.html) to
have structured values’ differences described in the failure message.

A function you write returns one `TRUE` or `FALSE`, or a character
vector of differences where an empty vector means equal. The differences
appear in the failure message, while a bare `FALSE` leaves only
“compare() returned FALSE”. Wrap a vectorised test such as
[`grepl()`](https://rdrr.io/r/base/grep.html) in
[`all()`](https://rdrr.io/r/base/all.html). Any other return value, or
an error, fails at once without retrying.

``` r

page |>
  pz_expect_shiny_value("6 tasks", output = "summary", compare = identical)

matches <- function(actual, expected) {
  if (grepl(expected, actual)) {
    return(character())
  }
  paste0("\"", actual, "\" doesn't match /", expected, "/")
}
page |>
  pz_expect_shiny_value("^[0-9]+ tasks$", output = "summary", compare = matches)
```

## Poll or check once

An expectation passes at the first read that matches. Poll when a value
is on its way, such as a render that lands or an export registered late,
and poll for the positive condition you expect (`"6 tasks"`), not for
the old value to go away.

Passing once doesn’t show that a value has stopped changing. An
expectation for a counter of `1` can pass on the way to `2`, so it can’t
prove the app made exactly one call. For an exact count, wait for
something that happens after the last change, preferably content on the
page, then read once and compare with testthat.
[`pz_wait_for_shiny_idle()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_shiny_idle.md)
also works, but idle only means Shiny’s busy signal has cleared.
`timeout = 0` is the one-shot form of the expectation, and keeps
paparazzi’s failure message.

Suppose each click on `#ask` makes two provider calls, one after the
other. Wait for the second reply, then read the count once:

``` r

page |>
  pz_act_click("#ask") |>
  pz_expect_count(2, target = ".reply")

testthat::expect_identical(
  pz_get_shiny_value(page, export = "provider_calls"),
  2L
)
# or: pz_expect_shiny_value(page, 2L, export = "provider_calls", timeout = 0)
```

`value = NULL` matches an export the app registered as `NULL`. An absent
name never matches, not even `NULL`.

`not = TRUE` requires the name to be present and negates only the
comparison. It passes at the first present value that differs, possibly
one on its way to the value you want, and it can’t wait for a name to be
absent. To check that a name isn’t there, settle the app and expect the
read to fail:

``` r

testthat::expect_error(
  pz_get_shiny_value(page, export = "retry_count"),
  "not present"
)
```

Reading relies on Shiny’s test mode. Apps paparazzi launches run with
`test.mode = TRUE` unless `shiny_options` sets `test.mode` itself. For
an app you started yourself, run it with
`shiny::runApp(test.mode = TRUE)`. Test mode exposes server state and
re-evaluates exports on each read, so it suits test apps rather than
production ones.

Every read resolves the page’s current session again. Navigating within
the session keeps its values; a reload or a navigation that starts a new
session reads that new session, where a name is absent until the app
registers or sends it again. If you reload without waiting, call
[`pz_wait_for_shiny_idle()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_shiny_idle.md)
before reading. Neither an idle wait nor a value read confirms that the
app has written anything to disk or to any other store outside the
session.

## Refind scopes around outputs

Shiny replaces output elements when it re-renders them, and a scope pins
the element it found. Keep a
[`pz_loc()`](https://posit-dev.github.io/paparazzi/reference/pz_loc.md)
spec for the output, expect the new content, then find it again (see
Locators and scopes).

``` r

smoke <- pz_loc(".task", match = "Check smoke alarms")
page |> pz_expect_visible(smoke)
row <- pz_find(page, smoke)
pz_get_text(row)
pz_close(page)
```

See Locators and scopes for immutable contexts and scope transitions.

## Share one app across pages

[`pz_serve_shiny()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_shiny.md)
starts the app once for several pages. Each page opened from the handle
gets its own Shiny session, and closing the pages leaves the app
running. The handle owns the process and has `$stop()`, `$logs()`,
`$is_running()`, `$url` and `$port`.

``` r

compare_layouts <- function() {
  app <- pz_serve_shiny(
    pz_example("tasks-app"),
    envvars = c(PAPARAZZI_DEMO = "true"),
    timeout = 20
  )
  withr::defer(app$stop())
  pz_with_page(app, function(desktop) {
    desktop |> pz_expect_text("2 tasks", target = "#summary")
    pz_with_page(app, function(phone) {
      phone |> pz_expect_text("2 tasks", target = "#summary")
      phone |> pz_screenshot(tempfile(fileext = ".png"))
    }, width = 390, height = 844, mobile = TRUE)
  }, width = 1024, height = 768)
  head(app$logs())
}
compare_layouts()
```

Call `withr::defer(app$stop())` right after starting the app. `$logs()`
returns the app’s stdout and stderr, during or after the run.
`shiny_options` is passed to
[`shiny::runApp()`](https://rdrr.io/pkg/shiny/man/runApp.html)
(paparazzi sets the path, host and port), and `envvars` is a named
character vector for the app process.

Pages opened from the same handle share the server but not a browser: a
browser context groups them as one user instead. Open the pages with
`pz_open(app, browser_context = browser_context)` from one context and
they share cookies, Web Storage and the rest of the browser-side state,
the way tabs of one person do; open a second user’s pages in their own
context and the two groups share nothing.

``` r

pz_with_browser_context(function(other_user) {
  pz_with_page(app, browser_context = other_user, function(page) {
    page |> pz_expect_text("2 tasks", target = "#summary")
  }, width = 1024, height = 768)
})
```

Both blocks close what they opened, on error too: the page closes when
[`pz_with_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
exits and the context when
[`pz_with_browser_context()`](https://posit-dev.github.io/paparazzi/reference/pz_browser_context.md)
does. A browser context isolates browser-side state only — the app’s R
process, its server state and its port are shared, and each page still
gets its own Shiny session.

## Test what the user sees

[`pz_local_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
starts the app and closes it when the test ends, and
[`pz_local_browser_context()`](https://posit-dev.github.io/paparazzi/reference/pz_browser_context.md)
closes the test’s browser context the same way. Open the test’s page in
a fresh context so each test starts from a clean origin. The app’s
client-side JavaScript runs on load, before your first expectation: Web
Storage a previous test left behind, a cookie set on the same origin, or
a service worker can all act before your test gets control. Tests that
open the same app at the same origin, through a shared handle or the
same URL, share that state, so one test’s browser-side state can fail
the next. A fresh context opens the app on a clean origin. It isolates
browser-side state only: the app’s server state and R process are not
isolated, and each page still gets its own Shiny session.

``` r

testthat::test_that("the app starts fresh for a new visitor", {
  browser_context <- pz_local_browser_context()
  page <- pz_local_page(
    pz_example("tasks-app"),
    browser_context = browser_context,
    timeout = 20
  )
  page |> pz_expect_text("2 tasks", target = "#summary")
})
```

``` r

testthat::test_that("a high-priority task is shown in the list", {
  page <- pz_local_page(pz_example("tasks-app"), timeout = 20)
  page |>
    pz_set_shiny_input("priority", "high") |>
    pz_act_type("Book dentist", target = "#title") |>
    pz_act_click("#add") |>
    pz_expect_text("3 tasks", target = "#summary") |>
    pz_expect_visible(pz_loc(".task[data-priority='high']", match = "Book dentist"))
})
```

A page opened from an app path owns its app. Reach the handle as
`page$app`; `page$app$logs()` returns the app’s stdout and stderr, which
helps when a test fails for a reason the page doesn’t show.

`pz_open(timeout = )` sets the page’s default timeout, which every later
wait and expectation inherits; pass a per-call `timeout` only to
override it for one step.

When tests share one app handle, call `pz_local_page(app)` in each test
and stop the handle in the suite’s teardown. paparazzi tests the
rendered page through the browser and reads Shiny values directly;
shinytest2 suits tests built on snapshots of Shiny input and output
values.

## Test development package code

Browser tests for a package often exercise an app that uses the package
under development. Calling
[`pkgload::load_all()`](https://pkgload.r-lib.org/reference/load_all.html)
in the test process is not enough: paparazzi starts a fresh R process
for the app, with its own loaded packages and library paths. Give the
app the development package root and let the app load it before any app
code uses the package.

Use an environment variable to pass the root. In a single-file app, put
this bootstrap at the top of `app.R`; for an app with `global.R` or `R/`
helpers that use the package, put it at the start of `global.R` instead:

``` r

# In the app, before library(mypackage) or other package-dependent code.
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
imports are not attached as app globals. Install `pkgload` in the
environment running the tests; the calling package, not paparazzi, owns
that test dependency.

Set the environment variable in the test. `testthat::test_path("../..")`
locates the package root from `tests/testthat/`. During R CMD check,
leave the variable empty so the app intentionally uses the installed
package built by the check:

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

[`normalizePath()`](https://rdrr.io/r/base/normalizePath.html) makes the
root absolute, so it remains valid when Shiny changes the working
directory to source the app. The same `envvars` argument works with
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
and
[`pz_serve_shiny()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_shiny.md).
A package with several test apps can put the bootstrap in a shared
helper. If the app directory is the package root, add
`R/_disable_autoload.r` so Shiny does not source the package’s `R/`
files again as app helpers; `load_all()` already loaded them.

## Instrument the protocol when a user can’t

`pz_act_*()` actions model what a user can do once the page is
interactive. Some behavior is out of a user’s reach: startup before the
Shiny connection is ready, a message box the app locks until the server
answers, a connection a test holds open, a message a real server would
never send, or an input with no control. For these, set up the state
through the protocol, then go back to expectations about what the page
shows. Keep the instrumentation to the setup; it doesn’t replace user
actions.

An input with no bound control is the simplest case.
[`pz_set_shiny_input()`](https://posit-dev.github.io/paparazzi/reference/pz_set_shiny_input.md)
sets inputs through their bindings, so an unbound name fails with an
error of class `paparazzi_error_binding`. Send the value with Shiny’s
own JavaScript API through
[`pz_evaluate()`](https://posit-dev.github.io/paparazzi/reference/pz_evaluate.md),
which returns the JavaScript’s value instead of the context, so wrap it
in [`invisible()`](https://rdrr.io/r/base/invisible.html) and start a
new chain. Check what the server received with
[`pz_expect_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_shiny_value.md):

``` r

invisible(pz_evaluate(page, "Shiny.setInputValue('probe', 'hi')"))
page |> pz_expect_shiny_value("hi", input = "probe")
```

Startup needs a script that runs before the page’s own scripts, because
the Shiny client opens its WebSocket while the page loads.
`pz_chromote(page)` returns the page’s Chrome session, and
`Page$addScriptToEvaluateOnNewDocument()` registers such a script. Open
a blank page, register the script, then navigate to the app with
`pz_nav_goto(app$url, wait = "load")`, which doesn’t wait for Shiny to
go idle.

This recipe holds the server’s messages in the browser, so a Send button
that the app’s first server message enables stays locked until the test
releases them. The app is generic:
`actionButton("send", "Send", disabled = TRUE)` in the UI and
`updateActionButton(session, "send", disabled = FALSE)` in the server.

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

testthat::test_that("Send stays locked until the server's first message arrives", {
  app <- pz_serve_shiny(testthat::test_path("apps/chat"))
  withr::defer(app$stop())

  page <- pz_local_page("about:blank")
  pz_chromote(page)$Page$addScriptToEvaluateOnNewDocument(
    source = hold_server_messages
  )

  page |>
    pz_nav_goto(app$url, wait = "load") |>
    pz_expect_enabled(target = "#send", not = TRUE)

  invisible(pz_evaluate(page, "window.__hold.release()"))
  page |>
    pz_wait_for_shiny_idle() |>
    pz_expect_enabled(target = "#send")
})
```

Without the hold,
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
returns after the first message and Send is already enabled. A page
opened from a blank page owns no app, so the test stops the app itself.

The hold relies on the Shiny client assigning `socket.onmessage`; if a
Shiny version changes that, update the script. A held connection or a
malformed message works the same way: a pre-document script sets up the
state, written against the Shiny client you test.

## Choose the JavaScript condition

[`pz_expect_js()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_js.md)
and
[`pz_wait_for_js()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_js.md)
take different JavaScript. Don’t swap them.

`pz_expect_js(ctx, expr, target)` is an expectation about elements.
`expr` is a function that receives one element. It needs at least one
match, the function must be truthy for every match, it retries until the
timeout, and `not = TRUE` inverts it. `pz_wait_for_js(ctx, expr)` is a
wait on the page. `expr` is an expression with no `el` and no `target`;
paparazzi polls it until it’s truthy, awaits a returned promise, and
throws if the timeout elapses first.

``` r

# Element predicate: a function of el, true for every .task
page |>
  pz_expect_js(
    "el => ['low', 'normal', 'high'].includes(el.dataset.priority)",
    target = ".task"
  )

# Page-level expression: no function, no el
page |>
  pz_wait_for_js("document.querySelectorAll('.task').length >= 2")
```

The mix-ups fail differently.
[`pz_expect_js()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_js.md)
with a bare expression has nothing to call and fails with a JavaScript
error.
[`pz_wait_for_js()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_js.md)
with a function raises no error: a function is truthy, so the wait
passes at its first poll without calling it. An `async` function given
to
[`pz_expect_js()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_js.md)
also passes whatever it resolves to, because the promise is truthy; put
a condition that needs `await` in
[`pz_wait_for_js()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_js.md).
To wait on a value in the Shiny server, use
[`pz_expect_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_shiny_value.md).

## Turn a tested script into a demo

The same actions and expectations make a recording: assign a staged page
(`page <- page |> pz_stage(...)`), then run the steps inside
[`pz_record()`](https://posit-dev.github.io/paparazzi/reference/pz_record.md).
Staged cursor motion and typing only animate while recording, so the
test still runs at full speed. Use direct setters for setup the viewer
doesn’t need to see, and user actions for the steps they should watch.

The wait after a click is part of that choice: hold on the result, or
keep interacting while the app is busy.

``` r

# Wait for the result before moving on
page |>
  pz_act_click("#add") |>
  pz_wait_for_shiny_idle() |>
  pz_record_hold(1.5)

# Interact while work is in flight
page |>
  pz_act_click("#add") |>
  pz_set_shiny_input("priority", "high", wait = FALSE) |>
  pz_expect_text("3 tasks", target = "#summary")
```

The Recording and staging reference explains why the wait stays an
explicit step.
