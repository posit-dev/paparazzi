# Shiny

This reference covers Shiny apps: starting the app process, waiting for
reactive work, setting bound inputs and checking what the user sees. The
examples run in order and need the shiny package.

## Open the app

Give `pz_open()` a Shiny app directory or app file. It starts the app in a
separate R process, opens it and waits until Shiny is ready. The page owns
that process, so `pz_close()` stops both.

```r
library(paparazzi)
page <- pz_open(pz_example("tasks-app"), width = 720, height = 640)
page |>
  pz_expect_text("2 tasks", target = "#summary") |>
  pz_expect_count(2, target = ".task")
```

"Ready" means the Shiny connection is open and the page isn't `shiny-busy`,
both holding for at least 200 milliseconds. An output suspended on a hidden
tab stays `.recalculating` until the tab shows and doesn't block readiness.
App paths and Shiny handles wait for this automatically; for an app that's
already running, use `pz_open(url, wait = "shiny")`. This wait does not prove
that initial rendering has finished; expect the content you need.

The app process inherits environment variables but none of your R session's
objects. Load what the app needs in its own code, and pass configuration
with `envvars` or `shiny_options`, which both `pz_open()` and
`pz_serve_shiny()` accept.

## Expect the result of reactive work

A click can start output work that finishes after the action returns.
Expect the visible result so the next step waits for it. This app delays
rendering the list on purpose, and the expectation absorbs the delay.

```r
page |>
  pz_set_value("Buy milk", target = "#title") |>
  pz_act_click("#add") |>
  pz_expect_text("3 tasks", target = "#summary") |>
  pz_expect_visible(pz_loc(".task", match = "Buy milk"))
```

`pz_wait_for_shiny_idle()` observes Shiny's connection and busy signal,
not just page loading. It does not acknowledge a particular input update
or wait for a particular output. Expect new content before reading or
capturing the result.

```r
page |>
  pz_set_value("Renew library card", target = "#title") |>
  pz_act_click("#add") |>
  pz_wait_for_shiny_idle() |>
  pz_expect_text("4 tasks", target = "#summary")
pz_get_text(page, target = "#summary")
```

An output can also stay busy past the flush: an `ExtendedTask` or
`req(cancelOutput = "progress")` keeps its output `.recalculating` until the
result arrives, while the app is otherwise idle. For a long-running output
whose progress state you can observe — a plot with no text to expect is the
common case — confirm the class is present, then wait for it to clear.

```r
page |>
  pz_expect_class("recalculating", target = "#plot") |>
  pz_expect_class("recalculating", target = "#plot", not = TRUE)
```

This waits for an observable recalculation to finish, not for every update
triggered by an action. A fast output can finish before you observe the
class, making the first expectation time out. An idle wait alone does not
prove that invalidation reached the output either. When you know the
expected new output, expect its content instead; that states what the
script relies on, and its failure says what was missing.

## Choose user actions or direct setters

`pz_act_type()` and `pz_act_click()` go through the page the way a user does,
which is what a recording should show. `pz_set_value()` sets a standard form
control and fires its input and change events, which is faster for setup.
For widgets such as selectize inputs and sliders, `pz_set_shiny_input()` goes
through the Shiny input binding, so the widget and the server agree.

```r
page |>
  pz_set_shiny_input("priority", "high") |>
  pz_set_value("Water the plants", target = "#title") |>
  pz_act_click("#add") |>
  pz_expect_text("5 tasks", target = "#summary")

plants <- pz_loc(".task", match = "Water the plants")
stopifnot(identical(pz_get_attr(page, "data-priority", target = plants), "high"))
```

`pz_set_shiny_input(ctx, id, value)` takes the input's full DOM ID, including
any module prefix (`"editor-priority"`), not a CSS selector. It looks inside
the current scope, the scope element included. Values follow the binding's
`setValue()`: date ranges take a pair of ISO date strings, as do date
sliders.

Click buttons with `pz_act_click()` and fill file inputs with
`pz_set_files()`.

## Set several inputs at once

Each `pz_set_shiny_input()` waits for Shiny to go idle. To set several inputs
before one result, pass `wait = FALSE` and end with an idle wait or an
expectation.

