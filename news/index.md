# Changelog

## paparazzi 0.0.0.9000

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
