#' @include overlay.R
NULL

#' Mark page elements
#'
#' Draws an annotation for each element matched by `target`. Annotations
#' follow their elements as the page scrolls or changes layout, and appear
#' in screenshots and recordings until cleared with [pz_annotate_clear()].
#' Annotations belong to the current document; navigating away removes them.
#' Marks respect the target's overflow containers (axis-aligned clipping only,
#' not a custom `overflow-clip-margin`). Badges prefer a position above the
#' visible mark's top-left corner, outside those clips. For targets inside the
#' viewport, paparazzi shifts settled badges just enough to fit, overlapping
#' the target if needed at the top edge. Badges larger than the viewport align
#' with its top or left edge and may still be clipped; paparazzi does not resize
#' them. Off-viewport targets keep their badges attached, and a screenshot's
#' frame crop can still exclude a badge. Badges size to their labels, wrapping
#' long labels at 20em rather than at the target's width. On sides
#' where the target is not cut off, the clip leaves room for the mark's `pad`
#' so its outline stays intact. A mark and its badge hide while the target is
#' disconnected, not rendered, `visibility: hidden` with no visible descendants,
#' or entirely clipped, even if its padding would reach into view. Zero-size
#' targets on a clipping edge also stay hidden.
#'
#' @inheritParams pz_act_click
#' @param target A selector, [pz_loc()] spec, or list of targets.
#'   `NULL` uses the current scope, or `document.body` at the root.
#' @param ... Checked empty; reserved for future use.
#' @param type `"box"` (outline), `"circle"` (ellipse), `"underline"` (bottom
#'   stroke), or `"highlight"` (translucent fill blended over the page).
#' @param label Optional badge. `TRUE` numbers the matches 1, 2, ...;
#'   one string or number repeats on each match. `NULL` omits the badge.
#' @param pad Extra CSS pixels around each element: one number or
#'   `c(top, right, bottom, left)`. Defaults to zero.
#' @param reveal `"auto"` (the default) uses `"fade"` for boxes and `"draw"`
#'   for other types. Other choices are `"fade"`, `"draw"`, `"pop"`, `"slide"`,
#'   `"wipe"`, or `"none"`.
#'   Reveals animate only during an active, unpaused recording; clearing
#'   reverses the reveal. Wipe sweeps clockwise from 12 o'clock.
#' @param id Optional nonempty id. Reusing it replaces its annotations;
#'   `NULL` generates a unique id, so calls accumulate annotations.
#'   `"spotlight"` and `"caption"` are reserved for other types.
#' @param color CSS accent color for the mark outline, or `NULL` for the
#'   staged default from [pz_stage_annotate()].
#' @param label_fill,label_text_color CSS colors for the badge background
#'   and text. `NULL` (the default) fills the badge with the mark's `color`
#'   and uses white text. The `fill` and `text_color` set by
#'   [pz_stage_annotate()] style callouts, not mark badges.
#' @param stroke_width Mark stroke width in CSS pixels, or `NULL` for the
#'   staged `stroke_width` from [pz_stage_annotate()].
#' @param font_family CSS font family for the badge, or `NULL` for the
#'   staged default. A font object staged with [pz_stage_fonts()] is also
#'   accepted and resolves to its family with a sans-serif fallback.
#' @param font_size Badge font size in CSS pixels, or `NULL` for the page
#'   default.
#'
#' @return `ctx`, invisibly.
#' @seealso [pz_annotate_clear()], [pz_stage_annotate()]
#'
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' page <- pz_open(pz_example("tasks"))
#' path <- file.path(tempdir(), "marks.png")
#'
#' # A numbered box around every task
#' page |>
#'   pz_annotate(".task", type = "box", label = TRUE, pad = 8) |>
#'   pz_screenshot(path, frame = ".task-list")
#' file.exists(path)
#'
#' # The other mark types: a circle, an underline, and a highlight
#' page |>
#'   pz_annotate("#new_task", type = "circle", color = "#F76707") |>
#'   pz_annotate("#add_task", type = "underline", color = "#7048E8") |>
#'   pz_annotate(pz_loc(".task-title", which = "last"), type = "highlight")
#' pz_screenshot(page, path)
#'
#' pz_annotate_clear(page)
#' pz_close(page)
#'
#' @export
pz_annotate <- function(
  ctx,
  target = NULL,
  ...,
  type = "box",
  label = NULL,
  pad = 0,
  reveal = c("auto", "fade", "draw", "pop", "slide", "wipe", "none"),
  id = NULL,
  color = NULL,
  label_fill = NULL,
  label_text_color = NULL,
  stroke_width = NULL,
  font_family = NULL,
  font_size = NULL
) {
  check_context(ctx)
  check_dots_empty()
  check_string(type)
  type <- rlang::arg_match0(type, c("box", "circle", "underline", "highlight"))
  reveal <- rlang::arg_match(reveal)
  if (reveal == "auto") {
    reveal <- if (type == "box") "fade" else "draw"
  }
  check_annotation_id(id)
  label <- check_annotation_label(label)
  pad <- check_pad(pad, arg = "pad")
  style <- annotate_style(ctx, color, font_family, font_size)
  if (!is.null(label_fill)) {
    check_string(label_fill, allow_empty = FALSE)
  }
  if (!is.null(label_text_color)) {
    check_string(label_text_color, allow_empty = FALSE)
  }
  stroke_width <- annotate_stroke_width(ctx, stroke_width)
  els <- annotate_elements(ctx, target)
  annotate_register_init(ctx)
  recording <- annotate_recording(ctx$page)
  options <- list(
    id = id,
    type = type,
    pad = unname(pad),
    label = label,
    color = style$color,
    labelFill = label_fill %||% style$color,
    labelTextColor = label_text_color %||% "white",
    strokeWidth = stroke_width,
    fontFamily = style$font_family,
    fontSize = style$font_size,
    reveal = reveal,
    animate = recording
  )
  annotate_call(ctx, els, "draw", options, "drawing the annotation")
  ctx_return(ctx)
}

