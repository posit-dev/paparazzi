# The pointer and keyboard actions. Input goes through CDP's Input
# domain -- real trusted events, never JS .click() substitutes. The one
# sanctioned exception is element focus()/blur() in pz_act_focus()/pz_act_blur()
# (element-state methods, not input events; Playwright does the same).
# Value and file setting is DOM state, not pointer input: the native
# prototype setters plus dispatched events (pz_set_value()), and
# DOM.setFileInputFiles (pz_set_files()).

#' How actions work
#'
#' @description
#' The contract shared by the `pz_act_*()` functions.
#'
#' @section Acting on the page:
#' The `pz_act_*()` functions use the page the way a person would. They send
#' real browser input, such as pointer moves, clicks and key presses, or use
#' the browser's own focus and text-selection methods. They never set a form
#' value directly.
#'
#' An action with a `target` looks for it in the current scope and waits until
#' it matches an element. Inside a scope, `target = NULL` normally acts on the
#' scope's element; [pz_act_type()] can instead preserve a held selection in a
#' focused editable descendant. Scrolling with `by` or `to` scrolls the scope's
#' container. An explicit target is scrolled into view first when needed. A few
#' actions, like [pz_act_press()], take no target and act on the focused element
#' instead.
#'
#' Before a pointer action such as [pz_act_click()] sends input, paparazzi
#' waits for its target to be actionable: holding still, visible with a
#' non-empty box, and receiving pointer events at its center instead of being
#' covered. Holding still means the same bounding box in two consecutive
#' animation frames, so a button inside a sliding drawer is clicked where the
#' drawer comes to rest. Animations elsewhere on the page, or a color fade on
#' the target, don't delay the action.
#'
#' If the target isn't actionable by the page's timeout, the error names the
#' condition it was waiting for, such as the target still moving or the
#' element that covered it. To wait for several elements or a whole container
#' to settle, use [pz_wait_for_stable()] first.
#'
#' In a background tab or an occluded window, Chrome pauses animation frames.
#' paparazzi compares the box between timer ticks instead, and a timeout for a
#' target that is still moving says the page isn't producing animation frames.
#'
#' While the page is recording, actions are staged as [pz_stage()] sets them
#' up: the cursor glides to pointer targets, typing is paced, scrolls normally
#' use the mouse wheel, and the page holds for the staged `pause` afterward.
#' Without a recording, actions go straight to their final state.
#'
#' To set a value directly instead, without staging, use [pz_set_value()],
#' [pz_set_files()], or [pz_set_shiny_input()].
#'
#' @name paparazzi-actions
NULL

#' Click an element
#'
#' Auto-waits for the element to be actionable -- stable (not moving),
#' visible with a non-empty box, the same "visible" [pz_expect_visible()]
#' uses, and receiving pointer events at its center (not covered by another
#' element) -- then scrolls it into view and clicks the center of it
#' with real browser input events: a mouse move to the point, then a
#' left-button press and release. The page sees a trusted pointer
#' sequence -- exactly what a user's click produces -- so `:hover` state,
#' focus, and click handlers all behave as they would live. While recording,
#' the staging settings ([pz_stage()]) animate the scroll, the cursor glide,
#' and the press; otherwise everything runs straight to the final state.
#'
#' @param ctx A paparazzi context.
#' @param target A CSS selector string, a [pz_loc()] spec, or a list of
#'   specs (a union matching any of them). `NULL` uses the current
#'   scope; at the root context a target is required.
#' @param ... Checked empty; reserved for future use.
#' @param effect Click feedback while recording: `NULL` (the default)
#'   uses the page's [pz_stage()] `click_effect` setting. `"press"`
#'   scales the cursor down while pressed, `"ring"` draws an
#'   expanding ring that fades out at the click point instead of
#'   scaling, and `"none"` shows nothing. Without a recording no
#'   effect is drawn.
#' @param effect_color CSS color of the `"ring"` effect. `NULL` (the
#'   default) uses the page's [pz_stage()] `click_effect_color` setting.
#'
#' @return `ctx`, invisibly.
#'
#' @seealso [pz_act_hover()], [pz_act_type()], [pz_act_press()]
#'
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' page <- pz_open(pz_example("tasks"))
#' page |> pz_act_click("#toggle_help")
#' pz_get_text(page, target = "#toggle_help")
#'
#' # In a scoped context, target = NULL clicks the scope element
#' page |>
#'   pz_find(
#'     pz_loc(".task-done", within = pz_loc(".task", match = pz_regex("bank")))
#'   ) |>
#'   pz_act_click()
#' pz_get_count(page, target = ".task.done")
#' pz_close(page)
#'
#' @inheritSection paparazzi-actions Acting on the page
#'
#' @export
pz_act_click <- function(
  ctx,
  target = NULL,
  ...,
  effect = NULL,
  effect_color = NULL
) {
  check_context(ctx)
  check_dots_empty()
  stage <- ctx_stage(ctx)
  effect <- effect %||% stage$click_effect
  effect <- arg_match(effect, c("press", "ring", "none"))
  effect_color <- effect_color %||% stage$click_effect_color
  check_string(effect_color, allow_empty = FALSE)
  record_pre_action_loader(ctx)
  els <- action_elements(ctx, target)
  point <- el_pointer_point(ctx, els)
  dispatch_click(
    ctx,
    "clicking",
    els$description,
    point,
    effect = effect,
    effect_color = effect_color
  )
  stage_action_pause(ctx)
  ctx_return(ctx)
}

#' Hover the pointer over an element
#'
#' Auto-waits for the element to be actionable -- stable, visible with a
#' non-empty box, and receiving pointer events at its center (not covered
#' by another element) -- then scrolls it into view and moves the
#' pointer to the center of it with a real `mousemove` event, without
#' pressing any button. This is what drives `:hover` styles and
#' `mouseenter`/`mouseover` handlers.
#'
#' @inheritParams pz_act_click
#'
#' @return `ctx`, invisibly.
#'
#' @seealso [pz_act_click()]
#'
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' page <- pz_open(pz_example("tasks"))
#' passport <- pz_loc(".task", match = pz_regex("passport"))
#'
#' # Tasks change colour on :hover
#' pz_get_style(page, "background-color", target = passport)
#' page |> pz_act_hover(passport)
#' pz_get_style(page, "background-color", target = passport)
#' pz_close(page)
#'
#' @inheritSection paparazzi-actions Acting on the page
#'
#' @export
pz_act_hover <- function(ctx, target = NULL, ...) {
  check_context(ctx)
  check_dots_empty()
  record_pre_action_loader(ctx)
  els <- action_elements(ctx, target)
  point <- el_pointer_point(ctx, els)
  dispatch_mouse(
    ctx,
    "hovering over",
    els$description,
    "mouseMoved",
    point,
    button = "none",
    buttons = 0,
    clickCount = 0
  )
  stage_action_pause(ctx)
  ctx_return(ctx)
}

