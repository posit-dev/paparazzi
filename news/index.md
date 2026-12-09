# Changelog

## paparazzi 0.0.0.9000

- [`pz_frame()`](https://posit-dev.github.io/paparazzi/reference/pz_frame.md)
  gains `target_box = "content"`, which frames each matched element’s
  content box (inside its border and padding) instead of its border box.
  It matches the region chromote and shinytest2 element screenshots
  capture, and leaves out reserved whitespace such as a container’s
  bottom padding.

- Every context reaches the serving handle as `ctx$app`, not just the
  root page (`page$app`). Staging a page with
  [`pz_stage()`](https://posit-dev.github.io/paparazzi/reference/pz_stage.md)
  used to hide the handle behind `ctx$page$app`; now `ctx$app$logs()`
  returns the app’s stdout and stderr the same way from any context in a
  chain.

- [`pz_get_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_get_shiny_value.md)
  reads one input, output, or app-defined test value (registered with
  `session$exportTestValues()`) from the page’s Shiny session as an
  ordinary R value, and ends the chain.
  [`pz_expect_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_shiny_value.md)
  waits for such a value to match what you expect, so a test can assert
  on app state without scraping the DOM. Names inside modules are the
  fully qualified ones, such as `"editor-priority"`.

- [`pz_serve_shiny()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_shiny.md),
  [`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md),
  and
  [`pz_local_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
  now launch every Shiny app with `test.mode = TRUE`, which the Shiny
  value functions need, unless `shiny_options` sets `test.mode` itself.
  To run an app without it, pass
  `shiny_options = list(test.mode = FALSE)`. Test mode exposes server
  state to anyone who can reach the app, so it suits test apps rather
  than production ones.

- Pointer actions now wait for the target to stop moving before they
  send input: its bounding box must be the same in two consecutive
  animation frames. A target that never settles, such as one sliding
  forever, times out with an error that says it was still moving,
  instead of receiving the click wherever it happens to be. If the page
  isn’t producing animation frames, as in a background tab, paparazzi
  compares the box between timer ticks instead of waiting out the
  timeout. To wait for several elements or a whole container to settle,
  use
  [`pz_wait_for_stable()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_stable.md)
  first.

- Caption text is now optically centered in its pill on Chromium 133 and
  newer via `text-box: trim-both cap alphabetic`; older browsers keep
  the previous em-box-centered rendering. Caption padding is now
  em-relative, so it scales with the caption’s `font_size` instead of
  staying fixed; the default 20px size keeps its previous pill size.

- Breaking:
  [`pz_loc()`](https://posit-dev.github.io/paparazzi/reference/pz_loc.md)
  replaces `has_text` and `predicate` with one `match` argument. A bare
  string requires exact, case-sensitive equality with the element’s
  whole text;
  [`pz_regex()`](https://posit-dev.github.io/paparazzi/reference/pz_regex.md)
  matches a pattern, or a literal substring with `fixed = TRUE`;
  [`pz_js()`](https://posit-dev.github.io/paparazzi/reference/pz_js.md)
  supplies a JavaScript function that paparazzi calls with each
  candidate element, keeping the ones where it returns `true`. paparazzi
  filters by `match` before applying `which`, and re-checks the
  condition on every use and auto-wait attempt. Write the function to
  read the page, not change it: paparazzi doesn’t restrict what it can
  do, and a source that isn’t a function, a function that throws, and a
  return value other than `true` or `false` all raise errors.

- Breaking: text, value, attribute, URL and title expectations compare
  bare strings by exact, case-sensitive equality, and accept the same
  [`pz_regex()`](https://posit-dev.github.io/paparazzi/reference/pz_regex.md)
  values as
  [`pz_loc()`](https://posit-dev.github.io/paparazzi/reference/pz_loc.md).
  The old `match`/`.match` mode arguments and R-regex matching are
  removed. For exact checks, remove the mode argument. For substring
  checks, wrap the expected string in `pz_regex(..., fixed = TRUE)`. For
  regex checks, use
  [`pz_regex()`](https://posit-dev.github.io/paparazzi/reference/pz_regex.md)
  with JavaScript pattern syntax. Character vectors still compare
  pairwise, one value per match in order.

- [`pz_regex()`](https://posit-dev.github.io/paparazzi/reference/pz_regex.md)
  creates JavaScript regular expressions, always in Unicode-aware mode,
  with named boolean options `ignore_case` and `fixed` instead of
  `flags`. paparazzi collapses whitespace and trims both the text it
  reads and a literal expected string before comparing, but never
  changes your pattern source. There are no special cases for
  preformatted or code elements; use a JavaScript function in
  [`pz_loc()`](https://posit-dev.github.io/paparazzi/reference/pz_loc.md)’s
  `match`, or `pz_get_text(raw = TRUE)`, for whitespace-sensitive
  checks.

- [`pz_act_select_text()`](https://posit-dev.github.io/paparazzi/reference/pz_act_select_text.md)
  now selects text in `<input>` and `<textarea>` values. paparazzi finds
  the first occurrence of `text` in the control’s value, focuses the
  control, and selects that range, so a following
  [`pz_act_type()`](https://posit-dev.github.io/paparazzi/reference/pz_act_type.md)
  replaces it. A recording moves the cursor to the control without
  animating a drag, since a value has no text geometry. Input types that
  can’t hold a selection, such as `email`, raise an error. Selection of
  DOM text and contenteditable text works as before.

- `pz_act_press("Mod+a")` now selects everything in the focused input,
  textarea, or contenteditable element on Mac. Chrome on macOS takes
  editing shortcuts from the platform command list, so paparazzi sends
  the `selectAll` command with a bare Meta+A when the page reports a Mac
  platform. The same fix now covers the other Command chords that did
  nothing: `Meta+c`, `Meta+x`, `Meta+v`, `Meta+z`, `Meta+Shift+z`,
  `Meta+Backspace`, and Meta with the arrow keys (with or without
  Shift), plus Alt with ArrowUp and ArrowDown (with or without Shift).
  `Meta+Delete` now deletes forward to the end of the line. Control
  chords carry their commands too, since on a Mac they are the
  emacs-style text-field bindings: `Control+a`/`e` (start and end of the
  paragraph), `k` (delete to the end of the paragraph), `d`/`h` (delete
  forward and backward), `b`/`f` (move a character), `p`/`n` (move up
  and down a line), and `t` (transpose). The same Control chords with
  Shift extend the selection instead: `Control+A`/`E` (to the
  paragraph’s start and end), `Control+B`/`F` (a character back and
  forward), and `Control+P`/`N` (a line up and down), whether the key is
  written capitalized or as `Control+Shift+a`. With Alt,
  `Control+Alt+b`/`f` move by a word. `Control+a` therefore no longer
  leaves the caret where it was on a Mac; use `Mod+a` to select
  everything.

- [`pz_act_type()`](https://posit-dev.github.io/paparazzi/reference/pz_act_type.md)
  with `target = NULL` now also preserves a held selection in a focused
  `<input>` or `<textarea>` within the current scope.

- [`pz_act_type()`](https://posit-dev.github.io/paparazzi/reference/pz_act_type.md)
  with `target = NULL` now preserves a held selection in an
  already-focused `contenteditable` descendant of the current scope,
  provided the selection stays within one editing host and doesn’t cross
  non-editable islands. Explicit targets still click before typing.

- The JavaScript evaluator formerly named
  [`pz_js()`](https://posit-dev.github.io/paparazzi/reference/pz_js.md)
  is renamed to
  [`pz_evaluate()`](https://posit-dev.github.io/paparazzi/reference/pz_evaluate.md).
  “Evaluate” describes running code in the page and returning its
  result; the new
  [`pz_js()`](https://posit-dev.github.io/paparazzi/reference/pz_js.md)
  instead creates a deferred locator predicate. paparazzi is unreleased,
  so there is no deprecation alias for the evaluator.

- [`pz_stage_annotate()`](https://posit-dev.github.io/paparazzi/reference/pz_stage_annotate.md)
  gains `caption_side`, the page default for the side of new
  [`pz_annotate_caption()`](https://posit-dev.github.io/paparazzi/reference/pz_annotate_caption.md)
  captions. `"bottom"` remains the default and a per-call `side` still
  overrides it;
  [`pz_annotate_caption()`](https://posit-dev.github.io/paparazzi/reference/pz_annotate_caption.md)’s
  `side` argument now defaults to `NULL`, meaning the staged value.

- [`pz_serve_static()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_static.md)
  gains `root`, the directory to serve as the server root for an `.html`
  file. Use it when the page references assets outside its own
  directory, such as `../deps/styles.css`; the handle URL points at the
  file relative to `root`. `root` is only supported for files, must be
  an existing directory containing the file, and can’t be the filesystem
  root.

- [`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
  serves `.html` files over HTTP with
  [`pz_serve_static()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_static.md)
  when httpuv is installed, so pages get HTTP-only behavior such as the
  browser’s back/forward cache;
  [`pz_close()`](https://posit-dev.github.io/paparazzi/reference/pz_close.md)
  stops the one-off server. The file’s directory is the server root, so
  pages referencing assets outside it need an explicit `file://` URL.
  Without httpuv, `.html` files still open as `file://`.

- [`pz_act_drag()`](https://posit-dev.github.io/paparazzi/reference/pz_act_drag.md)
  gains named-only `preview = TRUE`: recorded HTML5 drags with a visible
  cursor carry a static source image and briefly settle to the same
  surviving source after drop. Unsafe or uncertain paparazzi redactions
  and optional preview failures warn and preserve the drag.
  `preview = FALSE` disables both the image and settling.

- Persistent captions remain visible on the last GIF frame when
  recordings repeat captured frames, such as during
  [`pz_record_hold()`](https://posit-dev.github.io/paparazzi/reference/pz_record_hold.md).

- Breaking:
  [`pz_annotate_callout()`](https://posit-dev.github.io/paparazzi/reference/pz_annotate_callout.md)’s
  `arrow` argument is renamed `leader`. `TRUE` (the default) draws a
  shaft with an arrow at the target, `FALSE` leaves a tooltip-style
  bubble, and a named character vector sets a decoration per end
  (`c(start = "dot", end = "bar")`; `"none"`, `"arrow"`, `"dot"`,
  `"bar"`).

- Callouts are themeable and measurable:
  [`pz_annotate_callout()`](https://posit-dev.github.io/paparazzi/reference/pz_annotate_callout.md)
  and
  [`pz_stage_annotate()`](https://posit-dev.github.io/paparazzi/reference/pz_stage_annotate.md)
  gain `fill` and `text_color` for the bubble chrome (defaults keep the
  dark bubble with white text), `stroke_width` (one width shared with
  [`pz_annotate()`](https://posit-dev.github.io/paparazzi/reference/pz_annotate.md)
  marks, replacing the old 2-vs-3 split, with decoration sizes scaled to
  it) and `distance` (the bubble-to-target gap, default 24 CSS px with a
  leader and 8 without, replacing the hardcoded 8px so leaders read as
  arrows).
  [`pz_annotate()`](https://posit-dev.github.io/paparazzi/reference/pz_annotate.md)
  badges follow their mark’s color and gain per-call
  `label_fill`/`label_text_color` overrides.

- Cursor overlays now use bundled SVG artwork for the full set of CSS
  cursor keywords, including `wait`, `zoom-in`, directional resize, and
  `none`. CSS cursor URLs use their fallback keyword; custom URL images
  are not drawn.

- First development version. paparazzi drives a headless Chrome browser
  from R through chromote, with one `|>` chain per script: open pages
  and Shiny apps
  ([`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md),
  [`pz_serve_shiny()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_shiny.md)),
  find elements
  ([`pz_loc()`](https://posit-dev.github.io/paparazzi/reference/pz_loc.md),
  [`pz_find()`](https://posit-dev.github.io/paparazzi/reference/pz_find.md)),
  act on them
  ([`pz_act_click()`](https://posit-dev.github.io/paparazzi/reference/pz_act_click.md),
  [`pz_act_type()`](https://posit-dev.github.io/paparazzi/reference/pz_act_type.md),
  [`pz_set_shiny_input()`](https://posit-dev.github.io/paparazzi/reference/pz_set_shiny_input.md),
  …), check the page with retrying expectations (`pz_expect_*()`), and
  capture screenshots and recordings
  ([`pz_screenshot()`](https://posit-dev.github.io/paparazzi/reference/pz_screenshot.md),
  [`pz_record()`](https://posit-dev.github.io/paparazzi/reference/pz_record.md)).

- paparazzi requires R 4.1.0 or later, which added the native pipe `|>`.
  The pipe appears throughout the examples and documentation.