#' Redact page elements
#'
#' Covers every element matched by `target` with an instant opaque fill or
#' backdrop blur in screenshots and recordings. Fill is the safe choice for
#' secrets: blur can leave text partly legible. Redactions follow elements
#' as they move and respect axis-aligned overflow clipping, except custom
#' `overflow-clip-margin`. If a target disconnects, stops rendering, or is
#' entirely clipped, its redaction hides until it becomes visible again. They
#' belong to the current document and are lost on navigation. Redaction covers
#' each element's border box plus `pad`, not overflowing descendants; target
#' the overflowing element or add padding.
#' Later top-layer UI (modal dialogs and popovers) paints above redactions, so
#' targets inside an open modal or popover are rejected.
#'
#' @inheritParams pz_annotate
#' @param method `"fill"` (default) or `"blur"` (32 CSS px backdrop blur).
#' @param pad Extra CSS pixels around each element; defaults to zero.
#' @param id Optional nonempty id; reusing it replaces the old annotation.
#'   `NULL` generates a unique id, so calls accumulate annotations.
#'   `"spotlight"` and `"caption"` are reserved.
#' @param color CSS color for fill; `NULL` uses near-black (`#171717`), not
#'   the staged mark color. A near-black opaque base stays underneath even
#'   when a custom color is translucent or invalid. For blur, only `NULL` is allowed.
#' @return `ctx`, invisibly.
#' @seealso [pz_annotate()], [pz_annotate_clear()]
#'
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' page <- pz_open(pz_example("tasks"))
#' path <- file.path(tempdir(), "redacted.png")
#'
#' # Fill covers the status bar; blur is for looks, not secrets
#' page |>
#'   pz_annotate_redact("#status", method = "fill", pad = 4) |>
#'   pz_annotate_redact(".task-title", method = "blur") |>
#'   pz_screenshot(path)
#' file.exists(path)
#' pz_close(page)
#'
#' @export
pz_annotate_redact <- function(
  ctx,
  target = NULL,
  ...,
  method = c("fill", "blur"),
  pad = 0,
  id = NULL,
  color = NULL
) {
  check_context(ctx)
  check_dots_empty()
  method <- rlang::arg_match(method)
  check_annotation_id(id)
  if (!is.null(color)) {
    check_string(color)
    if (method == "blur") {
      cli::cli_abort(
        "{.arg color} is only supported with {.code method = 'fill'}."
      )
    }
  }
  pad <- check_pad(pad, arg = "pad")
  els <- annotate_elements(ctx, target)
  annotate_register_init(ctx)
  options <- list(id = id, method = method, pad = unname(pad), color = color)
  annotate_call(ctx, els, "redact", options, "redacting the elements")
  ctx_return(ctx)
}

#' Clear page annotations
#'
#' Remove an annotation by id, or remove every annotation when `id` is
#' `NULL`. During an active recording, marks play their reveal in reverse
#' before removal; paused recordings and stills clear instantly.
#'
#' @inheritParams pz_annotate
#' @param id Id to clear; `NULL` clears all. Reserved ids are allowed.
#' @return `ctx`, invisibly.
#'
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' page <- pz_open(pz_example("tasks"))
#' path <- file.path(tempdir(), "cleared.png")
#'
#' # Two annotations with their own ids
#' page |>
#'   pz_annotate("#new_task", type = "box", id = "form") |>
#'   pz_annotate_callout("Add the task", target = "#add_task", id = "hint") |>
#'   pz_screenshot(path)
#' file.exists(path)
#'
#' # Clear one by id, then everything
#' page |> pz_annotate_clear(id = "hint")
#' pz_screenshot(page, path)
#' pz_annotate_clear(page)
#' pz_close(page)
#'
#' @export
pz_annotate_clear <- function(ctx, id = NULL, ...) {
  check_context(ctx)
  check_dots_empty()
  check_annotation_id(id, allow_reserved = TRUE)
  recording <- annotate_recording(ctx$page)
  data <- js_literal(
    list(id = id, animate = recording),
    auto_unbox = TRUE,
    null = "null"
  )
  pz_evaluate(
    ctx,
    paste0(
      "(() => { return ",
      ANNOTATION_LAYER_JS,
      "?.clear(",
      data,
      ") || false; })()"
    )
  )
  if (is.null(id) || identical(id, "caption")) {
    caption_clear(ctx$page)
  }
  annotate_settle(ctx)
  ctx_return(ctx)
}