#' Type text into an element
#'
#' @description
#' With a `target`, auto-waits for the element to be actionable --
#' stable, visible with a non-empty box, and receiving pointer events at its
#' center (not covered by another element) -- then scrolls it into view, clicks
#' the center of it (real mouse events, so the element genuinely gains
#' focus), and inserts `text` at the caret -- the caret lands where the
#' click lands, just like a real user. With `target = NULL` at the
#' root context, inserts into whatever element currently has focus;
#' if nothing editable is focused, the text goes nowhere, exactly like
#' typing into a page with no focused field.
#'
#' With `target = NULL` inside a scope, paparazzi normally clicks the scope's
#' element before typing. It can preserve a non-collapsed text selection
#' instead: if the scope itself is `contenteditable`, paparazzi focuses it
#' without clicking. Otherwise, paparazzi preserves a selection inside an
#' already-focused `contenteditable` descendant without clicking. That
#' selection must stay inside the scope and one editing host (an editable
#' element whose parent is not editable), without crossing any
#' `contenteditable="false"` islands. paparazzi also preserves the selected
#' range of a focused `<input>` or `<textarea>` value, such as
#' [pz_act_select_text()] leaves, when the control is the scope or inside it.
#' An explicit `target` always takes the click path.
#'
#' Insertion is instant (one `insertText`), except while recording
#' with `typing = "natural"` (the default; see [pz_stage()]): one
#' `insertText` per character with randomized delays around
#' `typing_speed`, so the video shows the text appearing. While
#' recording, paparazzi fades the cursor out during typing so it doesn't
#' cover the text. The next pointer action fades it back in. For
#' a value-setting primitive that works on selects, checkboxes, and range
#' inputs, see [pz_set_value()].
#'
#' @inheritParams pz_act_click
#' @param text A string to type.
#' @param target A CSS selector string, a [pz_loc()] spec, or a list of
#'   specs (a union matching any of them). `NULL` uses the current
#'   scope or, at the root context, the focused element.
#'
#' @return `ctx`, invisibly.
#'
#' @seealso [pz_act_press()] for key combos (Enter, Control+A, ...) and
#'   [pz_act_click()].
#'
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' page <- pz_open(pz_example("tasks"))
#' page |> pz_act_type("Buy milk", target = "#task_title")
#' pz_get_value(page, target = "#task_title")
#'
#' # Typing fires input events, so the page reacts: Add is now enabled
#' pz_expect_enabled(page, target = "#add_task")
#'
#' # At the root, target = NULL types into the focused element
#' page |> pz_act_type(" and eggs")
#' pz_get_value(page, target = "#task_title")
#' pz_close(page)
#'
#' @inheritSection paparazzi-actions Acting on the page
#'
#' @export
pz_act_type <- function(ctx, text, ..., target = NULL) {
  check_context(ctx)
  check_dots_empty()
  record_pre_action_loader(ctx)
  check_string(text)

  if (is.null(target) && is.null(scope_top(ctx))) {
    if (recorder_active(ctx$page) && isTRUE(ctx_stage(ctx)$camera_follow)) {
      rect <- pz_evaluate(
        ctx,
        "(() => { const e = document.activeElement; if (!e || e === document.body) return null; const r = e.getBoundingClientRect(); return [r.x, r.y, r.width, r.height]; })()"
      )
      if (!is.null(rect)) {
        stage_follow_without_glide(
          ctx,
          set_names(unlist(rect), c("x", "y", "width", "height"))
        )
      }
    }
    cursor_rest(ctx)
    insert_text(ctx, "the focused element", text)
    stage_action_pause(ctx)
    return(ctx_return(ctx))
  }

  els <- action_elements(ctx, target)
  if (
    is.null(target) && isTRUE(els_values_flat(els, focus_held_selection_js))
  ) {
    stage_follow_without_glide(ctx, action_target_rect(els))
    cursor_rest(ctx)
    insert_text(ctx, els$description, text)
    stage_action_pause(ctx)
    return(ctx_return(ctx))
  }
  point <- el_pointer_point(ctx, els)
  dispatch_click(ctx, "typing into", els$description, point)
  cursor_rest(ctx)
  insert_text(ctx, els$description, text)
  stage_action_pause(ctx)
  ctx_return(ctx)
}

#' Press key combinations
#'
#' @description
#' Presses one or more key combinations against whatever the page
#' currently has focused, e.g. `"Enter"`, `"Control+A"`,
#' `c("Shift+Tab", "Escape")`. A vector presses each combination fully
#' (down then up) in order. Specs are `"Mod+Mod+Key"` strings with the
#' modifiers Control, Shift, Alt, Meta, and Mod (matched case-insensitively)
#' and a named key (Enter, Tab, Escape, Backspace, arrows, F1-F12, ...) or
#' a single printable character. `Mod` resolves to Meta on browsers reporting
#' a Mac platform (`navigator.userAgentData.platform` or `navigator.platform`),
#' and Control otherwise. Following Playwright, an uppercase
#' letter or shifted symbol implies Shift: `"Control+A"` sends
#' Control+Shift+A. Use lowercase `"Mod+a"` to select all in the focused
#' input, textarea, or editable element.
#'
#' On Mac, Chrome ignores a Command key event unless it also names the
#' editing command, so paparazzi sends the command with these chords:
#' `Meta+a`, `Meta+c`, `Meta+x`, `Meta+v`, `Meta+z`, `Meta+Shift+z`,
#' `Meta+Backspace`, `Meta+Delete`, the four arrow keys with Meta, and
#' ArrowUp and ArrowDown with Alt. Arrow chords also work with Shift added.
#' Control chords get the same treatment, because a Mac user's Control
#' keys are text-field bindings rather than shortcuts: `Control+a` and
#' `Control+e` move to the start and end of the paragraph, `Control+k`
#' deletes to the paragraph's end, `Control+d` and `Control+h` delete
#' forward and backward, `Control+b` and `Control+f` move by a character,
#' `Control+p` and `Control+n` move up and down a line, and `Control+t`
#' transposes the characters around the caret. With Shift added, the same
#' Control chords extend the selection instead of moving the caret:
#' `Control+A`/`E` reach the paragraph's start and end, `Control+B`/`F` move
#' a character, and `Control+P`/`N` a line, whether the key is written
#' capitalized or as `Control+Shift+a`. `Control+Alt+b` and `Control+Alt+f`
#' move by a word. So `Control+a` doesn't select all on Mac; use `Mod+a`.
#' Other chords go through as plain key events.
#'
#' Keys only reach focused elements; call [pz_act_click()] or [pz_act_focus()]
#' first to focus the element you're typing into.
#'
#' @inheritParams pz_act_click
#' @param key A character vector of key specs.
#' @param show_keys `NULL` uses the page's [pz_stage()] setting (initially
#'   `"none"`). `"words"` shows named modifier keycaps, `"mac"` uses
#'   Mac symbols, and `"both"` shows `Mod` as `Ctrl / Cmd`.
#'   Keystroke callouts appear only in recordings; subsequent calls replace
#'   earlier ones. A vector is displayed as a single sequence. In a GIF
#'   recording, keystroke callouts need the av package.
#'
#' @return `ctx`, invisibly.
#'
#' @seealso [pz_act_type()] to insert text.
#'
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' page <- pz_open(pz_example("tasks"))
#' page |>
#'   pz_act_type("Buy milkk", target = "#task_title") |>
#'   pz_act_press("Backspace")
#' pz_get_value(page, target = "#task_title")
#'
#' # Enter submits the form; the page shows "Saving..." before the task appears
#' page |> pz_act_press("Enter")
#' pz_expect_text(page, pz_regex("Saved"), target = "#status")
#' pz_get_text(page, target = pz_loc(".task-title", which = "first"))
#'
#' # A vector presses keys in sequence; + joins keys pressed together
#' page |> pz_act_press(c("Tab", "Shift+Tab"))
#' pz_expect_focused(page, target = "#task_title")
#' pz_close(page)
#'
#' @inheritSection paparazzi-actions Acting on the page
#'
#' @export
pz_act_press <- function(ctx, key, ..., show_keys = NULL) {
  check_context(ctx)
  check_dots_empty()
  record_pre_action_loader(ctx)
  check_character(key)
  show_keys <- show_keys %||% ctx_stage(ctx)$show_keys
  show_keys <- arg_match(show_keys, c("none", "words", "mac", "both"))

  session <- ctx$page$session
  timeout <- ctx$page$default_timeout
  mod <- NULL
  mac <- FALSE
  if (any(grepl("(^|\\+)(mod|meta|alt|control)\\+", key, ignore.case = TRUE))) {
    mac <- isTRUE(pz_evaluate(
      ctx,
      "/^mac/i.test(navigator.userAgentData?.platform || navigator.platform || '')"
    ))
    mod <- if (mac) "Meta" else "Control"
  }
  rec <- page_recorder(ctx$page)
  showing <- !is.null(rec) &&
    isTRUE(rec$active) &&
    !isTRUE(rec$paused) &&
    show_keys != "none"
  if (showing) {
    if (identical(rec$format, "gif")) {
      rlang::check_installed("av", reason = "to show keystrokes in GIFs.")
    }
    started <- rec_vt(rec)
    pressed <- vector("list", length(key))
  }
  for (i in seq_along(key)) {
    spec <- key[[i]]
    parsed <- key_parse(spec, mod = mod)
    events <- key_events(parsed, mac = mac)
    for (event in events) {
      action_cdp(
        ctx,
        "pressing keys",
        cmd = do.call(
          session$Input$dispatchKeyEvent,
          c(event, list(timeout_ = timeout))
        )
      )
    }
    if (showing) {
      pressed[[i]] <- list(spec = spec, resolved = parsed)
    }
  }
  if (showing) {
    rec$keypresses <- c(
      rec$keypresses,
      list(list(
        vt = started,
        last = rec_vt(rec),
        style = show_keys,
        font_family = ctx_stage(ctx)$annotate_font_family,
        keys = pressed
      ))
    )
  }
  stage_action_pause(ctx)
  ctx_return(ctx)
}

#' Focus an element
#'
#' Scrolls the element into view (instantly) and focuses it via the
#' browser's element focus method, so the page shows focus rings and
#' enabled-input styles exactly as a user would see them. Focus is an
#' element-state change, not an input event, so the direct method call
#' is the faithful implementation (Playwright does the same).
#'
#' @inheritParams pz_act_click
#'
#' @return `ctx`, invisibly.
#'
#' @seealso [pz_act_blur()], [pz_act_type()]
#'
#' @examplesIf paparazzi:::examples_run()
#' page <- pz_open(pz_example("tasks"))
#' page |> pz_act_focus("#task_title")
#' pz_expect_focused(page, target = "#task_title")
#' pz_close(page)
#'
#' @inheritSection paparazzi-actions Acting on the page
#'
#' @export
pz_act_focus <- function(ctx, target = NULL, ...) {
  check_context(ctx)
  check_dots_empty()
  record_pre_action_loader(ctx)
  els <- action_elements(ctx, target)
  el_scroll_into_view(els)
  els_values_flat(
    els,
    "function() { if (this.length) this[0].focus(); }"
  )
  stage_action_pause(ctx)
  ctx_return(ctx)
}