```r
page |>
  pz_set_shiny_input("title", "Check smoke alarms", wait = FALSE) |>
  pz_set_shiny_input("priority", "normal", wait = FALSE) |>
  pz_wait_for_shiny_idle() |>
  pz_act_click("#add") |>
  pz_expect_text("6 tasks", target = "#summary")
```

## Refind scopes around outputs

Shiny replaces output elements when it re-renders them, and a scope pins the
element it found. Keep a `pz_loc()` spec for the output, expect the new
content, then find it again (see Locators and scopes).

```r
smoke <- pz_loc(".task", match = "Check smoke alarms")
page |> pz_expect_visible(smoke)
row <- pz_find(page, smoke)
pz_get_text(row)
pz_close(page)
```

See Locators and scopes for immutable contexts and scope transitions.

## Share one app across pages

`pz_serve_shiny()` starts the app once for several pages. Each page opened
from the handle gets its own Shiny session, and closing the pages leaves the
app running. The handle owns the process and has `$stop()`, `$logs()`,
`$is_running()`, `$url` and `$port`.

```r
compare_layouts <- function() {
  app <- pz_serve_shiny(
    pz_example("tasks-app"),
    shiny_options = list(test.mode = TRUE),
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
returns the app's stdout and stderr, during or after the run.
`shiny_options` is passed to `shiny::runApp()` (paparazzi sets the path, host
and port), and `envvars` is a named character vector for the app process.

## Test what the user sees

`pz_local_page()` starts the app and closes it when the test ends. Open a
fresh page in each test so tests don't share task state.

```r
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

`pz_open(timeout = )` sets the page's default timeout, which every later
wait and expectation inherits; pass a per-call `timeout` only to override
it for one step.

When tests share one app handle, call `pz_local_page(app)` in each test and
stop the handle in the suite's teardown. paparazzi tests the rendered page
through the browser; shinytest2 suits tests built on snapshots of Shiny input
and output values.

## Test development package code

Browser tests for a package often exercise an app that uses the package under
development. Calling `pkgload::load_all()` in the test process is not enough:
paparazzi starts a fresh R process for the app, with its own loaded packages
and library paths. Give the app the development package root and let the app
load it before any app code uses the package.

Use an environment variable to pass the root. In a single-file app, put this
bootstrap at the top of `app.R`; for an app with `global.R` or `R/` helpers
that use the package, put it at the start of `global.R` instead:

```r
# In the app, before library(mypackage) or other package-dependent code.
if (nzchar(Sys.getenv("MYPACKAGE_DEV_ROOT"))) {
  pkgload::load_all(
    Sys.getenv("MYPACKAGE_DEV_ROOT"),
    export_all = FALSE,
    export_imports = TRUE,
    attach_testthat = FALSE
  )
}
library(mypackage)
```

The three `load_all()` settings make development loading behave like
`library(mypackage)`: exported functions and normal imports are visible, while
internal objects and testthat helpers are not attached. Install `pkgload` in
the environment running the tests; the calling package, not paparazzi, owns
that test dependency.

Set the environment variable in the test. `testthat::test_path("../..")`
locates the package root from `tests/testthat/`. During R CMD check, leave the
variable empty so the app intentionally uses the installed package built by
the check:

```r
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

`normalizePath()` makes the root absolute, so it remains valid when Shiny
changes the working directory to source the app. The same `envvars` argument
works with `pz_open()` and `pz_serve_shiny()`. A package with several test apps
can put the bootstrap in a shared helper.
If the app directory is the package root, add `R/_disable_autoload.r` so Shiny
does not source the package's `R/` files again as app helpers; `load_all()`
already loaded them.

## Turn a tested script into a demo

The same actions and expectations make a recording: assign a staged page
(`page <- page |> pz_stage(...)`), then run the steps inside `pz_record()`.
Staged cursor motion and typing only
animate while recording, so the test still runs at full speed. Use direct
setters for setup the viewer doesn't need to see, and user actions for the
steps they should watch.

The wait after a click is part of that choice: hold on the result, or keep
interacting while the app is busy.

```r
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

The Recording and staging reference explains why the wait stays an explicit
step.