annotate_elements <- function(ctx, target, frame = caller_env()) {
  scoped <- if (is.null(target)) scope_connected(ctx, call = frame)
  if (!is.null(scoped)) {
    return(scoped)
  }
  els <- loc_resolve(ctx, target, multiple = "all", call = frame)
  withr::defer(release_elements(els), envir = frame)
  els
}

annotate_style <- function(
  ctx,
  color,
  font_family,
  font_size,
  call = caller_env()
) {
  stage <- ctx_stage(ctx)
  color <- color %||% stage$annotate_color
  font_family <- font_family %||% stage$annotate_font_family
  font_size <- font_size %||% stage$annotate_font_size
  check_string(color, allow_empty = FALSE, call = call)
  font_family <- check_font_family(font_family, ctx$page, call = call)
  check_positive_css_px(font_size, call = call)
  list(color = color, font_family = font_family, font_size = font_size)
}

annotate_stroke_width <- function(ctx, stroke_width, call = caller_env()) {
  stroke_width <- stroke_width %||% ctx_stage(ctx)$annotate_stroke_width
  check_positive_css_px(stroke_width, arg = "stroke_width", call = call)
  stroke_width
}

CALLOUT_LEADER_DISTANCE <- 24

CALLOUT_TOOLTIP_DISTANCE <- 8

annotate_distance <- function(ctx, distance, leader, call = caller_env()) {
  distance <- distance %||%
    ctx_stage(ctx)$annotate_distance %||%
    if (isFALSE(leader)) CALLOUT_TOOLTIP_DISTANCE else CALLOUT_LEADER_DISTANCE
  check_number_decimal(
    distance,
    min = 0,
    allow_infinite = FALSE,
    arg = "distance",
    call = call
  )
  distance
}

annotate_call <- function(ctx, els, fn, options, what) {
  json <- js_literal(options, auto_unbox = TRUE, null = "null")
  timeout <- ctx$page$default_timeout
  fonts_ensure_page(ctx$page)
  res <- cdp_call(
    ctx$page$session$Runtime$callFunctionOn(
      paste0(
        "function() { return (",
        annotate_boot_js(),
        ")().pz.",
        fn,
        "(this, ",
        json,
        "); }"
      ),
      objectId = els$object_id,
      returnByValue = TRUE,
      timeout_ = timeout
    ),
    timeout,
    what
  )
  cdp_check_exception(res, what)
  annotate_settle(ctx)
}

annotate_settle <- function(ctx) {
  page <- ctx$page
  if (!annotate_recording(page)) {
    return(invisible(NULL))
  }
  pz_poll(
    function() {
      pz_evaluate(
        ctx,
        paste0(
          "document.getElementById('",
          OVERLAY_HOST_ID,
          "')?.shadowRoot?.querySelector('.pz-annotations')",
          "?.getAnimations({subtree:true}).length ?? 0"
        )
      ) ==
        0
    },
    timeout = page$default_timeout,
    loop = page$child_loop,
    what = "the annotation animations to finish"
  )

  # Late screencast frames can still show an unfinished animation. Retain a
  # screenshot requested after the finish callbacks have applied their cleanup.
  # A failed or stuck settle capture is tolerated (counted as a recorder
  # error), so the last retained frame is not guaranteed to show the
  # completed state when the capture itself is broken.
  rec <- page_recorder(page)
  record_capture_settled(
    rec,
    page,
    rec_vt(rec),
    "a retained frame of the completed annotations",
    drain_what = "the in-flight annotation frame capture"
  )
  invisible(NULL)
}

annotate_recording <- function(page) {
  recorder_active(page) && !isTRUE(page_recorder(page)$paused)
}

annotate_register_init <- function(ctx) {
  page <- ctx$page
  if (!is.null(page$session_state$annotate_init_id)) {
    return(invisible(NULL))
  }
  session <- page$session
  timeout <- page$default_timeout
  session$Page$enable(timeout_ = timeout)
  source <- paste0(
    "(() => { const boot = () => (",
    annotate_boot_js(),
    ")(); ",
    "if (document.documentElement) boot(); ",
    "else document.addEventListener('DOMContentLoaded', boot, {once:true}); })();"
  )
  res <- session$Page$addScriptToEvaluateOnNewDocument(
    source = source,
    timeout_ = timeout
  )
  page$session_state$annotate_init_id <- res$identifier
  invisible(NULL)
}

annotate_boot_js <- local({
  boot <- NULL
  function() {
    if (is.null(boot)) {
      path <- system.file(
        "js",
        "annotate.js",
        package = "paparazzi",
        mustWork = TRUE
      )
      source <- paste(readLines(path, warn = FALSE), collapse = "\n")
      boot <<- paste0(
        "function() {",
        OVERLAY_HOST_JS,
        "return (",
        source,
        ")(root); }"
      )
    }
    boot
  }
})