#' Blur the focused element
#'
#' Removes focus from the current scope's element, or at the root
#' context from whatever element currently has focus (`document
#' .activeElement`). A no-op when the body is focused. Useful to clear
#' focus rings before a screenshot.
#'
#' @inheritParams pz_act_click
#'
#' @return `ctx`, invisibly.
#'
#' @seealso [pz_act_focus()]
#'
#' @examplesIf paparazzi:::examples_run()
#' page <- pz_open(pz_example("tasks"))
#' page |> pz_act_focus("#task_title")
#'
#' # Remove the focus ring, e.g. before a screenshot
#' page |> pz_act_blur()
#' pz_expect_focused(page, target = "#task_title", not = TRUE)
#' pz_close(page)
#'
#' @inheritSection paparazzi-actions Acting on the page
#'
#' @export
pz_act_blur <- function(ctx, ...) {
  check_context(ctx)
  check_dots_empty()
  record_pre_action_loader(ctx)
  scoped <- scope_connected(ctx)
  if (!is.null(scoped)) {
    check_scope_single(scoped)
    els_values_flat(
      scoped,
      "function() { if (this.length) this[0].blur(); }"
    )
  } else {
    action_cdp(
      ctx,
      "blurring",
      "the focused element",
      cmd = ctx$page$session$Runtime$evaluate(
        "document.activeElement.blur()",
        returnByValue = TRUE,
        timeout_ = ctx$page$default_timeout
      )
    )
  }
  stage_action_pause(ctx)
  ctx_return(ctx)
}

#' Set the value of a form control
#'
#' Auto-waits for a match, then sets the value instantly -- never staged
#' as typing, even while recording -- and dispatches `input` and
#' `change`, so the page reacts exactly as if a user had made the edit.
#' Framework-controlled inputs (React and friends) notice the change:
#' the value is assigned through the browser's native value setter, not
#' the instance-level property those frameworks intercept.
#'
#' Covers text inputs and textareas (clear with `pz_set_value(ctx, "")`),
#' native `<select>` elements (matched by option `value`), checkboxes
#' and radios (`TRUE`/`FALSE`; a radio set to `TRUE` unchecks the others
#' in its group), and range, date, and number inputs. A contenteditable
#' element (plain or framework-driven, e.g. ProseMirror) has its
#' content replaced in one step.
#'
#' @inheritParams pz_act_click
#' @param value A string (most controls), a number (range, number), or
#'   `TRUE`/`FALSE` (checkboxes, radios).
#'
#' @return `ctx`, invisibly.
#'
#' @seealso [pz_act_type()] for visible, keystroke-by-keystroke input and
#'   [pz_set_files()].
#'
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' page <- pz_open(pz_example("tasks"))
#' page |>
#'   pz_set_value("Buy milk", target = "#task_title") |>
#'   pz_set_value("high", target = "#task_priority") |>
#'   pz_set_value(TRUE, target = "#task_urgent")
#' pz_get_value(page, target = list("#task_title", "#task_priority"))
#' pz_expect_checked(page, target = "#task_urgent")
#'
#' # An empty string clears a text input
#' page |> pz_set_value("", target = "#task_title")
#' pz_expect_enabled(page, target = "#add_task", not = TRUE)
#' pz_close(page)
#'
#' @export
pz_set_value <- function(ctx, value, ..., target = NULL) {
  check_context(ctx)
  check_dots_empty()
  record_pre_action_loader(ctx)
  arg <- set_value_argument(value)

  els <- action_elements(ctx, target)
  el_scroll_into_view(els)

  res <- els_values(
    els,
    set_value_js,
    args = list(list(value = arg)),
    doing = "working with"
  )
  if (identical(res$status, "contenteditable")) {
    els_values_flat(els, select_all_js)
    insert_text(ctx, els$description, arg$text)
    return(ctx_return(ctx))
  }
  if (!identical(res$status, "ok")) {
    cli::cli_abort(
      c(res$message, i = "Target: {els$description}"),
      class = "paparazzi_error_value"
    )
  }
  ctx_return(ctx)
}

#' Attach files to a file input
#'
#' Auto-waits for a match, then sets the input's files to the given
#' local files through the browser's own file-input channel, so the
#' input's `FileList` holds the real names, sizes, and contents, and
#' `change` fires exactly as if the files had been picked in a dialog.
#'
#' @inheritParams pz_act_click
#' @param files A character vector of paths to existing local files.
#'
#' @return `ctx`, invisibly.
#'
#' @seealso [pz_set_value()]
#'
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' notes <- file.path(tempdir(), "meeting-notes.txt")
#' writeLines("Agenda: plants, parcel, passport", notes)
#'
#' page <- pz_open(pz_example("tasks"))
#' page |> pz_set_files(notes, target = "#attachment")
#' pz_get_text(page, target = "#attachment_name")
#' pz_close(page)
#'
#' @export
pz_set_files <- function(ctx, files, ..., target = NULL) {
  check_context(ctx)
  check_dots_empty()
  record_pre_action_loader(ctx)
  files <- check_file_paths(files)

  els <- action_elements(ctx, target)
  el_scroll_into_view(els)
  if (
    !isTRUE(els_values_flat(
      els,
      "function() { const el = this[0]; return el.tagName === 'INPUT' && el.type === 'file'; }"
    ))
  ) {
    cli::cli_abort(
      c("Target is not a file input.", i = "Target: {els$description}"),
      class = "paparazzi_error_value"
    )
  }

  el_object_id <- els_first_object_id(els)
  withr::defer(try(
    els$page$session$Runtime$releaseObject(
      el_object_id,
      timeout_ = els$page$default_timeout
    ),
    silent = TRUE
  ))
  action_cdp(
    ctx,
    "setting files on",
    els$description,
    cmd = ctx$page$session$DOM$setFileInputFiles(
      # A single path must stay a one-element array in the CDP payload.
      as.list(files),
      objectId = el_object_id,
      timeout_ = ctx$page$default_timeout
    )
  )
  ctx_return(ctx)
}

#' Select text inside an element
#'
#' Auto-waits for a match, then highlights the exact `text` inside it.
#' Typing afterwards replaces the selection -- call [pz_act_type()] with
#' `target = NULL`, which inserts into whatever has focus.
#'
#' paparazzi selects text differently depending on the target:
#'
#' * **Form values.** In an `<input>` or `<textarea>`, paparazzi focuses the
#'   control and selects the first occurrence of `text` in its value. The
#'   value isn't part of the page's DOM text, so this selection is separate
#'   from the window selection. A masked password value matches on the real
#'   value, and a textarea value can span lines. Input types that can't hold
#'   a selection, such as `email` and `number`, raise an error.
#' * **DOM text.** In other elements, paparazzi finds the substring among the
#'   element's text nodes and sets the page's real window selection, even
#'   when the match spans inline tags such as `<em>` and `<strong>`. A static
#'   target isn't focused.
#' * **Contenteditable text.** This is selected like DOM text, but the target
#'   is also focused, because that focus is where typing lands.
#'
#' While recording with a visible cursor, paparazzi animates a drag
#' across DOM or contenteditable text, then sets the exact selection with
#' the browser's Range API. The drag sends real mouse-move events, which can
#' trigger page hover effects such as tooltips or hover menus. A form value
#' has no text geometry to drag across, so paparazzi moves the cursor to the
#' control and selects the text there without a drag. Outside a recording,
#' selection is instant and leaves the cursor where it was, without sending
#' mouse-move events.
#'
#' To select a control's entire value, press `Mod+a` with [pz_act_press()]
#' after focusing it.
#'
#' @inheritParams pz_act_click
#' @param text A string to select. Must appear exactly in the element,
#'   across tags if needed; not found is an error.
#' @param target A CSS selector string, a [pz_loc()] spec, or a list of
#'   specs (a union matching any of them). `NULL` uses the current
#'   scope; at the root context a target is required.
#'
#' @return `ctx`, invisibly.
#'
#' @seealso [pz_act_type()], [pz_set_value()]
#'
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' page <- pz_open(pz_example("tasks"))
#'
#' # Typing replaces the selection
#' page |>
#'   pz_find(pz_loc(".task", match = pz_regex("Renew passport"))) |>
#'   pz_act_click(".task-edit") |>
#'   pz_find(".task-title") |>
#'   pz_act_select_text("passport") |>
#'   pz_act_type("driving licence") |>
#'   pz_act_press("Enter") |>
#'   pz_get_text()
#' pz_close(page)
#'
#' @inheritSection paparazzi-actions Acting on the page
#'
#' @export
pz_act_select_text <- function(ctx, text, ..., target = NULL) {
  check_context(ctx)
  check_dots_empty()
  record_pre_action_loader(ctx)
  check_string(text)
  if (!nzchar(text)) {
    cli::cli_abort(
      "{.arg text} can't be empty.",
      class = "paparazzi_error_input"
    )
  }

  els <- action_elements(ctx, target)
  el_scroll_into_view(els)
  staged <- recorder_active(ctx$page) && cursor_visible(ctx)

  res <- els_values(
    els,
    select_text_js,
    args = list(list(value = text), list(value = !staged)),
    doing = "working with"
  )
  if (identical(res$status, "unsupported")) {
    cli::cli_abort(
      c(
        "Can't select text in {els$description}.",
        i = "Its type, {.val {res$type}}, doesn't support text selection."
      ),
      class = "paparazzi_error_text"
    )
  }
  if (!identical(res$status, "ok")) {
    cli::cli_abort(
      c(
        "No {.str {text}} in {els$description}.",
        i = "The match must contain the exact text, across tags if needed."
      ),
      class = "paparazzi_error_text"
    )
  }
  if (staged) {
    select_text_drag(ctx, els, text, res)
  } else {
    stage_follow_without_glide(ctx, action_target_rect(els))
  }
  stage_action_pause(ctx)
  ctx_return(ctx)
}

