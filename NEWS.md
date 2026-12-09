# paparazzi 0.0.1.9000

First CRAN release.

paparazzi drives a headless Chrome browser from R through chromote, with one
`|>` chain per script. The same script can capture a screenshot, record a demo
video, or run as a front-end test. paparazzi requires R 4.1.0 or later for the
native pipe `|>`, which appears throughout the examples and documentation.

## Pages and apps

* `pz_open()` opens a URL or file and starts a chain. For `.html` files it
  serves the page over HTTP when httpuv is installed, so pages get HTTP-only
  behavior such as the browser's back/forward cache; `pz_close()` stops the
  server. Without httpuv, `.html` files open as `file://` URLs.
  `pz_with_page()` and `pz_local_page()` close the page when a block or the
  calling function exits.

* `pz_serve_shiny()`, `pz_serve_quarto()`, `pz_serve_static()`, and
  `pz_serve_command()` serve a Shiny app, a Quarto document, a static file or
  directory, or any external process. Every context exposes the serving handle
  as `ctx$app`, so `ctx$app$logs()` returns the app's stdout and stderr from
  anywhere in a chain. `pz_serve_static()` takes a `root` directory for pages
  that reference assets outside their own directory.

* Shiny apps launch with `test.mode = TRUE`, which the Shiny value functions
  need. To run an app without it, pass `shiny_options = list(test.mode = FALSE)`.
  Test mode exposes server state to anyone who can reach the app, so it suits
  test apps rather than production ones.

* `pz_device()` sets the page's size and display settings, and `pz_example()`
  returns paths to bundled example pages and apps.

* `pz_nav_goto()`, `pz_nav_back()`, `pz_nav_forward()`, and `pz_nav_reload()`
  move between pages.

## Finding elements

* `pz_loc()` describes elements with a reusable spec built from a CSS selector
  and optional `match`, `which`, and `within` filters. `match` filters
  candidates by text: a bare string
  requires exact, case-sensitive equality with the element's whole text,
  `pz_regex()` matches a pattern or, with `fixed = TRUE`, a literal substring,
  and `pz_js()` supplies a JavaScript function that paparazzi calls with each
  candidate element, keeping those where it returns `true`. paparazzi filters
  by `match` before applying `which`, and re-checks the condition on every use
  and auto-wait attempt. Write the function to read the page, not change it.

* `pz_regex()` creates JavaScript regular expressions, always in Unicode-aware
  mode, with the named options `ignore_case` and `fixed`. paparazzi collapses
  whitespace and trims both the text it reads and a literal expected string
  before comparing, but never changes your pattern source. For
  whitespace-sensitive checks, use a JavaScript function in `pz_loc()`'s
  `match`, or `pz_get_text(raw = TRUE)`.

* `pz_find()`, `pz_find_first()`, `pz_find_last()`, `pz_find_nth()`,
  `pz_find_pop()`, and `pz_find_reset()` narrow a chain to part of the page.
  `pz_find*()` returns a context visibly without changing the page.

## Actions

* `pz_act_click()`, `pz_act_type()`, `pz_act_press()`, `pz_act_hover()`,
  `pz_act_scroll()`, `pz_act_drag()`, `pz_act_select_text()`,
  `pz_act_focus()`, and `pz_act_blur()` use the page the way a person would.
  While recording, they are staged: the cursor moves, typing takes time, and
  each step pauses.

* Pointer actions wait for the target to stop moving before they send input:
  its bounding box must be the same in two consecutive animation frames. A
  target that never settles times out with an error saying it was still
  moving, instead of receiving the click wherever it happens to be. If the
  page isn't producing animation frames, as in a background tab, paparazzi
  compares the box between timer ticks. To wait for several elements or a
  whole container to settle, use `pz_wait_for_stable()` first.

* `pz_act_press()` understands platform editing shortcuts. On a Mac, Chrome
  takes editing shortcuts from the platform command list, so paparazzi sends
  the matching editing commands when the page reports a Mac platform. This
  covers `Mod+a` (select everything in the focused input, textarea, or
  contenteditable element), the `Meta` chords for copy, cut, paste, undo,
  redo, deletion, and arrow-key movement, and the emacs-style `Control`
  bindings for text fields, with or without `Shift` to extend the selection.

* `pz_act_type()` with `target = NULL` preserves a held selection in a focused
  `<input>`, `<textarea>`, or `contenteditable` element within the current
  scope, so typing replaces it. Explicit targets still click before typing.

* `pz_act_select_text()` selects text in `<input>` and `<textarea>` values as
  well as in the DOM and `contenteditable` text. A recording moves the cursor
  to the control without animating a drag, since a value has no text geometry.

* `pz_act_drag()` supports HTML5 drag and drop. With `preview = TRUE` (the
  default), recorded drags with a visible cursor carry a static image of the
  source and briefly settle to the same surviving source after the drop.
  `preview = FALSE` disables both.

