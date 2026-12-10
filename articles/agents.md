# paparazzi for coding agents

paparazzi drives a headless Chromium browser from R. One chain of
actions and expectations can be a browser test, a screenshot script or a
recorded demo. It works with static sites, running web apps, Shiny apps
on disk and Quarto documents.

## The core loop

1.  **Open** a page with
    [`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md):
    a URL, an app or document path, or a serving handle. Set the
    viewport when opening so the first render already uses it.
2.  **Find** elements with CSS strings or
    [`pz_loc()`](https://posit-dev.github.io/paparazzi/reference/pz_loc.md)
    specs.
    [`pz_find()`](https://posit-dev.github.io/paparazzi/reference/pz_find.md)
    returns a new scoped context; assign it to work inside that scope.
3.  **Act, then expect.** Send input with `pz_act_*()` or `pz_set_*()`,
    then wait for the result with a `pz_expect_*()` call.
4.  **Capture** the verified state with
    [`pz_screenshot()`](https://posit-dev.github.io/paparazzi/reference/pz_screenshot.md),
    or wrap the steps in
    [`pz_record()`](https://posit-dev.github.io/paparazzi/reference/pz_record.md)
    to capture them as video.
5.  **Close** the page.
    [`pz_with_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
    closes it when its code finishes, and
    [`pz_local_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
    closes it when the calling test or function exits.

This script adds a task to the bundled task tracker, checks that it
appears first, and saves a screenshot of the list. Opening the HTML
example serves it over HTTP when httpuv is installed, giving it the
origin and history behavior of a deployed site.

``` r

library(paparazzi)

image <- tempfile(fileext = ".png")
pz_with_page(pz_example("tasks"), function(page) {
  page |>
    pz_act_type("Repot the fern", target = "#task_title") |>
    pz_act_click("#add_task") |>
    pz_expect_text(
      "Repot the fern",
      target = pz_loc(".task-title", which = "first")
    ) |>
    pz_screenshot(image, frame = pz_frame(".task-list", pad = 16))
}, width = 1000, height = 720, color_scheme = "light")
```

To record the same interaction, stage the page first and run the chain
inside
[`pz_record()`](https://posit-dev.github.io/paparazzi/reference/pz_record.md).
Assigning the staged page carries the settings into every later chain,
the recording included. Staging animates the cursor and typing only
while a recording runs. This GIF needs the gifski package.

``` r

video <- tempfile(fileext = ".gif")
pz_with_page(pz_example("tasks"), function(page) {
  page <- page |> pz_stage(enter = "bottom", pause = 0.5)
  page |> pz_record(video, code = {
    page |>
      pz_act_type("Repot the fern", target = "#task_title") |>
      pz_act_click("#add_task") |>
      pz_expect_visible(pz_loc(".task", match = pz_regex("Repot the fern"))) |>
      pz_record_hold(0.5)
  }, fps = 8, scale = 0.5)
}, width = 800, height = 600)
```

## Best practices

- **Read the page before choosing selectors.** Look at the app’s HTML,
  or call
  [`pz_get_elements()`](https://posit-dev.github.io/paparazzi/reference/pz_get_elements.md)
  and
  [`pz_inspect()`](https://posit-dev.github.io/paparazzi/reference/pz_inspect.md).
  Target IDs, data attributes and meaningful classes; add `match` when
  content identifies an element: a bare string for an exact whole-text
  label,
  [`pz_regex()`](https://posit-dev.github.io/paparazzi/reference/pz_regex.md)
  for a pattern or literal substring,
  [`pz_js()`](https://posit-dev.github.io/paparazzi/reference/pz_js.md)
  for a trusted, read-only JavaScript relationship test. When nothing
  built-in fits,
  [`pz_evaluate()`](https://posit-dev.github.io/paparazzi/reference/pz_evaluate.md)
  runs custom JavaScript in the page and returns the value.
- **Keep the root page and scopes apart.** `row <- pz_find(page, spec)`
  leaves `page` unchanged. Use `row` for row-level steps and `page` for
  whole-page checks.
- **Keep specs, refind scopes.** A
  [`pz_loc()`](https://posit-dev.github.io/paparazzi/reference/pz_loc.md)
  spec is resolved each time it’s used, so it survives re-renders and
  navigation. After the page changes, expect the new content, then call
  [`pz_find()`](https://posit-dev.github.io/paparazzi/reference/pz_find.md)
  again.
- **Expect the result of every action.** An action waits for its own
  target, not for what it causes. Follow it with an expectation on the
  outcome before reading values or taking a screenshot. Expectations
  retry until they pass or time out.
- **Pin down the device.** Pass `width`, `height` and `color_scheme` to
  [`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md),
  plus `locale` and `timezone` when the page formats dates or numbers.
  Use `reduced_motion = TRUE` for stills.
- **Serve pages over HTTP when they navigate.**
  [`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
  serves HTML files and directories over HTTP itself when httpuv is
  installed; call
  [`pz_serve_static()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_static.md)
  explicitly for a shared server or a custom root,
  [`pz_serve_quarto()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_quarto.md)
  for Quarto sources and
  [`pz_serve_shiny()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_shiny.md)
  for apps.
- **Give screenshots a path in scripts.** With a path,
  [`pz_screenshot()`](https://posit-dev.github.io/paparazzi/reference/pz_screenshot.md)
  writes the file and the chain continues. Without one it returns an
  image for interactive use or knitted documents.
- **Keep expectations in demos.** A recording that runs its expectations
  is also evidence that the demo reached the state it shows.
- **Pace videos for a first-time viewer.** High-quality videos move
  slowly: give most pauses about 1 second, in 0.5-second steps, and
  never less than 0.5.
- **Know who owns browser state.** Pages opened without
  `browser_context` share Chrome’s default browser context, cookies and
  storage included.
  [`pz_local_browser_context()`](https://posit-dev.github.io/paparazzi/reference/pz_browser_context.md)
  gives a test or script its own isolated browser-side state; see the
  Pages and serving reference.
- **Know who owns each server.** A page opened from a path owns the
  server it started, and closing the page stops it. A server handle you
  created is yours to stop after its pages close.

## References

Read the reference that matches the task.

- [Pages and
  serving](https://posit-dev.github.io/paparazzi/articles/agents-pages-and-serving.md):
  what
  [`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
  accepts, device settings, HTTP servers, navigation, cleanup and
  browser contexts.
- [Locators and
  scopes](https://posit-dev.github.io/paparazzi/articles/agents-locators-and-scopes.md):
  [`pz_loc()`](https://posit-dev.github.io/paparazzi/reference/pz_loc.md)
  specs, text, regex and JavaScript matchers, position filters, scoped
  contexts and moving between scopes.
- [Testing](https://posit-dev.github.io/paparazzi/articles/agents-testing.md):
  choosing expectations, waiting on conditions, testthat integration and
  inspecting failures.
- [Screenshots and
  annotations](https://posit-dev.github.io/paparazzi/articles/agents-screenshots-and-annotations.md):
  framing captures, marks, callouts, spotlights, redactions and fonts.
- [Recording and
  staging](https://posit-dev.github.io/paparazzi/articles/agents-recording-and-staging.md):
  recording formats, cursor and typing settings, camera moves and
  captions.
- [Shiny](https://posit-dev.github.io/paparazzi/articles/agents-shiny.md):
  app processes, Shiny readiness, setting bound inputs, reading and
  expecting Shiny values, module IDs, sharing one app across pages,
  protocol-level test setup and JavaScript conditions.

## Installing this skill

btw finds this skill whenever paparazzi is attached.
`btw::btw_skill_install_package("paparazzi")` copies it into a project’s
skills directory. For other agents, copy the whole directory returned by
`system.file("skills/paparazzi", package = "paparazzi")`, including
`references/`.