#' Scroll the page or an element into view
#'
#' @description
#' Exactly one of `target`, `by`, and `to`:
#'
#' - `target`: auto-waits for a match, then scrolls it into view
#'   (instantly outside a recording).
#' - `by = c(x, y)`: scrolls the current scope's scroll container --
#'   the scope element or its nearest scrollable ancestor, or the page
#'   itself at the root context -- by that many pixels.
#' - `to`: scrolls that same container to an edge or corner from the
#'   direction vocabulary: `"top"`, `"bottom"`, `"left"`, `"right"`,
#'   the four corners, or `"center"` (e.g. `"bottom"` scrolls to the
#'   end; `"top right"` to the top-right corner).
#'
#' Scrolling is instant outside a recording; while recording it is
#' staged as real mouse wheel events with the cursor over the
#' container, so the video shows the scroll. Wheel scrolling is
#' best-effort: if the page swallows the events, the instant scroll
#' still guarantees the final position.
#'
#' @inheritParams pz_act_click
#' @param target A CSS selector string, a [pz_loc()] spec, or a list of
#'   specs (a union matching any of them). Scrolled into view. `NULL`
#'   disables the element-target mode; use `by` or `to` instead.
#' @param by Offset in pixels, `c(x, y)` (or a single number for both
#'   axes). `NULL` disables the offset mode.
#' @param to A direction string: the sides, the four corners, or
#'   `"center"`. `NULL` disables the direction mode.
#' @param duration Seconds per staged wheel scroll; `NULL` computes the
#'   time from the scroll distance and `cursor_speed` in [pz_stage()].
#'   Applies only while recording, including `target` and any scroll
#'   needed to bring a scoped container into view. Use 0 to scroll
#'   instantly without wheel animation.
#'
#' @return `ctx`, invisibly.
#'
#' @seealso [pz_find()], [pz_act_click()]
#'
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' page <- pz_open(pz_example("tasks"), height = 600)
#'
#' # With a target, scroll it into view
#' page |> pz_act_scroll("#toggle_help")
#' pz_expect_in_viewport(page, target = "#toggle_help")
#'
#' # With `to` or `by`, scroll the current scope's container: here the list
#' page |>
#'   pz_find(".task-list") |>
#'   pz_act_scroll(to = "bottom")
#' pz_expect_in_viewport(page, target = pz_loc(".task", which = "last"))
#'
#' # At the root, the container is the page itself
#' page |> pz_act_scroll(to = "top")
#' pz_evaluate(page, "window.scrollY")
#' pz_close(page)
#'
#' @inheritSection paparazzi-actions Acting on the page
#'
#' @export
pz_act_scroll <- function(
  ctx,
  target = NULL,
  ...,
  by = NULL,
  to = NULL,
  duration = NULL
) {
  check_context(ctx)
  check_dots_empty()
  check_number_decimal(
    duration,
    min = 0,
    allow_null = TRUE,
    allow_infinite = FALSE
  )
  record_pre_action_loader(ctx)
  modes <- c(target = !is.null(target), by = !is.null(by), to = !is.null(to))
  if (sum(modes) != 1L) {
    cli::cli_abort(
      "Supply exactly one of {.arg target}, {.arg by}, or {.arg to}.",
      class = "paparazzi_error_input"
    )
  }

  if (!is.null(target)) {
    els <- action_elements(ctx, target)
    stage_scroll_into_view(ctx, els, duration = duration)
    stage_action_pause(ctx)
    return(ctx_return(ctx))
  }

  by <- if (!is.null(by)) check_offset(by, arg = "by") else NULL
  to <- if (!is.null(to)) parse_direction(to, arg = "to") else NULL
  scoped <- scope_connected(ctx)
  if (!is.null(scoped)) {
    check_scope_single(scoped)
  }
  if (recorder_active(ctx$page) && !isTRUE(duration == 0)) {
    scroll_staged(ctx, scoped, by, to, duration = duration)
    stage_action_pause(ctx)
    return(ctx_return(ctx))
  }
  if (!is.null(scoped)) {
    arg <- if (!is.null(by)) {
      list(by = as.list(as.double(by)))
    } else {
      list(to = as.list(to))
    }
    els_values(
      scoped,
      scroll_apply_js,
      args = list(list(value = arg)),
      doing = "working with"
    )
  } else {
    res <- action_cdp(
      ctx,
      "scrolling",
      cmd = ctx$page$session$Runtime$evaluate(
        paste0(
          "(",
          scroll_apply_js,
          ").call([], ",
          scroll_arg_json(by, to),
          ")"
        ),
        returnByValue = TRUE,
        timeout_ = ctx$page$default_timeout
      )
    )
    cdp_check_exception(res, "scrolling")
  }
  stage_action_pause(ctx)
  ctx_return(ctx)
}

