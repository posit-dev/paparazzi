# Agent guide: Pages and serving

This reference covers what to open, how to serve local files, device
settings, navigation, cleanup and browser-state isolation. The examples
run in order and write files under R’s temporary directory.

## Choose what to open

`pz_open(x)` returns the root page, which starts a `|>` chain. When `x`
is a path that needs a server, the page starts one and owns it, so
closing the page stops the server too.

| Target | Opening behavior |
|----|----|
| HTTP URL | Navigate to an already running site |
| Shiny app directory or runnable app file | Start a background R app process |
| `.qmd`, `.Rmd`, or directory with `_quarto.yml` | Start Quarto preview |
| Other directory | Serve static files over HTTP |
| `.html` file | Serve the file over HTTP when httpuv is installed, as `file://` otherwise |
| Other existing file | Open the file directly |
| Serving handle | Open a browser page on the handle’s URL |
| ChromoteSession | Wrap the existing session without navigating |

Shiny detection runs before Quarto detection: a directory with `app.R`
or `server.R` is a Shiny app. For an app that’s already running, open
its URL with `wait = "shiny"`.

For a short task,
[`pz_with_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
opens the page, passes it to a function and closes it afterward, even if
the code errors. Put the checks inside the function.

``` r

library(paparazzi)

pz_with_page(pz_example("tasks"), function(page) {
  page |> pz_expect_text("Tasks", target = "h1")
}, width = 1000, height = 720)
```

## Serve static pages over HTTP

Local HTML benefits from HTTP whenever links, history or navigation
matter: relative links resolve as on a real site and the browser’s
back/forward cache works.
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
serves `.html` files itself when httpuv is installed, with the file’s
directory as the server root.

``` r

page <- pz_open(pz_example("tasks"), width = 1000, height = 720)
page |> pz_expect_url(pz_regex("http://127.0.0.1", fixed = TRUE))
```

[`pz_serve_static()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_static.md)
creates a handle you can share across pages. For an HTML file, pass
`root` to serve a wider directory while still navigating to the file,
such as a pkgdown or Quarto subpage referencing `../site_libs/`. The
file must live inside `root`, and `root` can’t be the filesystem root.
Pages opened from the same handle share the server but nothing else. You
own that server: close its pages, then call `server$stop()`, which is
safe to call twice.

## Set the viewport when opening

Device arguments to
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
are applied before the page loads, so the first render already sees
them. `scale` is the device pixel ratio, which sets the PNG’s pixel
size. Once you set `width`, `height` or `mobile`, the scale defaults to
2 unless you give one. A page you never size renders at the browser’s
own ratio, 1 in headless Chrome, and leaving `scale` unset always keeps
the current value.

``` r

phone <- pz_open(
  server,
  width = 390,
  height = 844,
  scale = 1,
  mobile = TRUE,
  color_scheme = "light"
)
phone |> pz_expect_visible(target = "#new_task")
pz_close(phone)
```

