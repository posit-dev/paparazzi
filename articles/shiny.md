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
small numeric differences. To compare them another way, pass a function
as `compare`. paparazzi calls it with the value it read and the value
you expect. [`identical()`](https://rdrr.io/r/base/identical.html)
requires an exact match, and
[`waldo::compare()`](https://waldo.r-lib.org/reference/compare.html)
describes the differences between structured values in the failure
message. With `not = TRUE`, the expectation passes when the values don’t
match, but the name must still be present.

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
#> <paparazzi app> http://127.0.0.1:5048/ -- running (pid 13000)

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
returns what the app printed, which helps when an app fails to start or
errors partway through:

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
  page <- pz_local_page(pz_example("tasks-app"))

  page |>
    pz_set_value("Buy milk", target = "#title") |>
    pz_act_click("#add") |>
    pz_expect_text("3 tasks", target = "#summary")
})
```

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
end of the list.](shiny_files/figure-html/unnamed-chunk-11-1.gif)

The video shows the new task at the end of the list because
[`pz_expect_text()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_text.md)
waits for the server to add it before the recording ends.