#' Drag an element to another element or by an offset
#'
#' @description
#' Auto-waits for the source to be actionable: stable, visible, non-empty,
#' and receiving pointer events at its center (not covered by another
#' element). With `to`, paparazzi also waits for the destination to be
#' actionable, then checks again after bringing the source into view: the
#' destination must still be stable, visible, and able to receive the drop at
#' its center. It then drags with real mouse input: press at the source's center,
#' move to the destination, release. When the source is a
#' real HTML5 drag source (`draggable`, including inherited
#' `draggable` or the image/`<a href>` defaults), the drag runs through
#' the browser's drag pipeline instead: the press and move start a
#' genuine `dragstart` (so `dataTransfer` holds whatever the page put
#' there), and the drop is delivered to the destination as trusted
#' `dragenter`/`dragover`/`drop` events with that payload.
#'
#' While recording, the staging ([pz_stage()]) shows the press at the
#' source and glides the cursor while holding from the source to the
#' destination, streaming the path's real input events (held moves, or
#' `dragenter`/`dragover` on the HTML5 path) along the glide, so
#' pointer-following content tracks the cursor and intermediate
#' elements see the drag pass. The drop lands as the cursor arrives.
#' On the HTML5 path the carry runs between the page's `dragstart` and
#' the replayed `drop`, so `dragstart` styling stays visible through
#' the carry, and the real pointer stays by the source until the
#' release, so the destination shows no hover during the carry.
#'
#' `to` names the element to drop onto; `by = c(x, y)` drops at that
#' offset in pixels from the source's center. Supply exactly one.
#'
#' @inheritParams pz_act_click
#' @param target A CSS selector string, a [pz_loc()] spec, or a list of
#'   specs (a union matching any of them). The drag source. Unlike most
#'   actions it is always required.
#' @param to A CSS selector string, a [pz_loc()] spec, or a list of
#'   specs (a union matching any of them): the drop target. `NULL` omits
#'   the absolute destination. Supply exactly one of `to` or `by`.
#' @param by Offset in pixels from the source's center, `c(x, y)` (or a
#'   single number for both axes). `NULL` disables the offset mode.
#' @param preview Whether to show a static source image during recorded HTML5
#'   drags and a brief post-drop settling animation. Must be named.
#'
#' @return `ctx`, invisibly.
#'
#' @section Drag preview:
#' With `preview = TRUE`, paparazzi carries a static image of the HTML5 drag
#' source during an active, unpaused recording with a visible cursor. Paparazzi
#' captures the image before `dragstart` styling; a handle inside a draggable
#' element previews that element. After the drop, the image briefly settles to
#' the same source node's new bounds if it survives with a supported, unchanged
#' size. Paparazzi never hides or replaces the page's source. The preview is not
#' the browser's native drag image and does not reproduce custom
#' `DataTransfer.setDragImage()` feedback.
#'
#' Paparazzi disables the optional preview with a warning in these cases. The
#' drag continues without the preview.
#'
#' * **Unreadable stylesheets**, often on `file://` pages: open the page over
#'   HTTP. [pz_open()] serves local `.html` paths over HTTP when httpuv is
#'   installed and loads. You can also serve the page with [pz_serve_static()]
#'   and open the server handle with `pz_open()`. Cross-origin stylesheets must
#'   also allow the browser to read their rules.
#' * **Iframes or SVG `<use>` references in the source**: use a source without
#'   these references; they can copy content outside the source subtree.
#' * **Unsupported CSS rule groups, imported stylesheets, or font sources**:
#'   move rules out of unsupported groups or imports and embed font sources as
#'   data URLs in `@font-face` rules. Registered fonts also need a readable embedded
#'   CSS representation.
#' * **Source-related or overlapping paparazzi redactions, or uncertain
#'   redaction state**: keep redactions separate from the source or turn off the
#'   preview. Paparazzi permits capture only when it can verify that redactions
#'   are separate; do not remove redactions from sensitive content for a preview.
#' * **Unsupported source geometry or content**: use a source without transforms,
#'   filters, clipping, overflowing content, shadow DOM, or generated content.
#'   Fixed or sticky descendants and out-of-box positioned content are also
#'   unsupported.
#'
#' Other preview failures report the underlying error message. Use
#' `preview = FALSE` to turn off capture, carry imagery, and settling.
#' Unrecorded, paused, hidden-cursor, and ordinary mouse drags do no preview work.
#'
#' @seealso [pz_act_click()], [pz_act_hover()]
#'
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' page <- pz_open(pz_example("tasks"))
#' pz_get_text(page, target = ".task-title")
#'
#' # The tasks are HTML5 drag sources; drop "Water the plants" on the first task
#' page |>
#'   pz_act_drag(
#'     pz_loc(".task", match = pz_regex("plants")),
#'     to = pz_loc(".task", which = "first")
#'   )
#' pz_get_text(page, target = ".task-title")
#' pz_close(page)
#'
#' @inheritSection paparazzi-actions Acting on the page
#'
#' @export
pz_act_drag <- function(
  ctx,
  target,
  to = NULL,
  ...,
  by = NULL,
  preview = TRUE
) {
  check_context(ctx)
  check_dots_empty()
  check_bool(preview)
  record_pre_action_loader(ctx)
  to_dest <- !is.null(to)
  by_offset <- !is.null(by)
  if (!to_dest && !by_offset) {
    cli::cli_abort(
      "Supply {.arg to} or {.arg by}.",
      class = "paparazzi_error_input"
    )
  }
  if (to_dest && by_offset) {
    cli::cli_abort(
      "Supply either {.arg to} or {.arg by}, not both.",
      class = "paparazzi_error_input"
    )
  }

  els <- action_elements(ctx, target)

  if (!to_dest) {
    from <- el_pointer_point(ctx, els)
    offset <- check_offset(by, arg = "by")
    to_point <- c(
      x = from[["x"]] + offset[[1]],
      y = from[["y"]] + offset[[2]]
    )
  } else {
    dest <- loc_resolve(ctx, to, multiple = "error")
    withr::defer(release_elements(dest))
    points <- drag_destination_points(ctx, els, dest)
    from <- points$from
    to_point <- points$to
  }

  if (isTRUE(els_values_flat(els, draggable_js))) {
    drag_html5(ctx, els, from, to_point, preview = preview)
  } else {
    dispatch_mouse_drag(
      ctx,
      "dragging",
      els$description,
      from,
      to_point
    )
  }
  stage_action_pause(ctx)
  ctx_return(ctx)
}

drag_destination_points <- function(ctx, source, dest, call = caller_env()) {
  el_actionable_point(ctx, dest, call = call)
  from <- el_pointer_point(ctx, source, call = call)
  probe <- NULL
  pz_poll(
    fn = function() {
      probe <<- els_values(dest, dest_point_js, await = TRUE, call = call)
      isTRUE(probe$stable)
    },
    timeout = ctx$page$default_timeout,
    loop = ctx$page$child_loop,
    what = paste0(
      "the drag destination ",
      dest$description,
      " to be stable after bringing the source into view"
    ),
    detail = function() unstable_detail(probe$frames),
    call = call
  )
  if (isTRUE(probe$visible) && probe$width > 0 && probe$height > 0) {
    drop <- c(
      x = probe$x + probe$width / 2,
      y = probe$y + probe$height / 2
    )
    if (
      drop[[1]] < 0 ||
        drop[[1]] > probe$viewportWidth ||
        drop[[2]] < 0 ||
        drop[[2]] > probe$viewportHeight
    ) {
      cli::cli_abort(
        c(
          "The drag destination is outside the viewport after bringing the source into view.",
          i = "Both endpoints must be visible at once, like a real drag; scroll or scope so they are."
        ),
        class = "paparazzi_error_target",
        call = call
      )
    }
    if (!is.null(probe$blocker)) {
      blocker_name <- format_pointer_blocker(probe$blocker)
      cli::cli_abort(
        c(
          "The drag destination {dest$description} does not receive pointer events at its center after bringing the source into view; blocked by {blocker_name}.",
          i = "Both endpoints must be visible at once, like a real drag; scroll or scope so they are."
        ),
        class = c("paparazzi_error_obstructed", "paparazzi_error_target"),
        call = call
      )
    }
  } else {
    cli::cli_abort(
      c(
        "The drag destination is no longer visible with a non-empty box after bringing the source into view.",
        i = "Both endpoints must stay actionable at once, like a real drag; scroll or scope so they do."
      ),
      class = "paparazzi_error_target",
      call = call
    )
  }
  list(from = from, to = drop)
}

record_pre_action_loader <- function(ctx) {
  ctx$page$pre_action_loader <-
    ctx$page$session$Page$getFrameTree(
      timeout_ = ctx$page$default_timeout
    )$frameTree$frame$loaderId
}

action_elements <- function(ctx, target, frame = caller_env()) {
  if (is.null(target)) {
    scoped <- scope_connected(ctx, call = frame)
    if (is.null(scoped)) {
      cli::cli_abort(
        c(
          "{.arg target} is needed at the root context.",
          i = "Pass a CSS selector or a {.fn pz_loc} spec."
        ),
        class = "paparazzi_error_target",
        call = frame
      )
    }
    check_scope_single(scoped, call = frame)
    return(scoped)
  }
  els <- loc_resolve(ctx, target, multiple = "error", call = frame)
  withr::defer(release_elements(els), envir = frame)
  els
}

pointer_blocker_js <- "const pointerBlocker = (target, x, y) => {
  let hit = document.elementFromPoint(x, y);
  while (hit && hit.shadowRoot) {
    const inner = hit.shadowRoot.elementFromPoint(x, y);
    if (!inner || inner === hit) break;
    hit = inner;
  }
  for (let node = hit; node; node = node.parentNode || node.host) {
    if (node === target) return null;
  }
  return hit ? {
    tag: hit.tagName.toLowerCase(),
    id: hit.id,
    classes: Array.from(hit.classList)
  } : { tag: '', id: '', classes: [] };
};"

# Stable means the same bounding box in two consecutive animation frames,
# Playwright's definition; the box includes ancestor transforms. Chrome
# pauses or throttles animation frames in a background tab or an occluded
# window, so each frame wait races a short timer. When frames don't arrive,
# the two boxes are taken a timer tick apart instead, and `frames: false`
# tells the R side that the probe fell back. The timer only bounds the
# wait; a rendering page settles on frames, never on elapsed time.
stable_rect_js <- "const stableRect = async (el) => {
  let frames = true;
  const frame = () => new Promise((resolve) => {
    const timer = setTimeout(() => {
      frames = false;
      resolve();
    }, 100);
    requestAnimationFrame(() => {
      clearTimeout(timer);
      resolve();
    });
  });
  await frame();
  const a = el.getBoundingClientRect();
  await frame();
  const r = el.getBoundingClientRect();
  const stable = a.x === r.x && a.y === r.y &&
    a.width === r.width && a.height === r.height;
  return { r, stable, frames };
};"

unstable_detail <- function(frames) {
  if (isFALSE(frames)) {
    paste(
      "The page isn't producing animation frames (a background tab or",
      "occluded window?), so paparazzi compared the box between timer",
      "ticks, and it was still moving."
    )
  } else {
    "Its bounding box was still moving between animation frames."
  }
}

pointer_actionable_js <- paste0(
  "async function() {\n",
  pointer_blocker_js,
  stable_rect_js,
  "
  if (!this.length) return { status: 'unavailable' };
  const el = this[0];
  const { r, stable, frames } = await stableRect(el);
  if (!stable) return { status: 'unstable', frames };
  if (!el.checkVisibility({ checkVisibilityCSS: true }) ||
      r.width <= 0 || r.height <= 0) return { status: 'unavailable' };
  const x = r.x + r.width / 2;
  const y = r.y + r.height / 2;
  const blocker = pointerBlocker(el, x, y);
  return blocker ? { status: 'blocked', blocker } : { status: 'ok', x, y };
}"
)