[`pz_device()`](https://posit-dev.github.io/paparazzi/reference/pz_device.md)
changes only the settings you pass. `zoom = 1` returns to normal zoom.
`zoom_method = "viewport"` shrinks the CSS viewport, so media queries
respond; `zoom_method = "css"` zooms the document and leaves media
queries alone. Set motion preferences before recording:
`reduced_motion = TRUE` suits stills.

``` r

page |>
  pz_device(
    color_scheme = "light",
    reduced_motion = TRUE,
    locale = "en-US",
    timezone = "UTC",
    zoom = 1
  ) |>
  pz_expect_visible(target = ".task-list")
```

The device dots are dynamic, so a capture script can keep its profiles
in lists: splice one into
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
with `!!!` and derive variants with
[`modifyList()`](https://rdrr.io/r/utils/modifyList.html).

``` r

still <- list(
  width = 1000,
  height = 720,
  color_scheme = "light",
  reduced_motion = TRUE
)
tall <- modifyList(still, list(height = 1200))

still_page <- pz_open(pz_example("tasks"), !!!still)
still_page |> pz_expect_visible(target = ".task-list")
pz_close(still_page)
```

## Navigate, then refind scopes

Navigation functions return the root context and release pinned scopes.
Keep your
[`pz_loc()`](https://posit-dev.github.io/paparazzi/reference/pz_loc.md)
specs and call
[`pz_find()`](https://posit-dev.github.io/paparazzi/reference/pz_find.md)
again on the new document.
[`pz_nav_goto()`](https://posit-dev.github.io/paparazzi/reference/pz_nav_goto.md)
and
[`pz_nav_reload()`](https://posit-dev.github.io/paparazzi/reference/pz_nav_goto.md)
wait for the document to settle.
[`pz_nav_back()`](https://posit-dev.github.io/paparazzi/reference/pz_nav_goto.md)
and
[`pz_nav_forward()`](https://posit-dev.github.io/paparazzi/reference/pz_nav_goto.md)
wait for the load, and return right away when there’s no history in that
direction.

The task page’s filters change the URL fragment. After navigating,
expect the visible result, since the app may update the page after the
load. A bare string checks the whole URL exactly;
`pz_regex("#done", fixed = TRUE)` checks a literal piece of it.

``` r

base_url <- pz_get_url(page)
page |>
  pz_nav_goto(paste0(base_url, "#done")) |>
  pz_expect_url(pz_regex("#done", fixed = TRUE)) |>
  pz_expect_count(1, target = ".task.done:not(.hidden)")

page |>
  pz_nav_back() |>
  pz_expect_url(base_url)

page |>
  pz_nav_forward() |>
  pz_expect_url(pz_regex("#done", fixed = TRUE))

page |>
  pz_nav_goto(base_url) |>
  pz_expect_visible(target = ".task-list")
task_list <- pz_find(page, ".task-list")
pz_get_count(task_list, target = ".task")
```

When a click starts a navigation, follow it with
[`pz_wait_for_navigation()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_navigation.md),
then expect something on the destination page. Testing has a full
two-page example.

## Preview a Quarto document

[`pz_serve_quarto()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_quarto.md)
runs Quarto preview on a `.qmd`, an `.Rmd` or a project with
`_quarto.yml`. Quarto must be on the PATH or set in `QUARTO_PATH`.
`render = TRUE` renders the document fully before preview. For HTML
that’s already rendered, open it with
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md).

This example writes a small document with no code chunks and checks its
heading.

``` r

doc_dir <- tempfile("paparazzi-doc-")
dir.create(doc_dir)
doc <- file.path(doc_dir, "index.qmd")
writeLines(c(
  "---",
  "title: Preview example",
  "format: html",
  "---",
  "",
  "# Ready",
  "",
  "A document served for a browser check."
), doc)
preview <- pz_serve_quarto(doc, render = TRUE)
pz_with_page(preview, function(doc_page) {
  doc_page |> pz_expect_text("Ready", target = pz_loc("h1", match = "Ready"))
})
preview$stop()
unlink(doc_dir, recursive = TRUE)
```

Quarto, Shiny and static handles all have `$logs()` and `$is_running()`;
a static handle’s log is always empty. Serve interactive documents
through Shiny instead of Quarto preview (see Shiny).

## Serve an external command

[`pz_serve_command()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_command.md)
runs any local server command — a Shiny for Python app, a dev server,
anything that binds a port — in a background process with the same
handle contract as
[`pz_serve_shiny()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_shiny.md).
Write `{port}` where the command takes its port; paparazzi picks a free
one and substitutes it, in arguments and in `envvars`. Pass
`wait = "shiny"` so pages opened from the handle wait for Shiny idle
automatically.

``` r

py_app <- pz_serve_command(
  "shiny",
  c("run", "app.py", "--port", "{port}"),
  wait = "shiny"
)
page <- pz_open(py_app)
page |> pz_expect_text("Ready", target = "h1")
pz_close(page)
py_app$stop()
```

When the command fixes its own port, pass `port` and leave `{port}` out;
paparazzi keeps the port and still waits for the server to listen.
`path` points the handle’s URL below the root when the app mounts
elsewhere.

## Close the page, then stop the server

Here `page` owns a browser session and `server` owns the HTTP service.
Close the page first.

``` r

pz_close(page)
server$stop()
```

Inside a function, call `withr::defer(server$stop())` right after
creating a shared handle, and use
[`pz_with_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
for each page. In tests, use
[`pz_local_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md).
Both also accept a page that’s already open, and take over closing it.

## Isolate browser state in a browser context

Pages opened without a browser context share Chrome’s default browser
context, so pages on the same origin share cookies, localStorage,
sessionStorage, IndexedDB and cache. A browser context is an explicit
container for that browser-side state.
`pz_open(pz_example("tasks"), browser_context = browser_context)` opens
the page inside the context you pass: the page shares the context’s
state the way a second tab in one browser profile does, and a fresh
context starts clean even on an origin another page has dirtied.

[`pz_browser_context()`](https://posit-dev.github.io/paparazzi/reference/pz_browser_context.md)
returns the handle. Its three constructors create the same resource and
differ only in how cleanup is arranged; all three are documented on
[`?pz_browser_context`](https://posit-dev.github.io/paparazzi/reference/pz_browser_context.md):

``` r

# Caller-managed: you arrange cleanup
browser_context <- pz_browser_context()
withr::defer(pz_close(browser_context))

# Frame-managed: closes when the calling test or function exits
browser_context <- pz_local_browser_context()

# Block-managed: closes when the block exits
pz_with_browser_context(function(browser_context) {
  page <- pz_open(pz_example("tasks"), browser_context = browser_context)
  page |> pz_expect_visible(target = ".task-list")
})
```

The context owns the browser-side state, and each page borrows it.
Closing a page leaves the context, its state and its sibling pages
alive, so state survives closing and reopening pages.
`pz_close(browser_context)` closes every page still open in the context,
then discards the state. One interface therefore covers a fresh
single-page test, state across page lifetimes, several pages or
viewports as one user, and several users.

A context cannot outlive the Chrome process that created it. If Chrome
exits or disconnects, the context and its state are gone, and reusing
the handle errors instead of starting over in another browser. Calls
without `browser_context` keep using Chrome’s default browser context.

Cookies and storage need a real origin, so serve pages over HTTP when
their browser-side state matters (see above).