* `pz_set_value()`, `pz_set_shiny_input()`, and `pz_set_files()` set values
  directly instead of simulating input.

## Expectations, waits, and getters

* `pz_expect_*()` functions check the page and retry until the check passes or
  times out. Inside testthat they count as test expectations. They cover text,
  values, attributes, classes, styles, counts, visibility, focus, checked and
  enabled state, viewport position, the URL and title, and arbitrary
  JavaScript (`pz_expect_js()`). Bare strings compare by exact,
  case-sensitive equality; use `pz_regex()` for substring and pattern
  matches. Character vectors compare pairwise, one value per match in order.

* `pz_get_*()` functions read values from the page, such as text, HTML,
  attributes, styles, rectangles, the URL, and the title. Getters return R
  values, so they end the chain.

* `pz_get_shiny_value()` reads one input, output, or app-defined test value
  (registered with `session$exportTestValues()`) from the page's Shiny session,
  and `pz_expect_shiny_value()` waits for such a value to match what you
  expect, so a test can assert on app state without scraping the DOM. Names
  inside modules are the fully qualified ones, such as `"editor-priority"`.

* `pz_wait()`, `pz_wait_for_js()`, `pz_wait_for_navigation()`,
  `pz_wait_for_shiny_idle()`, and `pz_wait_for_stable()` wait for the page to
  settle when there is no specific value to expect.

## Screenshots and recordings

* `pz_screenshot()` saves a PNG of the page, and `pz_record()` records a chain
  as an MP4, WebM, or GIF video, using av or gifski. `pz_record_start()`,
  `pz_record_stop()`, `pz_record_pause()`, `pz_record_resume()`, and
  `pz_record_hold()` control a recording step by step.

* `pz_stage()` sets how actions look while recording: the cursor, the typing
  speed, and the pause after each step.

* `pz_frame()` chooses the part of the page that a screenshot or recording
  shows, and `pz_stage_frame()` sets a default for the chain. With
  `target_box = "content"`, `pz_frame()` frames each matched element's content
  box (inside its border and padding) instead of its border box, matching the
  region chromote and shinytest2 element screenshots capture.

* `pz_camera()` and `pz_camera_reset()` zoom in on part of the frame during a
  recording and back out without changing the live page.

* `pz_cursor_show()`, `pz_cursor_move()`, `pz_cursor_leave()`, and
  `pz_cursor_hide()` control the cursor drawn over the page. Cursor overlays
  use bundled SVG artwork for the full set of CSS cursor keywords, including
  `wait`, `zoom-in`, directional resize, and `none`. CSS cursor URLs use their
  fallback keyword; custom URL images are not drawn.

## Annotations and fonts

* `pz_annotate()` marks elements, `pz_annotate_callout()` points at them,
  `pz_annotate_spotlight()` dims everything else, `pz_annotate_redact()` hides
  sensitive content, and `pz_annotate_caption()` adds captions.
  `pz_annotate_clear()` removes them. Annotations appear in both screenshots
  and recordings.

* `pz_stage_annotate()` sets the default styles for annotations: colors,
  `stroke_width`, callout `fill`, `text_color`, and `distance`, and
  `caption_side`, the default side for new captions. A per-call argument
  overrides the staged value.

* `pz_annotate_callout()`'s `leader` argument controls the line from the
  bubble to its target. `TRUE` (the default) draws a shaft with an arrow at the
  target, `FALSE` leaves a tooltip-style bubble, and a named character vector
  sets a decoration per end, such as `c(start = "dot", end = "bar")` (`"none"`,
  `"arrow"`, `"dot"`, or `"bar"`).

* Captions are optically centered in their pill on Chromium 133 and newer,
  using `text-box: trim-both cap alphabetic`. Caption padding scales with the
  caption's `font_size`. Persistent captions remain visible on the last GIF
  frame when a recording repeats captured frames, such as during
  `pz_record_hold()`.

* `pz_stage_fonts()` stages fonts declared with `pz_font_google()`,
  `pz_font_bunny()`, or `pz_font_file()`, so annotations, captions, and key
  callouts render in them.

## Debugging and escape hatches

* `pz_inspect()` shows the current page state.

* `pz_evaluate()` runs JavaScript in the page and returns the result, and
  `pz_chromote()` returns the underlying `ChromoteSession`.

## For coding agents

* paparazzi ships an agent skill in `inst/skills/paparazzi/`. btw finds it
  automatically when paparazzi is attached, and
  `btw::btw_skill_install_package("paparazzi")` copies it into a skills
  directory. Other agents can copy the directory returned by
  `system.file("skills/paparazzi", package = "paparazzi")`. The same content is
  available as the "For coding agents" articles on the package website.