format_pointer_blocker <- function(blocker) {
  if (!nzchar(blocker$tag)) {
    return("<none>")
  }
  classes <- unlist(blocker$classes, use.names = FALSE)
  paste0(
    blocker$tag,
    if (nzchar(blocker$id)) paste0("#", blocker$id),
    if (length(classes)) paste0(".", classes, collapse = "")
  )
}

el_pointer_point <- function(ctx, els, call = caller_env()) {
  el_actionable_point(
    ctx,
    els,
    stage = function(point) {
      attr(point, "rect") <- action_target_rect(els, call = call)
      attr(point, "camera_follow") <- TRUE
      stage_move_cursor(ctx, point)
      point
    },
    call = call
  )
}

action_target_rect <- function(els, call = caller_env()) {
  rects <- el_rects(els, call = call)
  c(
    x = rects$x[[1]],
    y = rects$y[[1]],
    width = rects$width[[1]],
    height = rects$height[[1]]
  )
}

select_text_drag <- function(ctx, els, text, range) {
  withr::defer({
    if (isTRUE(page_cursor(ctx$page)$pressed)) {
      try(cursor_press(ctx, FALSE), silent = TRUE)
    }
    # Hover handlers can replace text nodes during the drag.
    selected <- els_values(
      els,
      select_text_js,
      args = list(list(value = text)),
      doing = "working with"
    )
    if (!identical(selected$status, "ok")) {
      cli::cli_abort(
        c(
          "Can't finish selecting {.str {text}} in {els$description}.",
          i = "The target must still be attached and contain the exact text."
        ),
        class = "paparazzi_error_text"
      )
    }
  })
  rect <- action_target_rect(els)
  if (isTRUE(range$form)) {
    # A form value has no text geometry to drag across; the cursor rests on
    # the control and the deferred call sets the selection.
    center <- c(
      x = rect[["x"]] + rect[["width"]] / 2,
      y = rect[["y"]] + rect[["height"]] / 2
    )
    attr(center, "rect") <- rect
    attr(center, "camera_follow") <- TRUE
    stage_move_cursor(ctx, center)
    return(ctx_return(ctx))
  }
  stage_follow_without_glide(ctx, rect)
  if (is.null(range$from) || is.null(range$to)) {
    return(ctx_return(ctx))
  }
  from <- structure(c(x = range$from$x, y = range$from$y), rect = rect)
  to <- c(x = range$to$x, y = range$to$y)
  stage_move_cursor(ctx, from)
  dispatch_mouse(
    ctx,
    "selecting text in",
    els$description,
    "mouseMoved",
    from,
    button = "none",
    buttons = 0,
    clickCount = 0
  )
  pump_loop(ctx$page$child_loop, 0.15)
  cursor_press(ctx, TRUE)
  pump_loop(ctx$page$child_loop, 0.16)
  stage_drag_carry(ctx, from, to, function(point) {
    dispatch_mouse(
      ctx,
      "selecting text in",
      els$description,
      "mouseMoved",
      point,
      button = "none",
      buttons = 0,
      clickCount = 0
    )
  })
  dispatch_mouse(
    ctx,
    "selecting text in",
    els$description,
    "mouseMoved",
    to,
    button = "none",
    buttons = 0,
    clickCount = 0
  )
  cursor_press(ctx, FALSE)
  pump_loop(ctx$page$child_loop, 0.2)
  ctx_return(ctx)
}

# `stage` moves the cursor (and camera) to the actionable point and returns
# the point it staged. Staging can glide for a while when recording, so the
# target is probed again after it; a point that moved in the meantime
# retries within the same timeout.
el_actionable_point <- function(ctx, els, stage = NULL, call = caller_env()) {
  point <- NULL
  blocker <- NULL
  unstable <- FALSE
  frames <- TRUE
  timeout <- ctx$page$default_timeout
  probe_point <- function() {
    probe <- els_values(els, pointer_actionable_js, await = TRUE, call = call)
    blocker <<- if (identical(probe$status, "blocked")) probe$blocker
    unstable <<- identical(probe$status, "unstable")
    frames <<- probe$frames
    if (!identical(probe$status, "ok")) {
      return(NULL)
    }
    c(x = probe$x, y = probe$y)
  }
  tryCatch(
    pz_poll(
      fn = function() {
        stage_scroll_into_view(ctx, els, call = call)
        found <- probe_point()
        if (is.null(found)) {
          return(FALSE)
        }
        if (!is.null(stage)) {
          staged <- stage(found)
          if (recorder_active(ctx$page) && !identical(probe_point(), found)) {
            return(FALSE)
          }
          found <- staged
        }
        point <<- found
        TRUE
      },
      timeout = timeout,
      loop = ctx$page$child_loop,
      what = paste0(
        els$description,
        " to be stable, visible with a non-empty box, and receive pointer events"
      ),
      detail = function() {
        if (unstable) {
          unstable_detail(frames)
        }
      },
      call = call
    ),
    paparazzi_error_timeout = function(e) {
      if (is.null(blocker)) {
        stop(e)
      }
      blocker_name <- format_pointer_blocker(blocker)
      cli::cli_abort(
        "Timed out after {timeout}s waiting for {els$description} to receive pointer events; blocked by {blocker_name}.",
        class = c("paparazzi_error_obstructed", "paparazzi_error_timeout"),
        call = call
      )
    }
  )
  point
}

action_cdp <- function(ctx, action, target = NULL, cmd, call = caller_env()) {
  cdp_call(
    cmd,
    ctx$page$default_timeout,
    doing = paste(c(action, target), collapse = " "),
    call = call
  )
}

dispatch_mouse <- function(
  ctx,
  action,
  target,
  type,
  point,
  button,
  buttons,
  clickCount,
  call = caller_env()
) {
  action_cdp(
    ctx,
    action = action,
    target = target,
    call = call,
    cmd = ctx$page$session$Input$dispatchMouseEvent(
      type = type,
      x = point[["x"]],
      y = point[["y"]],
      button = button,
      buttons = buttons,
      clickCount = clickCount,
      pointerType = "mouse",
      timeout_ = ctx$page$default_timeout
    )
  )
}

dispatch_click <- function(
  ctx,
  action,
  target,
  point,
  effect = "press",
  effect_color = NULL,
  call = caller_env()
) {
  dispatch_mouse(
    ctx,
    action,
    target,
    "mouseMoved",
    point,
    button = "none",
    buttons = 0,
    clickCount = 0,
    call = call
  )
  staged <- recorder_active(ctx$page) && cursor_visible(ctx)
  if (staged) {
    pump_loop(ctx$page$child_loop, 0.15)
    if (identical(effect, "press")) {
      cursor_press(ctx, TRUE)
    } else if (identical(effect, "ring")) {
      cursor_ring(ctx, point, effect_color)
    }
    pump_loop(ctx$page$child_loop, 0.16)
  }
  dispatch_mouse(
    ctx,
    action,
    target,
    "mousePressed",
    point,
    button = "left",
    buttons = 1,
    clickCount = 1,
    call = call
  )
  dispatch_mouse(
    ctx,
    action,
    target,
    "mouseReleased",
    point,
    button = "left",
    buttons = 0,
    clickCount = 1,
    call = call
  )
  if (staged) {
    if (identical(effect, "press")) {
      cursor_press(ctx, FALSE)
    }
    pump_loop(
      ctx$page$child_loop,
      if (identical(effect, "ring")) 0.45 else 0.2
    )
  }
}

insert_text <- function(ctx, target, text, call = caller_env()) {
  page <- ctx$page
  stage <- ctx_stage(ctx)
  if (
    recorder_active(page) &&
      identical(stage$typing, "natural") &&
      nchar(text) > 1L
  ) {
    chars <- strsplit(text, "", fixed = TRUE)[[1]]
    for (char in chars) {
      insert_text_once(ctx, target, char, call = call)
      delay <- stats::runif(1L, 0.5, 1.5) / stage$typing_speed
      pump_loop(page$child_loop, delay, interval = min(delay, 0.03))
    }
    return(ctx_return(ctx))
  }
  insert_text_once(ctx, target, text, call = call)
}

insert_text_once <- function(ctx, target, text, call = caller_env()) {
  action_cdp(
    ctx,
    "typing into",
    target,
    call = call,
    cmd = ctx$page$session$Input$insertText(
      text,
      timeout_ = ctx$page$default_timeout
    )
  )
}

focus_held_selection_js <- "function() {
  const el = this[0];
  if (!el) {
    return false;
  }
  // A selected form value isn't a window selection, so ask the control.
  const field = document.activeElement;
  if (field && (field.tagName === 'INPUT' || field.tagName === 'TEXTAREA') &&
      el.contains(field) && field.selectionStart !== field.selectionEnd) {
    return true;
  }
  const sel = window.getSelection();
  if (!sel || sel.rangeCount === 0 || sel.isCollapsed) {
    return false;
  }
  const range = sel.getRangeAt(0);
  if (!el.contains(range.commonAncestorContainer)) {
    return false;
  }
  if (el.isContentEditable) {
    el.focus();
    return true;
  }
  const host = document.activeElement;
  if (!host || !host.isContentEditable || !el.contains(host) ||
      (host.parentElement && host.parentElement.isContentEditable) ||
      !host.contains(range.commonAncestorContainer)) {
    return false;
  }
  for (const island of host.querySelectorAll('[contenteditable]')) {
    if (!island.isContentEditable && range.intersectsNode(island)) {
      return false;
    }
  }
  return true;
}"

set_value_argument <- function(value, call = caller_env()) {
  if (!is.character(value) && !is.numeric(value) && !is.logical(value)) {
    stop_input_type(
      value,
      "a string, a number, or TRUE/FALSE",
      arg = "value",
      call = call
    )
  }
  if (length(value) != 1L) {
    cli::cli_abort(
      "{.arg value} must be a single string, number, or TRUE/FALSE.",
      class = "paparazzi_error_input",
      call = call
    )
  }
  if (anyNA(value)) {
    cli::cli_abort(
      "{.arg value} can't be `NA`.",
      class = "paparazzi_error_input",
      call = call
    )
  }
  if (is.logical(value)) {
    list(kind = "checked", checked = value, text = "")
  } else {
    list(kind = "text", checked = FALSE, text = as.character(value))
  }
}

els_first_object_id <- function(els, call = caller_env()) {
  timeout <- els$page$default_timeout
  res <- cdp_call(
    els$page$session$Runtime$callFunctionOn(
      "function() { return this[0]; }",
      objectId = els$object_id,
      returnByValue = FALSE,
      timeout_ = timeout
    ),
    timeout,
    paste("working with elements matching", els$description),
    call = call
  )
  res$result$objectId
}

# The native prototype setters bypass instance-level value/checked
# overrides (what framework controlled inputs install), and the readback
# goes through the native getter for the same reason.
set_value_js <- "function(value) {
  const el = this[0];
  if (el.isContentEditable) {
    if (value.kind !== 'text') {
      return {
        status: 'error',
        message: 'A contenteditable element takes a string, not TRUE/FALSE.'
      };
    }
    return { status: 'contenteditable' };
  }
  const isControl =
    el.tagName === 'SELECT' || el.tagName === 'INPUT' ||
    el.tagName === 'TEXTAREA';
  if (!isControl) {
    return {
      status: 'error',
      message: 'Target is a <' + el.tagName.toLowerCase() +
        '>, not a form control or contenteditable element.'
    };
  }
  if (el.tagName === 'INPUT' && el.type === 'file') {
    return {
      status: 'error',
      message: 'A file input takes files, not a value -- use pz_set_files().'
    };
  }
  el.focus();
  const dispatch = () => {
    el.dispatchEvent(new Event('input', { bubbles: true }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
  };
  if (el.tagName === 'SELECT') {
    if (value.kind !== 'text') {
      return {
        status: 'error',
        message: 'A <select> takes an option value (a string), not TRUE/FALSE.'
      };
    }
    const has = Array.from(el.options).some((o) => o.value === value.text);
    if (!has) {
      return {
        status: 'error',
        message: 'No option with value \"' + value.text + '\".'
      };
    }
    Object.getOwnPropertyDescriptor(HTMLSelectElement.prototype, 'value')
      .set.call(el, value.text);
    dispatch();
    return { status: 'ok' };
  }
  const isCheckable = el.tagName === 'INPUT' &&
    (el.type === 'checkbox' || el.type === 'radio');
  if (isCheckable) {
    if (value.kind !== 'checked') {
      return {
        status: 'error',
        message: 'A ' + el.type + ' input takes TRUE or FALSE.'
      };
    }
    const setChecked = Object.getOwnPropertyDescriptor(
      HTMLInputElement.prototype,
      'checked'
    ).set;
    setChecked.call(el, value.checked);
    dispatch();
    return { status: 'ok' };
  }
  if (value.kind !== 'text') {
    return {
      status: 'error',
      message: 'This ' + el.tagName.toLowerCase() +
        ' takes a string (or number), not TRUE/FALSE.'
    };
  }
  const proto = el.tagName === 'TEXTAREA'
    ? HTMLTextAreaElement.prototype
    : HTMLInputElement.prototype;
  const valueProp = Object.getOwnPropertyDescriptor(proto, 'value');
  const previous = valueProp.get.call(el);
  valueProp.set.call(el, value.text);
  const kept = valueProp.get.call(el);
  if (kept !== value.text) {
    valueProp.set.call(el, previous);
    return {
      status: 'error',
      message: 'The element kept \"' + previous + '\" instead -- the browser ' +
        'rejected or clamped the value.'
    };
  }
  dispatch();
  return { status: 'ok' };
}"

# An insertText with an active selection, empty text included, deletes
# the selection.
select_all_js <- "function() {
  const el = this[0];
  el.focus();
  const range = document.createRange();
  range.selectNodeContents(el);
  const sel = window.getSelection();
  sel.removeAllRanges();
  sel.addRange(range);
}"

select_text_js <- "function(text, install = true) {
  const el = this[0];
  if (!el || !el.isConnected) {
    return { status: 'detached' };
  }
  if (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA') {
    // A form value is not in the DOM tree: select by value offsets.
    if (el.selectionStart === null) {
      return { status: 'unsupported', type: el.type };
    }
    const at = el.value.indexOf(text);
    if (at === -1) {
      return { status: 'notfound' };
    }
    if (install) {
      el.focus({ preventScroll: true });
      el.setSelectionRange(at, at + text.length, 'forward');
    }
    return { status: 'ok', form: true };
  }
  const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
  const nodes = [];
  let full = '';
  let node;
  while ((node = walker.nextNode())) {
    nodes.push({ node: node, start: full.length });
    full += node.data;
  }
  const idx = full.indexOf(text);
  if (idx === -1) {
    return { status: 'notfound' };
  }
  const end = idx + text.length;
  let startNode = null, startOffset = 0, endNode = null, endOffset = 0;
  for (const span of nodes) {
    const stop = span.start + span.node.data.length;
    if (startNode === null && idx < stop) {
      startNode = span.node;
      startOffset = idx - span.start;
    }
    if (end <= stop) {
      endNode = span.node;
      endOffset = end - span.start;
      break;
    }
  }
  const range = document.createRange();
  range.setStart(startNode, startOffset);
  range.setEnd(endNode, endOffset);
  const sel = window.getSelection();
  sel.removeAllRanges();
  if (install) {
    sel.addRange(range);
    if (el.isContentEditable) {
      el.focus();
    }
  }
  const rects = range.getClientRects();
  const first = rects[0], last = rects[rects.length - 1];
  return {
    status: 'ok',
    from: first ? { x: first.left, y: (first.top + first.bottom) / 2 } : null,
    to: last ? { x: last.right, y: (last.top + last.bottom) / 2 } : null
  };
}"

scroll_apply_js <- "function(arg) {
  const isScrollable = (e) => {
    if (e === document.scrollingElement) {
      return true;
    }
    const s = getComputedStyle(e);
    if (!/(auto|scroll)/.test(s.overflow + ' ' + s.overflowX + ' ' + s.overflowY)) {
      return false;
    }
    return e.scrollHeight > e.clientHeight || e.scrollWidth > e.clientWidth;
  };
  let container = null;
  for (let e = this.length ? this[0] : null; e; e = e.parentElement) {
    if (isScrollable(e)) {
      container = e;
      break;
    }
  }
  if (!container) {
    container = document.scrollingElement;
  }
  if (arg.by) {
    container.scrollBy({
      left: arg.by[0],
      top: arg.by[1],
      behavior: 'instant'
    });
  } else {
    const has = (t) => arg.to.includes(t);
    const center = arg.to.length === 1 && arg.to[0] === 'center';
    if (has('left') || has('right') || center) {
      const max = container.scrollWidth - container.clientWidth;
      container.scrollLeft = center ? max / 2 : has('left') ? 0 : max;
    }
    if (has('top') || has('bottom') || center) {
      const max = container.scrollHeight - container.clientHeight;
      container.scrollTop = center ? max / 2 : has('top') ? 0 : max;
    }
  }
  return [container.scrollTop, container.scrollLeft];
}"

# The root-context scroll inlines its payload: callFunctionOn arguments
# aren't available to Runtime$evaluate.
scroll_arg_json <- function(by = NULL, to = NULL) {
  arg <- if (!is.null(by)) list(by = by) else list(to = to)
  js_literal(arg, auto_unbox = FALSE, digits = NA)
}

dest_point_js <- paste0(
  "async function() {\n",
  pointer_blocker_js,
  stable_rect_js,
  "
  const el = this[0];
  const { r, stable, frames } = await stableRect(el);
  if (!stable) return { stable, frames };
  const visible = el.checkVisibility({ checkVisibilityCSS: true });
  return {
    stable, visible, x: r.x, y: r.y, width: r.width, height: r.height,
    viewportWidth: window.innerWidth, viewportHeight: window.innerHeight,
    blocker: visible && r.width > 0 && r.height > 0
      ? pointerBlocker(el, r.x + r.width / 2, r.y + r.height / 2)
      : null
  };
}"
)

# The IDL draggable property only reflects the element's own attribute,
# so inheritance needs the closest() walk; the attribute keywords are
# case-insensitive.
draggable_js <- "function() {
  const el = this[0];
  const own = el.getAttribute('draggable');
  if (own !== null && own !== '') {
    return own.toLowerCase() === 'true';
  }
  const inherited = el.closest('[draggable]');
  if (inherited) {
    return inherited.getAttribute('draggable').toLowerCase() === 'true';
  }
  return el.tagName === 'IMG' ||
    (el.tagName === 'A' && el.hasAttribute('href'));
}"

dispatch_mouse_drag <- function(
  ctx,
  action,
  target,
  from,
  to,
  call = caller_env()
) {
  staged <- recorder_active(ctx$page) && cursor_visible(ctx)
  pressed <- FALSE
  withr::defer({
    if (pressed) {
      try(
        dispatch_mouse(
          ctx,
          action,
          target,
          "mouseReleased",
          to,
          button = "left",
          buttons = 0,
          clickCount = 1,
          call = call
        ),
        silent = TRUE
      )
    }
    if (isTRUE(page_cursor(ctx$page)$pressed)) {
      try(cursor_press(ctx, FALSE), silent = TRUE)
    }
  })
  dispatch_mouse(
    ctx,
    action,
    target,
    "mouseMoved",
    from,
    button = "none",
    buttons = 0,
    clickCount = 0,
    call = call
  )
  if (staged) {
    pump_loop(ctx$page$child_loop, 0.15)
    cursor_press(ctx, TRUE)
    pump_loop(ctx$page$child_loop, 0.16)
  }
  dispatch_mouse(
    ctx,
    action,
    target,
    "mousePressed",
    from,
    button = "left",
    buttons = 1,
    clickCount = 1,
    call = call
  )
  pressed <- TRUE
  if (staged) {
    stage_drag_carry(ctx, from, to, function(point) {
      dispatch_mouse(
        ctx,
        action,
        target,
        "mouseMoved",
        point,
        button = "left",
        buttons = 1,
        clickCount = 0,
        call = call
      )
    })
  }
  dispatch_mouse(
    ctx,
    action,
    target,
    "mouseMoved",
    to,
    button = "left",
    buttons = 1,
    clickCount = 0,
    call = call
  )
  dispatch_mouse(
    ctx,
    action,
    target,
    "mouseReleased",
    to,
    button = "left",
    buttons = 0,
    clickCount = 1,
    call = call
  )
  pressed <- FALSE
  if (staged) {
    cursor_press(ctx, FALSE)
    pump_loop(ctx$page$child_loop, 0.2)
  }
}

DRAG_START_NUDGE <- 12

drag_html5 <- function(
  ctx,
  els,
  from,
  to,
  call = caller_env(),
  preview = TRUE
) {
  session <- ctx$page$session
  timeout <- ctx$page$default_timeout
  staged <- recorder_active(ctx$page) && cursor_visible(ctx)
  drag_preview <- drag_preview_create(ctx, preview)
  data <- NULL
  dereg <- session$Input$dragIntercepted(
    callback_ = function(msg) data <<- msg$data
  )
  withr::defer(try(dereg(), silent = TRUE))

  released <- FALSE
  withr::defer({
    if (!released) {
      try(
        session$Input$setInterceptDrags(enabled = FALSE, timeout_ = timeout),
        silent = TRUE
      )
      try(
        dispatch_mouse(
          ctx,
          "dragging",
          els$description,
          "mouseReleased",
          to,
          button = "left",
          buttons = 0,
          clickCount = 1,
          call = call
        ),
        silent = TRUE
      )
    }
    if (!is.null(data)) {
      cur <- page_cursor(ctx$page)
      try(
        session$Input$dispatchDragEvent(
          type = "dragCancel",
          x = cur$x %||% from[["x"]],
          y = cur$y %||% from[["y"]],
          data = data,
          timeout_ = timeout
        ),
        silent = TRUE
      )
    }
    if (isTRUE(page_cursor(ctx$page)$pressed)) {
      cur <- page_cursor(ctx$page)
      if (staged && cursor_drawn(ctx) && !is.null(cur$x) && !is.null(cur$y)) {
        try(
          cursor_apply(ctx, c(x = cur$x, y = cur$y), pressed = FALSE),
          silent = TRUE
        )
      } else {
        try(cursor_press(ctx, FALSE), silent = TRUE)
      }
    }
  })

  withr::defer(drag_preview_dispose(drag_preview))
  action_cdp(
    ctx,
    "dragging",
    els$description,
    call = call,
    cmd = session$Input$setInterceptDrags(enabled = TRUE, timeout_ = timeout)
  )
  dispatch_mouse(
    ctx,
    "dragging",
    els$description,
    "mouseMoved",
    from,
    button = "none",
    buttons = 0,
    clickCount = 0,
    call = call
  )
  drag_preview_prepare(drag_preview, els, from)
  if (staged) {
    pump_loop(ctx$page$child_loop, 0.15)
    cursor_press(ctx, TRUE)
    pump_loop(ctx$page$child_loop, 0.16)
  }
  dispatch_mouse(
    ctx,
    "dragging",
    els$description,
    "mousePressed",
    from,
    button = "left",
    buttons = 1,
    clickCount = 1,
    call = call
  )
  start_at <- to
  if (staged) {
    delta <- c(to[["x"]] - from[["x"]], to[["y"]] - from[["y"]])
    dist <- sqrt(sum(delta^2))
    start_at <- if (dist > 0) {
      from + delta / dist * min(DRAG_START_NUDGE, dist)
    } else {
      from
    }
  }
  dispatch_mouse(
    ctx,
    "dragging",
    els$description,
    "mouseMoved",
    start_at,
    button = "left",
    buttons = 1,
    clickCount = 0,
    call = call
  )
  pz_poll(
    fn = function() !is.null(data),
    timeout = timeout,
    loop = ctx$page$child_loop,
    what = paste0("the drag from ", els$description, " to start"),
    call = call
  )

  if (staged) {
    cursor_apply(ctx, from, pressed = TRUE)
    drag_preview_show(drag_preview, from)
    stage_drag_carry(ctx, from, to, function(point) {
      drag_preview_move(drag_preview, point)
      for (type in c("dragEnter", "dragOver")) {
        action_cdp(
          ctx,
          "dragging",
          els$description,
          call = call,
          cmd = session$Input$dispatchDragEvent(
            type = type,
            x = point[["x"]],
            y = point[["y"]],
            data = data,
            timeout_ = timeout
          )
        )
      }
    })
  }
  drag_preview_move(drag_preview, to)
  action_cdp(
    ctx,
    "dragging",
    els$description,
    call = call,
    cmd = session$Input$setInterceptDrags(enabled = FALSE, timeout_ = timeout)
  )
  dispatch_mouse(
    ctx,
    "dragging",
    els$description,
    "mouseReleased",
    to,
    button = "left",
    buttons = 0,
    clickCount = 1,
    call = call
  )
  released <- TRUE
  for (type in c("dragEnter", "dragOver", "drop")) {
    action_cdp(
      ctx,
      "dragging",
      els$description,
      call = call,
      cmd = session$Input$dispatchDragEvent(
        type = type,
        x = to[["x"]],
        y = to[["y"]],
        data = data,
        timeout_ = timeout
      )
    )
  }
  data <- NULL
  # The swallowed release doesn't move the page-visible pointer, so a
  # trailing unheld move to the destination settles it there.
  if (staged) {
    dispatch_mouse(
      ctx,
      "dragging",
      els$description,
      "mouseMoved",
      to,
      button = "none",
      buttons = 0,
      clickCount = 0,
      call = call
    )
    cursor_apply(ctx, to, pressed = FALSE)
    duration <- drag_preview_settle(drag_preview)
    pump_loop(ctx$page$child_loop, max(0.2, duration / 1000 + 0.05))
  }
  drag_preview_dispose(drag_preview)
}

check_file_paths <- function(files, call = caller_env()) {
  check_character(files, call = call)
  missing <- files[!file.exists(files)]
  if (length(missing) > 0L) {
    cli::cli_abort(
      "File{?s} {.file {missing}} {?doesn't/don't} exist.",
      class = "paparazzi_error_input",
      call = call
    )
  }
  dirs <- files[dir.exists(files)]
  if (length(dirs) > 0L) {
    cli::cli_abort(
      "Path{?s} {.file {dirs}} {?is a directory/are directories}, not {?a file/files}.",
      class = "paparazzi_error_input",
      call = call
    )
  }
  unname(normalizePath(files, winslash = "/", mustWork = TRUE))
}
