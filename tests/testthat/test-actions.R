# The actions fixture records real browser events into window.__pzLog:
# one entry per event, {type, id, key, mods, isTrusted, value}, with
# null for fields that don't apply. isTrusted is what separates
# CDP-dispatched input from JS-synthesized events.

log_entries <- function(page) {
  pz_evaluate(page, "window.__pzLog")
}

log_types <- function(log) {
  vapply(log, function(e) e$type, character(1))
}

# Entries for one element id, optionally narrowed to one event type.
log_ids <- function(log, id, type = NULL) {
  keep <- vapply(
    log,
    function(e) {
      identical(e$id, id) && (is.null(type) || identical(e$type, type))
    },
    logical(1)
  )
  log[keep]
}

test_that("actions use qualified targets and retain strict single-match rules", {
  page <- local_page(test_path("fixtures", "matching.html"))
  pz_evaluate(
    page,
    "document.addEventListener('click', el => { window.matchingClick = {id: el.target.id, trusted: el.isTrusted}; });"
  )
  spec <- pz_loc(
    ".label",
    match = pz_js(
      "el => el.dataset.ready === 'yes' && el.textContent.replace(/\\s+/g, ' ').trim() === 'Save now'"
    )
  )
  expect_error(pz_act_click(page, spec), class = "paparazzi_error_multiple")
  single <- pz_loc(
    ".label",
    match = pz_js(
      "el => el.dataset.ready === 'yes' && el.textContent.replace(/\\s+/g, ' ').trim() === 'Save now'"
    ),
    which = "last"
  )
  pz_act_click(page, single)
  expect_identical(
    pz_evaluate(page, "window.matchingClick"),
    list(id = "second", trusted = TRUE)
  )
})

test_that("the actions chain through the context invisibly", {
  page <- local_actions_page()

  # Each action returns its context invisibly, so the chain carries on:
  # expect_invisible() gives the value back and the next call in the
  # chain proves it's the same context.
  page <- expect_invisible(pz_act_type(page, "Ada", target = "#name"))
  page <- expect_invisible(pz_act_click(page, "#save"))
  page <- expect_invisible(pz_act_press(page, "Enter"))
  page <- expect_invisible(pz_act_focus(page, "#bio"))
  page <- expect_invisible(pz_act_blur(page))

  expect_equal(
    pz_evaluate(page, "document.getElementById('name').value"),
    "Ada"
  )

  log <- log_entries(page)
  i_input <- which(vapply(
    log,
    function(e) identical(e$type, "input") && identical(e$value, "Ada"),
    logical(1)
  ))[1]
  i_click <- which(vapply(
    log,
    function(e) identical(e$type, "click") && identical(e$id, "save"),
    logical(1)
  ))[1]
  i_enter <- which(vapply(
    log,
    function(e) identical(e$type, "keydown") && identical(e$key, "Enter"),
    logical(1)
  ))[1]
  i_focus_bio <- which(vapply(
    log,
    function(e) identical(e$type, "focus") && identical(e$id, "bio"),
    logical(1)
  ))[1]
  i_blur_bio <- which(vapply(
    log,
    function(e) identical(e$type, "blur") && identical(e$id, "bio"),
    logical(1)
  ))[1]
  expect_lt(i_input, i_click)
  expect_lt(i_click, i_enter)
  expect_lt(i_enter, i_focus_bio)
  expect_lt(i_focus_bio, i_blur_bio)
})

test_that("pz_act_click produces trusted mouse events in order", {
  page <- local_actions_page()

  pz_act_click(page, "#save")

  log <- log_entries(page)
  save <- log_ids(log, "save")
  # The pointer events, in dispatch order. (On some platforms mousedown
  # also focuses the button, adding a `focus` entry; only the pointer
  # sequence is asserted.)
  pointer <- save[vapply(
    save,
    function(e) e$type %in% c("mousemove", "mousedown", "mouseup", "click"),
    logical(1)
  )]
  expect_identical(
    log_types(pointer),
    c("mousemove", "mousedown", "mouseup", "click")
  )
  expect_true(all(vapply(save, function(e) isTRUE(e$isTrusted), logical(1))))
})

test_that("pz_act_click validates effect and effect_color", {
  page <- local_cursor_page()

  expect_error(
    pz_act_click(page, "#btn", effect = "slide"),
    class = "rlang_error"
  )
  expect_error(
    pz_act_click(page, "#btn", effect = NA_character_),
    class = "rlang_error"
  )
  expect_error(
    pz_act_click(page, "#btn", effect_color = ""),
    "effect_color.*empty string"
  )
  expect_error(
    pz_act_click(page, "#btn", effect_color = 7),
    class = "rlang_error"
  )

  # A valid staged value does not excuse a bad per-call one.
  page <- pz_stage(page, click_effect = "ring")
  expect_error(
    pz_act_click(page, "#btn", effect = "slide"),
    class = "rlang_error"
  )
})

test_that("click effects draw nothing without a recording", {
  page <- local_cursor_page()

  page |> pz_act_click("#btn", effect = "ring", effect_color = "#2563eb")
  page |> pz_stage(click_effect = "ring") |> pz_act_click("#btn")
  expect_equal(pz_evaluate(page, "window.__log.clicks"), 2)
  expect_null(cursor_overlay_state(page))
})

test_that("the click effect resolves per call and styles only pz_act_click", {
  page <- local_cursor_page()
  page <- page |>
    pz_stage(click_effect = "none", click_effect_color = "#2563eb") |>
    pz_cursor_move("#btn")

  calls <- list()
  local_mocked_bindings(
    recorder_active = function(page) TRUE,
    cursor_press = function(ctx, pressed) {
      calls <<- c(calls, list(list(kind = "press", pressed = pressed)))
      ctx_return(ctx)
    },
    cursor_ring = function(ctx, point, color) {
      calls <<- c(calls, list(list(kind = "ring", color = color)))
      ctx_return(ctx)
    }
  )
  kinds <- function() {
    vapply(calls, `[[`, character(1), "kind")
  }

  # The staged "none": neither a press nor a ring.
  page |> pz_act_click("#btn")
  expect_length(calls, 0)

  # A per-call effect overrides the staged value; the color falls back
  # to the staged one.
  page |> pz_act_click("#btn", effect = "ring")
  expect_length(calls, 1)
  expect_identical(calls[[1]]$kind, "ring")
  expect_identical(calls[[1]]$color, "#2563eb")

  calls <- list()
  page |> pz_act_click("#btn", effect = "ring", effect_color = "#123456")
  expect_identical(calls[[1]]$color, "#123456")

  calls <- list()
  page |> pz_act_click("#btn", effect = "press")
  expect_identical(kinds(), c("press", "press"))
  expect_identical(
    vapply(calls, `[[`, logical(1), "pressed"),
    c(TRUE, FALSE)
  )

  # pz_act_type()'s focus click shares dispatch_click() but keeps the
  # press scale.
  calls <- list()
  page |> pz_act_type("hi", target = "#name")
  expect_identical(kinds(), c("press", "press"))

  # So do drags, which press through cursor_press() directly.
  adv <- local_advanced_page()
  adv <- pz_stage(adv, click_effect = "none")
  calls <- list()
  pz_act_drag(adv, "#dragbox", "#dropzone")
  expect_true("press" %in% kinds())
})

test_that("pz_act_click scrolls off-screen elements into view first", {
  page <- local_actions_page()

  expect_equal(pz_evaluate(page, "window.scrollY"), 0)

  pz_act_click(page, "#below-fold")
  expect_gt(pz_evaluate(page, "window.scrollY"), 0)

  log <- log_entries(page)
  expect_length(log_ids(log, "below-fold", "click"), 1)
})

test_that("pz_act_hover moves the pointer without pressing", {
  page <- local_actions_page()

  res <- withVisible(pz_act_hover(page, "#save"))
  expect_false(res$visible)
  expect_identical(res$value, page)

  log <- log_entries(page)
  save <- log_ids(log, "save")
  # Only a move for the button: nothing was pressed, so no mousedown or
  # click reached it.
  expect_identical(log_types(save), "mousemove")
})

test_that("pz_act_type clicks to focus, then inserts the text", {
  page <- local_actions_page()

  pz_act_type(page, "Ada", target = "#name")
  expect_equal(
    pz_evaluate(page, "document.getElementById('name').value"),
    "Ada"
  )

  log <- log_entries(page)
  # Focus came from the real click pipeline: a trusted focus event.
  focus <- log_ids(log, "name", "focus")
  expect_length(focus, 1)
  expect_true(focus[[1]]$isTrusted)
  input <- log_ids(log, "name", "input")
  expect_identical(input[[1]]$value, "Ada")
})

test_that("pz_act_type with target = NULL types into the focused element", {
  page <- local_actions_page()

  pz_act_focus(page, "#bio")
  pz_act_type(page, "hello")
  expect_equal(
    pz_evaluate(page, "document.getElementById('bio').value"),
    "hello"
  )
})

test_that("pz_act_type with nothing focused is a no-op", {
  page <- local_actions_page()

  pz_act_type(page, "zzz")
  expect_equal(pz_evaluate(page, "document.getElementById('name').value"), "")
  expect_equal(pz_evaluate(page, "document.getElementById('bio').value"), "")
})

test_that("pz_act_press sends keydown and keyup to the focused element", {
  page <- local_actions_page()

  pz_act_click(page, "#name")
  pz_act_press(page, "Enter")

  log <- log_entries(page)
  keys <- Filter(function(e) e$type %in% c("keydown", "keyup"), log)
  enter <- Filter(function(e) identical(e$key, "Enter"), keys)
  expect_identical(log_types(enter), c("keydown", "keyup"))
  expect_true(all(vapply(enter, function(e) isTRUE(e$isTrusted), logical(1))))
})

test_that("pz_act_press resolves Mod using the browser's reported platform", {
  page <- local_actions_page()
  pz_evaluate(
    page,
    r"[
window.__modKeys = [];
document.addEventListener('keydown', (e) => {
  if (e.key.toLowerCase() === 'k') {
    window.__modKeys.push({metaKey: e.metaKey, ctrlKey: e.ctrlKey, shiftKey: e.shiftKey});
  }
});
]"
  )
  pz_act_click(page, "#name")

  platforms <- list(
    list(ua = "macOS", legacy = "Win32", meta = TRUE),
    list(ua = "Windows", legacy = "MacIntel", meta = FALSE),
    list(ua = "", legacy = "MacIntel", meta = TRUE),
    list(ua = "", legacy = "Win32", meta = FALSE)
  )
  for (platform in platforms) {
    pz_evaluate(
      page,
      sprintf(
        r"[
Object.defineProperty(navigator, 'userAgentData', {configurable: true, value: {platform: '%s'}});
Object.defineProperty(navigator, 'platform', {configurable: true, value: '%s'});
]",
        platform$ua,
        platform$legacy
      )
    )
    pz_evaluate(page, "window.__modKeys = []")
    pz_act_press(
      page,
      if (identical(platform$ua, "macOS")) "Mod+K" else "Mod+k"
    )
    keys <- pz_evaluate(page, "window.__modKeys")
    expect_length(keys, 1L)
    key <- keys[[1]]
    expect_identical(key$metaKey, platform$meta)
    expect_identical(key$ctrlKey, !platform$meta)
    if (identical(platform$ua, "macOS")) {
      expect_identical(key$shiftKey, TRUE)
    }
  }

  pz_evaluate(
    page,
    "Object.defineProperty(navigator, 'userAgentData', {configurable: true, value: undefined})"
  )
  pz_evaluate(page, "window.__modKeys = []")
  pz_act_press(page, "Mod+k")
  keys <- pz_evaluate(page, "window.__modKeys")
  expect_length(keys, 1L)
  key <- keys[[1]]
  expect_identical(key$metaKey, FALSE)
  expect_identical(key$ctrlKey, TRUE)

  pz_evaluate(page, "window.__modKeys = []")
  pz_act_press(page, "Control+k")
  keys <- pz_evaluate(page, "window.__modKeys")
  expect_length(keys, 1L)
  expect_identical(keys[[1]]$ctrlKey, TRUE)
  expect_identical(keys[[1]]$metaKey, FALSE)

  pz_evaluate(page, "window.__modKeys = []")
  pz_act_press(page, "Meta+k")
  keys <- pz_evaluate(page, "window.__modKeys")
  expect_length(keys, 1L)
  expect_identical(keys[[1]]$metaKey, TRUE)
  expect_identical(keys[[1]]$ctrlKey, FALSE)
})

test_that("Enter implicitly submits a form from a text input", {
  page <- local_actions_page()

  pz_evaluate(
    page,
    "document.querySelector('form').addEventListener('submit', function(e) { e.preventDefault(); window.__submitted = true; })"
  )
  pz_act_click(page, "#name")
  pz_act_press(page, "Enter")

  expect_true(pz_evaluate(page, "window.__submitted === true"))
})

test_that("Enter and Shift+Enter insert a newline in a textarea", {
  page <- local_actions_page()

  for (key in c("Enter", "Shift+Enter")) {
    pz_evaluate(page, "document.getElementById('bio').value = ''")
    pz_act_click(page, "#bio")
    pz_act_type(page, "a")
    pz_act_press(page, key)
    pz_act_type(page, "b")

    expect_equal(
      pz_evaluate(page, "document.getElementById('bio').value"),
      "a\nb",
      label = key
    )
  }
})

test_that("pz_act_press Mod+a selects everything in the focused field", {
  page <- local_select_values_page()

  for (id in c("field", "notes", "editor")) {
    # Park the caret mid-text so a no-op chord is distinguishable.
    pz_act_click(page, paste0("#", id))
    pz_act_press(page, "ArrowLeft")
    pz_act_press(page, "Mod+a")

    state <- selection_state(page, id)
    expect_equal(
      state$text,
      pz_evaluate(
        page,
        sprintf(
          "document.getElementById('%s').%s",
          id,
          if (identical(id, "editor")) "textContent" else "value"
        )
      ),
      label = id
    )
  }

  # The selection is live: typing replaces the whole value.
  pz_act_click(page, "#field")
  pz_act_press(page, "Mod+a")
  pz_act_type(page, "replaced")
  expect_equal(pz_get_value(page, target = "#field"), "replaced")
})

test_that("pz_act_press Meta chords move and select by line and document on Mac", {
  page <- local_select_values_page()
  skip_if_not_mac_page(page)

  # "hello brave new world" is 21 characters; the textarea holds
  # "first line\nsecond line\nthird line" (33 characters, lines at 0, 11, 23).
  caret <- function(id, press, start, end = start) {
    place_caret(page, id, start, end)
    pz_act_press(page, press)
    state <- selection_state(page, id)
    c(start = state$start, end = state$end)
  }

  expect_equal(caret("field", "Meta+ArrowLeft", 6), c(start = 0, end = 0))
  expect_equal(caret("field", "Meta+ArrowRight", 6), c(start = 21, end = 21))
  expect_equal(caret("notes", "Meta+ArrowUp", 15), c(start = 0, end = 0))
  expect_equal(caret("notes", "Meta+ArrowDown", 15), c(start = 33, end = 33))

  # Shift extends the selection from the caret instead of moving it.
  expect_equal(caret("field", "Meta+Shift+ArrowLeft", 6), c(start = 0, end = 6))
  expect_equal(
    caret("field", "Meta+Shift+ArrowRight", 6),
    c(start = 6, end = 21)
  )
  expect_equal(caret("notes", "Meta+Shift+ArrowUp", 15), c(start = 0, end = 15))
  expect_equal(
    caret("notes", "Meta+Shift+ArrowDown", 15),
    c(start = 15, end = 33)
  )

  # Option+Up/Down jump to the paragraph's edge rather than one line.
  expect_equal(caret("notes", "Alt+ArrowUp", 15), c(start = 11, end = 11))
  expect_equal(caret("notes", "Alt+ArrowDown", 15), c(start = 22, end = 22))
  up <- caret("notes", "Alt+Shift+ArrowUp", 15)
  expect_lt(up[["start"]], 15)
  expect_equal(up[["end"]], 15)
  down <- caret("notes", "Alt+Shift+ArrowDown", 15)
  expect_equal(down[["start"]], 15)
  expect_gt(down[["end"]], 15)

  # Command+Backspace deletes back to the start of the line.
  place_caret(page, "field", 6)
  pz_act_press(page, "Meta+Backspace")
  expect_equal(pz_get_value(page, target = "#field"), "brave new world")
})

test_that("pz_act_press Control chords move the caret like a Mac text field", {
  page <- local_select_values_page()
  skip_if_not_mac_page(page)

  # "hello brave new world" is 21 characters; the textarea holds
  # "first line\nsecond line\nthird line" (33 characters, lines at 0, 11, 23).
  caret <- function(id, press, start) {
    place_caret(page, id, start)
    pz_act_press(page, press)
    state <- selection_state(page, id)
    expect_equal(state$start, state$end, label = paste(press, "caret"))
    state$start
  }

  # Control+A and Control+E go to the paragraph's edges: the line's here.
  expect_equal(caret("field", "Control+a", 6), 0)
  expect_equal(caret("field", "Control+e", 6), 21)
  expect_equal(caret("notes", "Control+a", 15), 11)
  expect_equal(caret("notes", "Control+e", 15), 22)

  expect_equal(caret("field", "Control+b", 6), 5)
  expect_equal(caret("field", "Control+f", 6), 7)
  # Control+P and Control+N keep the column while changing line.
  expect_equal(caret("notes", "Control+p", 15), 4)
  expect_equal(caret("notes", "Control+n", 15), 27)
})

test_that("pz_act_press Control+Shift chords extend the selection on Mac", {
  page <- local_select_values_page()
  skip_if_not_mac_page(page)

  # "hello brave new world" is 21 characters; the textarea holds
  # "first line\nsecond line\nthird line" (33 characters, lines at 0, 11, 23).
  range <- function(id, press, start, end = start) {
    place_caret(page, id, start, end)
    pz_act_press(page, press)
    state <- selection_state(page, id)
    c(start = state$start, end = state$end)
  }

  # The capital and the explicit Shift spell the same chord.
  expect_equal(range("notes", "Control+A", 15), c(start = 11, end = 15))
  expect_equal(range("notes", "Control+Shift+a", 15), c(start = 11, end = 15))
  expect_equal(range("notes", "Control+E", 15), c(start = 15, end = 22))
  expect_equal(range("field", "Control+B", 6), c(start = 5, end = 6))
  expect_equal(range("field", "Control+F", 6), c(start = 6, end = 7))
  # Shift+P and Shift+N keep the column while changing line.
  expect_equal(range("notes", "Control+P", 15), c(start = 4, end = 15))
  expect_equal(range("notes", "Control+N", 15), c(start = 15, end = 27))
})

test_that("pz_act_press Control+Alt chords move by word on Mac", {
  page <- local_select_values_page()
  skip_if_not_mac_page(page)

  caret <- function(press, start) {
    place_caret(page, "field", start)
    pz_act_press(page, press)
    selection_state(page, "field")$start
  }

  # "hello brave new world": words start at 0, 6, and 12, and end at 5, 11,
  # and 15. The caret lands at the current word's edge, then walks word by word.
  expect_equal(caret("Control+Alt+b", 16), 12)
  expect_equal(caret("Control+Alt+b", 6), 0)
  expect_equal(caret("Control+Alt+f", 0), 5)
  expect_equal(caret("Control+Alt+f", 6), 11)
})

test_that("pz_act_press Control chords delete and transpose like a Mac text field", {
  page <- local_select_values_page()
  skip_if_not_mac_page(page)

  # Each chord starts from the fixture's own text, not the last chord's result.
  after <- function(id, press, start) {
    pz_evaluate(
      page,
      sprintf(
        "(el => { el.value = el.defaultValue; })(document.getElementById('%s'))",
        id
      )
    )
    place_caret(page, id, start)
    pz_act_press(page, press)
    list(
      value = pz_get_value(page, target = paste0("#", id)),
      caret = selection_state(page, id)$start
    )
  }

  expect_equal(
    after("field", "Control+d", 6),
    list(value = "hello rave new world", caret = 6)
  )
  expect_equal(
    after("field", "Control+h", 6),
    list(value = "hellobrave new world", caret = 5)
  )
  expect_equal(
    after("field", "Control+t", 6),
    list(value = "hellob rave new world", caret = 7)
  )

  # Control+K kills to the end of the paragraph, so a textarea keeps its
  # other lines.
  expect_equal(
    after("field", "Control+k", 6),
    list(value = "hello ", caret = 6)
  )
  expect_equal(
    after("notes", "Control+k", 15),
    list(value = "first line\nseco\nthird line", caret = 15)
  )
})

test_that("pz_act_press Meta+Delete deletes forward to the end of the line on Mac", {
  page <- local_select_values_page()
  skip_if_not_mac_page(page)

  place_caret(page, "field", 6)
  pz_act_press(page, "Meta+Delete")
  expect_equal(pz_get_value(page, target = "#field"), "hello ")

  place_caret(page, "notes", 15)
  pz_act_press(page, "Meta+Delete")
  expect_equal(
    pz_get_value(page, target = "#notes"),
    "first line\nseco\nthird line"
  )
})

test_that("pz_act_press Meta chords cut, copy, paste, undo, and redo on Mac", {
  page <- local_select_values_page()
  skip_if_not_mac_page(page)

  value <- function() pz_get_value(page, target = "#field")

  place_caret(page, "field", 0, 21)
  pz_act_press(page, "Meta+x")
  expect_equal(value(), "")
  pz_act_press(page, "Meta+v")
  expect_equal(value(), "hello brave new world")

  # Undo and redo walk back and forward through the paste.
  pz_act_press(page, "Meta+z")
  expect_equal(value(), "")
  pz_act_press(page, "Meta+Shift+z")
  expect_equal(value(), "hello brave new world")
  pz_act_press(page, "Meta+z")
  pz_act_press(page, "Meta+Z")
  expect_equal(value(), "hello brave new world")

  # Copy leaves the field alone and fills the clipboard for the next paste.
  place_caret(page, "field", 0, 5)
  pz_act_press(page, "Meta+c")
  expect_equal(value(), "hello brave new world")
  place_caret(page, "field", 21)
  pz_act_press(page, "Meta+v")
  expect_equal(value(), "hello brave new worldhello")
})

test_that("pz_act_press implies Shift for uppercase keys", {
  page <- local_actions_page()

  pz_act_click(page, "#name")
  pz_act_press(page, "Control+A")

  log <- log_entries(page)
  keydowns <- Filter(function(e) identical(e$type, "keydown"), log)
  keys <- vapply(keydowns, function(e) e$key, character(1))
  i_ctrl <- which(keys == "Control")[1]
  i_a <- which(keys == "A")[1]
  expect_gte(i_a, 1)
  # The Control keydown precedes the "A" keydown, and the "A" carries
  # Control plus the implied Shift, exactly like Playwright.
  expect_lt(i_ctrl, i_a)
  expect_true(all(c("Control", "Shift") %in% keydowns[[i_a]]$mods))
})

test_that("pz_act_press presses a vector of keys in order", {
  page <- local_actions_page()

  pz_act_click(page, "#name")
  pz_act_press(page, c("ArrowDown", "Enter"))

  log <- log_entries(page)
  keydowns <- Filter(function(e) identical(e$type, "keydown"), log)
  keys <- vapply(keydowns, function(e) e$key, character(1))
  expect_identical(keys, c("ArrowDown", "Enter"))
})

test_that("pz_act_focus and pz_act_blur move document.activeElement", {
  page <- local_actions_page()

  pz_act_focus(page, "#name")
  expect_equal(pz_evaluate(page, "document.activeElement.id"), "name")
  expect_length(log_ids(log_entries(page), "name", "focus"), 1)

  pz_act_blur(page)
  log <- log_entries(page)
  expect_length(log_ids(log, "name", "blur"), 1)
  expect_equal(pz_evaluate(page, "document.activeElement.tagName"), "BODY")
})

test_that("pz_act_blur at the root with nothing focused is a no-op", {
  page <- local_actions_page()

  expect_invisible(pz_act_blur(page))
  expect_equal(pz_evaluate(page, "document.activeElement.tagName"), "BODY")
})

test_that("action element resolution validates context before reading the scope", {
  expect_error(action_elements(1, NULL), class = "paparazzi_error_context")
  expect_error(pz_act_click(1), class = "paparazzi_error_context")
})

test_that("element actions need a target at the root context", {
  page <- local_actions_page()

  expect_error(pz_act_click(page), class = "paparazzi_error_target")
  expect_error(pz_act_hover(page), class = "paparazzi_error_target")
  expect_error(pz_act_focus(page), class = "paparazzi_error_target")
})

test_that("element actions error on multiple matches", {
  page <- local_actions_page()

  expect_error(pz_act_click(page, ".dup"), class = "paparazzi_error_multiple")
  expect_error(pz_act_hover(page, ".dup"), class = "paparazzi_error_multiple")
  expect_error(
    pz_act_type(page, "x", target = ".dup"),
    class = "paparazzi_error_multiple"
  )
  expect_error(pz_act_focus(page, ".dup"), class = "paparazzi_error_multiple")
})

test_that("pz_act_blur on a scoped context", {
  page <- local_actions_page()

  els <- loc_resolve(page, ".dup", multiple = "all")
  withr::defer(release_elements(els))
  ctx <- PaparazziContext$new(page)
  ctx$scope <- list(els)

  expect_error(pz_act_blur(ctx), class = "paparazzi_error_multiple")

  els1 <- loc_resolve(page, "#name", multiple = "error")
  withr::defer(release_elements(els1))
  ctx <- PaparazziContext$new(page)
  ctx$scope <- list(els1)

  pz_act_focus(page, "#name")
  expect_equal(pz_evaluate(page, "document.activeElement.id"), "name")
  pz_act_blur(ctx)
  expect_equal(pz_evaluate(page, "document.activeElement.tagName"), "BODY")
})

test_that("actions reject extra arguments", {
  page <- local_actions_page()

  expect_error(pz_act_click(page, "#save", "bogus"), "empty")
  expect_error(pz_act_type(page, "a", "bogus"), "empty")
  expect_error(pz_act_press(page, "Enter", "bogus"), "empty")
  expect_error(pz_act_blur(page, "bogus"), "empty")
})

test_that("pz_act_type and pz_act_press validate their inputs", {
  page <- local_actions_page()

  expect_error(pz_act_type(page, 42), class = "rlang_error")
  expect_error(pz_act_type(page, c("a", "b")), class = "rlang_error")
  expect_error(pz_act_press(page, ""), class = "paparazzi_error_key")
  expect_error(pz_act_press(page, "Control+Foo"), class = "paparazzi_error_key")
  expect_error(pz_act_press(page, character(0)), "at least 1 element")
  expect_error(pz_act_press(page, NA_character_), "NA")
})

test_that("an explicit target resolves lazily inside a pinned scope", {
  page <- local_actions_page()
  page$default_timeout <- 0.3
  ctx <- pz_find(page, "form")

  # The explicit target resolves against the pinned scope, not the
  # document: #save lives inside the form, #below-fold outside it.
  expect_invisible(pz_act_click(ctx, "#save"))
  expect_length(log_ids(log_entries(page), "save", "click"), 1)
  expect_error(
    pz_act_click(ctx, "#below-fold"),
    class = "paparazzi_error_timeout"
  )
})

test_that("a detached scope surfaces through an action as a classed error", {
  page <- local_actions_page()
  ctx <- pz_find(page, "#save")

  # Re-render the form so the pinned element drops out of the page; the
  # next action must raise, never silently re-query the scope.
  pz_evaluate(page, "document.querySelector('form').innerHTML = ''")
  err <- expect_error(pz_act_click(ctx), class = "paparazzi_error_detached")
  expect_match(
    paste(conditionMessage(err), collapse = " "),
    "Scope element is no longer in the page"
  )
  expect_length(log_ids(log_entries(page), "save", "click"), 0)
})

# The actionability fixture (actionability.html) exercises the
# auto-wait that stands between resolution and pointer dispatch:
# #never is permanently display:none, #zero is visible by
# checkVisibility() but has an empty box, and #reveals is hidden and
# shown 500ms after the test arms the reveal. A pointer action on a
# non-actionable element must time out rather than dispatch at (0, 0).

# The same "visible" the actionability wait and pz_expect_visible()
# use, read directly off the fixture for the hidden-before assertions.
hidden_js <- function(id) {
  sprintf(
    r"[document.getElementById('%s').checkVisibility({ checkVisibilityCSS: true })]",
    id
  )
}

test_that("pz_act_click waits out a hidden element's transition to visible", {
  page <- local_actionability_page()

  # #reveals is display:none; arm the 500ms reveal on demand and prove
  # it is hidden when the click starts, so the click genuinely waits.
  expect_false(pz_evaluate(page, hidden_js("reveals")))
  pz_evaluate(page, "window.__pzReveal()")
  expect_invisible(pz_act_click(page, "#reveals"))

  log <- log_entries(page)
  expect_length(log_ids(log, "reveals", "click"), 1)
  expect_true(log_ids(log, "reveals", "click")[[1]]$isTrusted)

  # Nothing was dispatched at (0, 0) while the element was hidden.
  expect_length(log, 1)
})

test_that("pz_act_click on an element that never becomes visible times out", {
  page <- local_actionability_page()
  page$default_timeout <- 0.3

  err <- expect_error(
    pz_act_click(page, "#never"),
    class = "paparazzi_error_timeout"
  )
  expect_match(paste(conditionMessage(err), collapse = " "), "#never")
  # No dispatch ever happened, at (0, 0) or anywhere else.
  expect_length(log_entries(page), 0)
})

test_that("pz_act_click refuses a zero-sized element", {
  page <- local_actionability_page()
  page$default_timeout <- 0.3

  # #zero passes checkVisibility() but has an empty box, so the center
  # point is not a place on the element; the click must time out
  # without dispatching into whatever sits at that point.
  expect_error(pz_act_click(page, "#zero"), class = "paparazzi_error_timeout")
  expect_length(log_entries(page), 0)
})

test_that("pz_act_hover on a hidden element times out", {
  page <- local_actionability_page()
  page$default_timeout <- 0.3

  # Hover shares the click pipeline's actionability wait.
  expect_error(pz_act_hover(page, "#never"), class = "paparazzi_error_timeout")
})

test_that("a scoped pointer action waits out its pinned element's reveal", {
  page <- local_actionability_page()

  # A hidden element matches a scope pin (it is in the DOM); the
  # pointer action on the pinned set must wait for it too.
  ctx <- pz_find(page, "#reveals")
  expect_false(pz_evaluate(page, hidden_js("reveals")))
  pz_evaluate(page, "window.__pzReveal()")
  expect_invisible(pz_act_click(ctx))

  log <- log_entries(page)
  expect_length(log_ids(log, "reveals", "click"), 1)
  expect_true(log_ids(log, "reveals", "click")[[1]]$isTrusted)
})

test_that("pz_act_type with a hidden target times out before typing", {
  page <- local_actionability_page()
  page$default_timeout <- 0.3

  expect_error(
    pz_act_type(page, "Ada", target = "#never"),
    class = "paparazzi_error_timeout"
  )
  expect_length(log_entries(page), 0)
})

hit_pointer_log <- function(page) {
  pz_evaluate(page, "window.__pzPointerLog")
}

# Zero-event assertions flatten the entries so a failure shows which
# event leaked: expect_equal(log, list()) stops at "`actual[[1]]` is a
# list" without naming the event.
expect_no_events <- function(log) {
  expect_equal(unlist(log), NULL)
}

test_that("obscured click and hover wait without dispatching to the cover", {
  page <- local_actionability_page()
  page$default_timeout <- 0.3

  for (action in list(pz_act_click, pz_act_hover)) {
    err <- expect_error(
      action(page, "#hit-target"),
      class = "paparazzi_error_obstructed"
    )
    expect_s3_class(err, "paparazzi_error_timeout")
    expect_match(conditionMessage(err), "#hit-target", fixed = TRUE)
    expect_match(conditionMessage(err), "div#hit-cover.scrim", fixed = TRUE)
  }

  expect_length(log_entries(page), 0)
  expect_no_events(hit_pointer_log(page))
})

test_that("the obstruction description omits a class suffix when none exists", {
  page <- local_actionability_page()
  page$default_timeout <- 0.3
  pz_evaluate(page, "document.getElementById('hit-cover').className = ''")

  err <- expect_error(
    pz_act_click(page, "#hit-target"),
    class = "paparazzi_error_obstructed"
  )
  expect_match(conditionMessage(err), "blocked by div#hit-cover.", fixed = TRUE)
  expect_false(grepl("div#hit-cover..", conditionMessage(err), fixed = TRUE))
  expect_no_events(hit_pointer_log(page))
})

test_that("click retries the blocked center until the cover disappears", {
  page <- local_actionability_page()

  pz_evaluate(page, "window.__pzUncover()")
  expect_invisible(pz_act_click(page, "#hit-target"))

  clicks <- log_ids(log_entries(page), "hit-target", "click")
  expect_length(clicks, 1)
  expect_true(clicks[[1]]$isTrusted)

  expect_length(log_ids(hit_pointer_log(page), "hit-cover"), 0)
})

test_that("targeted type and drag refuse a covered source", {
  page <- local_actionability_page()
  page$default_timeout <- 0.3

  err <- expect_error(
    pz_act_type(page, "Ada", target = "#hit-input"),
    class = "paparazzi_error_obstructed"
  )
  expect_match(conditionMessage(err), "div#input-cover.scrim", fixed = TRUE)
  expect_equal(
    pz_evaluate(page, "document.getElementById('hit-input').value"),
    ""
  )

  expect_error(
    pz_act_drag(page, "#hit-target", by = c(20, 0)),
    class = "paparazzi_error_obstructed"
  )
  expect_no_events(hit_pointer_log(page))
})

test_that("shadow children, pointer-transparent overlays and labels receive events", {
  page <- local_actionability_page()
  pz_evaluate(
    page,
    "document.getElementById('hit-cover').style.pointerEvents = 'none'"
  )

  expect_invisible(pz_act_click(page, "#hit-target"))
  expect_length(log_ids(log_entries(page), "hit-target", "click"), 1)

  expect_invisible(pz_act_click(page, "#shadow-host"))
  shadow_clicks <- log_ids(log_entries(page), "shadow-child", "click")
  expect_length(shadow_clicks, 1)
  expect_true(shadow_clicks[[1]]$isTrusted)
  expect_invisible(pz_act_click(page, "#hit-label"))
  expect_length(log_ids(log_entries(page), "label-child", "click"), 1)
})

test_that("the hit test runs after scrolling a target under a fixed cover", {
  page <- local_actionability_page()
  page$default_timeout <- 0.3
  pz_evaluate(
    page,
    "document.getElementById('fixed-cover').style.display = 'block'"
  )

  err <- expect_error(
    pz_act_click(page, "#below-hit"),
    class = "paparazzi_error_obstructed"
  )
  expect_match(conditionMessage(err), "div#fixed-cover.scrim", fixed = TRUE)
  expect_length(log_entries(page), 0)
  expect_no_events(hit_pointer_log(page))
})

test_that("a click waits for a sliding drawer's button to settle", {
  page <- local_actionability_page()

  # The drawer slides its button through an ancestor transform. Start
  # the click only once the button is visibly moving, so the click has
  # to wait out the rest of the slide.
  start <- element_center(page, "#drawer-btn")[[1]]
  pz_evaluate(page, "window.__pzSlideDrawer()")
  expect_retry(
    function() {
      list(pass = element_center(page, "#drawer-btn")[[1]] > start)
    },
    timeout = 2,
    loop = page$child_loop
  )
  expect_invisible(pz_act_click(page, "#drawer-btn"))

  presses <- pz_evaluate(page, "window.__pzDrawerLog")
  expect_length(presses, 1)
  expect_false(presses[[1]]$moving)
  expect_equal(presses[[1]]$left, start - 60 + 240)
  expect_length(log_ids(log_entries(page), "drawer-btn", "click"), 1)
})

test_that("animations that don't move the target don't delay pointer actions", {
  page <- local_actionability_page()

  # #pulsing animates its color and #spinner rotates, both forever.
  expect_invisible(pz_act_click(page, "#pulsing"))
  expect_invisible(pz_act_hover(page, "#hit-label"))
  clicks <- log_ids(log_entries(page), "pulsing", "click")
  expect_length(clicks, 1)
  expect_true(clicks[[1]]$isTrusted)
})

test_that("pointer actions on a target that never stops moving time out", {
  page <- local_actionability_page()
  page$default_timeout <- 0.3

  actions <- list(
    click = function() pz_act_click(page, "#run-btn"),
    hover = function() pz_act_hover(page, "#run-btn"),
    type = function() pz_act_type(page, "Ada", target = "#run-input"),
    drag_source = function() pz_act_drag(page, "#run-btn", by = c(20, 0)),
    drag_destination = function() pz_act_drag(page, "#pulsing", "#run-btn")
  )
  for (action in names(actions)) {
    err <- expect_error(actions[[action]](), class = "paparazzi_error_timeout")
    expect_false(inherits(err, "paparazzi_error_obstructed"))
    msg <- paste(conditionMessage(err), collapse = " ")
    expect_match(msg, "to be stable", fixed = TRUE, info = action)
    expect_match(msg, "still moving", fixed = TRUE, info = action)
  }

  expect_no_events(hit_pointer_log(page))
  expect_length(log_entries(page), 0)
  expect_equal(
    pz_evaluate(page, "document.getElementById('run-input').value"),
    ""
  )
})

# Chrome pauses animation frames in a background tab or occluded window.
# A stub that never calls its callbacks reproduces that stall in headless
# Chrome; `__pzFrameRequests` proves the probe asked for frames anyway.
stall_animation_frames <- function(page) {
  pz_evaluate(
    page,
    "window.__pzFrameRequests = 0;
     window.requestAnimationFrame = () => {
       window.__pzFrameRequests++;
       return 0;
     }"
  )
}

test_that("pointer actions on a static target proceed when animation frames stall", {
  page <- local_actionability_page()
  stall_animation_frames(page)
  pz_evaluate(
    page,
    "document.getElementById('input-cover').style.pointerEvents = 'none'"
  )
  page$default_timeout <- 3

  expect_invisible(pz_act_click(page, "#drawer-btn"))
  expect_invisible(pz_act_hover(page, "#hit-label"))
  expect_invisible(pz_act_type(page, "Ada", target = "#hit-input"))
  expect_invisible(pz_act_drag(page, "#drawer-btn", "#pulsing"))

  expect_length(log_ids(log_entries(page), "drawer-btn", "click"), 1)
  expect_gt(pz_evaluate(page, "window.__pzFrameRequests"), 0)
  expect_equal(
    pz_evaluate(page, "document.getElementById('hit-input').value"),
    "Ada"
  )
})

test_that("a moving target still times out clearly when animation frames stall", {
  page <- local_actionability_page()
  stall_animation_frames(page)
  page$default_timeout <- 1

  actions <- list(
    click = function() pz_act_click(page, "#run-btn"),
    drag_source = function() pz_act_drag(page, "#run-btn", by = c(20, 0))
  )
  for (action in names(actions)) {
    err <- expect_error(actions[[action]](), class = "paparazzi_error_timeout")
    msg <- paste(conditionMessage(err), collapse = " ")
    expect_match(msg, "to be stable", fixed = TRUE, info = action)
    expect_match(
      msg,
      "isn't producing animation frames",
      fixed = TRUE,
      info = action
    )
  }
  expect_length(log_entries(page), 0)
})

test_that("a recorded click re-aims when its target moves during the glide", {
  skip_if_no_av()
  page <- local_actionability_page()
  page <- page |> pz_stage(pause = 0)
  page |>
    pz_record_start(
      withr::local_tempfile(fileext = ".mp4"),
      fps = 10,
      hold = c(0, 0)
    )
  defer_record_stop(page)

  # The lure jumps 300px right as the cursor starts gliding toward the
  # point the first probe found, so the press must follow it there.
  page |> pz_cursor_move("#hit-label", duration = 0)
  pz_evaluate(page, "window.__pzLureOnGlide()")
  start <- element_center(page, "#lure")
  pz_act_click(page, "#lure")

  lure <- element_center(page, "#lure")
  expect_equal(lure[[1]], start[[1]] + 300)
  clicks <- log_ids(log_entries(page), "lure", "click")
  expect_length(clicks, 1)
  expect_true(clicks[[1]]$isTrusted)
  expect_length(log_entries(page), 1)

  state <- cursor_overlay_state(page)
  expect_lt(abs(state[[2]] - lure[[1]]), 2)
  expect_lt(abs(state[[3]] - lure[[2]]), 2)
  pz_record_stop(page)
})

# The form fixture (form.html) exercises value setting end to end: a
# form with every control pz_set_value() covers, a framework-style
# controlled input whose instance-level value SETTER is trapped
# (window.__pzTraps counts trap hits -- the native prototype setter
# must never trigger it), and a contenteditable div. The sink logs
# input and change with {type, id, isTrusted, value, checked}.

# Every successful pz_set_value() dispatches input then change; helper
# for the per-control assertions. `times` is the number of sets.
expect_value_events <- function(page, id, times = 1) {
  expect_identical(
    log_types(log_ids(log_entries(page), id)),
    rep(c("input", "change"), times)
  )
}

test_that("pz_set_value sets a text input and dispatches input then change", {
  page <- local_form_page()

  page <- expect_invisible(pz_set_value(page, "Ada", target = "#text"))
  expect_equal(
    pz_evaluate(page, "document.getElementById('text').value"),
    "Ada"
  )

  text <- log_ids(log_entries(page), "text")
  expect_identical(log_types(text), c("input", "change"))
  expect_equal(text[[1]]$value, "Ada")
  expect_equal(pz_evaluate(page, "document.activeElement.id"), "text")
})

test_that("pz_set_value sets and clears a textarea", {
  page <- local_form_page()

  pz_set_value(page, "a bio", target = "#textarea")
  expect_equal(
    pz_evaluate(page, "document.getElementById('textarea').value"),
    "a bio"
  )

  # Clearing is pz_set_value("") -- there is no pz_clear().
  pz_set_value(page, "", target = "#textarea")
  expect_equal(
    pz_evaluate(page, "document.getElementById('textarea').value"),
    ""
  )
  expect_value_events(page, "textarea", times = 2)
})

test_that("pz_set_value selects a native select by option value", {
  page <- local_form_page()

  pz_set_value(page, "b", target = "#select")
  el <- "document.getElementById('select')"
  expect_equal(pz_evaluate(page, paste0(el, ".value")), "b")
  expect_equal(
    pz_evaluate(page, paste0(el, ".selectedOptions[0].textContent")),
    "Beta"
  )
  expect_value_events(page, "select")

  err <- expect_error(
    pz_set_value(page, "zz", target = "#select"),
    class = "paparazzi_error_value"
  )
  expect_match(
    paste(conditionMessage(err), collapse = " "),
    "No option with value"
  )
})

test_that("pz_set_value checks and unchecks a checkbox", {
  page <- local_form_page()

  pz_set_value(page, TRUE, target = "#check")
  expect_true(pz_evaluate(page, "document.getElementById('check').checked"))
  expect_value_events(page, "check")

  pz_set_value(page, FALSE, target = "#check")
  expect_false(pz_evaluate(page, "document.getElementById('check').checked"))
  # Both states dispatched the full event sequence.
  expect_value_events(page, "check", times = 2)
})

test_that("pz_set_value maintains radio groups", {
  page <- local_form_page()
  radios <- c("radio1", "radio2", "radio3")
  state <- function() {
    vapply(
      radios,
      function(id) {
        pz_evaluate(page, sprintf("document.getElementById('%s').checked", id))
      },
      logical(1)
    )
  }

  # Check the other-named group first, so leaving it alone is really
  # observable: switching radio1/radio2 must not clear it.
  pz_set_value(page, TRUE, target = "#radio3")

  pz_set_value(page, TRUE, target = "#radio1")
  expect_identical(state(), c(radio1 = TRUE, radio2 = FALSE, radio3 = TRUE))

  # Checking radio2 unchecks radio1 but leaves the other-named group
  # alone.
  pz_set_value(page, TRUE, target = "#radio2")
  expect_identical(state(), c(radio1 = FALSE, radio2 = TRUE, radio3 = TRUE))

  # Each set radio dispatched its own pair; unchecking a sibling (or
  # leaving it alone) dispatches nothing on it.
  expect_value_events(page, "radio1")
  expect_value_events(page, "radio2")
  expect_value_events(page, "radio3")
})

test_that("pz_set_value radio groups stop at the form owner", {
  page <- local_form_page()

  # Same name in two different forms: separate groups.
  pz_set_value(page, TRUE, target = "#orphan-free")
  expect_true(pz_evaluate(
    page,
    "document.getElementById('orphan-free').checked"
  ))
  expect_false(pz_evaluate(
    page,
    "document.getElementById('orphan-form').checked"
  ))

  pz_set_value(page, TRUE, target = "#orphan-form")
  # Different form owners (one formless, one inside the-form): neither
  # is in the other's group, so both stay checked.
  expect_true(pz_evaluate(
    page,
    "document.getElementById('orphan-free').checked"
  ))
  expect_true(pz_evaluate(
    page,
    "document.getElementById('orphan-form').checked"
  ))

  # Same again for formless radios associated via the form="..."
  # attribute: loose-b and loose-c stay independent.
  pz_set_value(page, TRUE, target = "#loose-b")
  expect_true(pz_evaluate(page, "document.getElementById('loose-b').checked"))
  expect_false(pz_evaluate(page, "document.getElementById('loose-c').checked"))

  pz_set_value(page, TRUE, target = "#loose-c")
  # form-b and form-c are distinct form owners, so loose-c's set does
  # not uncheck loose-b.
  expect_true(pz_evaluate(page, "document.getElementById('loose-b').checked"))
  expect_true(pz_evaluate(page, "document.getElementById('loose-c').checked"))
})

test_that("pz_set_value covers range and number inputs", {
  page <- local_form_page()

  pz_set_value(page, 75, target = "#range")
  expect_equal(
    pz_evaluate(page, "document.getElementById('range').value"),
    "75"
  )
  pz_set_value(page, 5, target = "#number")
  expect_equal(
    pz_evaluate(page, "document.getElementById('number').value"),
    "5"
  )
  expect_value_events(page, "range")
  expect_value_events(page, "number")

  # A value the browser clamps or rejects is an error, not a silent set,
  # and dispatches nothing.
  err <- expect_error(
    pz_set_value(page, 150, target = "#range"),
    class = "paparazzi_error_value"
  )
  expect_match(paste(conditionMessage(err), collapse = " "), "kept")
})

test_that("pz_set_value covers date inputs and rejects malformed dates", {
  page <- local_form_page()

  pz_set_value(page, "2026-01-01", target = "#date")
  expect_equal(
    pz_evaluate(page, "document.getElementById('date').value"),
    "2026-01-01"
  )

  expect_error(
    pz_set_value(page, "not a date", target = "#date"),
    class = "paparazzi_error_value"
  )
})

test_that("pz_set_value leaves a control untouched when the set fails", {
  page <- local_form_page()

  # A failed set must not leave the element mutated: the browser
  # clamps or coerces before rejecting, so the JS restores the
  # previous value before returning the error.
  pz_set_value(page, "2026-01-01", target = "#date")
  expect_error(
    pz_set_value(page, "not a date", target = "#date"),
    class = "paparazzi_error_value"
  )
  expect_equal(
    pz_evaluate(page, "document.getElementById('date').value"),
    "2026-01-01"
  )

  pz_set_value(page, 5, target = "#number")
  expect_error(
    pz_set_value(page, "abc", target = "#number"),
    class = "paparazzi_error_value"
  )
  expect_equal(
    pz_evaluate(page, "document.getElementById('number').value"),
    "5"
  )

  # No events either: the element never observes a failed set.
  n <- length(log_entries(page))
  expect_error(pz_set_value(page, "not a date", target = "#date"))
  expect_length(log_entries(page), n)
})

test_that("pz_set_value rejects file inputs", {
  page <- local_form_page()

  err <- expect_error(
    pz_set_value(page, "x", target = "#file"),
    class = "paparazzi_error_value"
  )
  expect_match(
    paste(conditionMessage(err), collapse = " "),
    "use pz_set_files\\(\\)"
  )

  # The error fires before the element is focused or mutated.
  expect_equal(pz_evaluate(page, "document.activeElement.id"), "")
})

test_that("pz_set_value bypasses a framework's controlled input", {
  page <- local_form_page()

  # The controlled input overrides the instance-level value setter (a
  # framework's trap), keeping the native getter. The native prototype
  # setter must bypass the trap entirely -- the counter stays at 0 --
  # while the getter and the event listeners observe the new value.
  pz_set_value(page, "via native", target = "#controlled")
  expect_equal(pz_evaluate(page, "window.__pzTraps"), 0)
  expect_equal(
    pz_evaluate(page, "document.getElementById('controlled').value"),
    "via native"
  )
  controlled <- log_ids(log_entries(page), "controlled")
  expect_identical(log_types(controlled), c("input", "change"))
  expect_equal(controlled[[1]]$value, "via native")
})

test_that("pz_set_value replaces contenteditable content in one step", {
  page <- local_form_page()

  pz_set_value(page, "new text", target = "#editor")
  expect_equal(
    pz_evaluate(page, "document.getElementById('editor').textContent"),
    "new text"
  )

  # The fallback goes through CDP insertText, so the input event is a
  # real, trusted one.
  ed <- log_ids(log_entries(page), "editor", "input")
  expect_length(ed, 1)
  expect_true(ed[[1]]$isTrusted)

  # An empty value selects all and deletes, leaving the element empty.
  pz_set_value(page, "", target = "#editor")
  expect_equal(
    pz_evaluate(page, "document.getElementById('editor').textContent"),
    ""
  )
})

test_that("pz_set_value rejects mismatched values and targets", {
  page <- local_form_page()

  expect_error(
    pz_set_value(page, TRUE, target = "#text"),
    class = "paparazzi_error_value"
  )
  expect_error(
    pz_set_value(page, "yes", target = "#check"),
    class = "paparazzi_error_value"
  )
  err <- expect_error(
    pz_set_value(page, "x", target = "#para"),
    class = "paparazzi_error_value"
  )
  expect_match(
    paste(conditionMessage(err), collapse = " "),
    "not a form control"
  )
})

test_that("pz_set_value validates its input", {
  page <- local_form_page()

  expect_error(pz_set_value(page, c("a", "b"), target = "#text"), "single")
  expect_error(pz_set_value(page, NA, target = "#text"), "NA")
  expect_error(pz_set_value(page, 42, "bogus", target = "#text"), "empty")
  expect_error(pz_set_value(page, list()), class = "rlang_error")
})

test_that("pz_set_value needs a target at the root and errors on multiple matches", {
  page <- local_form_page()
  f <- tempfile()
  writeLines("x", f)

  expect_error(pz_set_value(page, "x"), class = "paparazzi_error_target")
  expect_error(pz_set_files(page, f), class = "paparazzi_error_target")

  expect_error(
    pz_set_value(page, "x", target = "#the-form input[type=radio]"),
    class = "paparazzi_error_multiple"
  )
  expect_error(
    pz_set_files(page, f, target = ".dupfile"),
    class = "paparazzi_error_multiple"
  )
})

test_that("pz_set_value acts on the scope element of a scoped context", {
  page <- local_form_page()
  ctx <- pz_find(page, "#text")

  pz_set_value(ctx, "scoped")
  expect_equal(
    pz_evaluate(page, "document.getElementById('text').value"),
    "scoped"
  )
})

test_that("pz_set_files attaches files to a file input", {
  page <- local_form_page()
  f1 <- tempfile(fileext = ".txt")
  writeLines("hello", f1)
  f2 <- tempfile(fileext = ".txt")
  writeLines("world", f2)

  pz_set_files(page, f1, target = "#file")
  el <- "document.getElementById('file')"
  expect_equal(pz_evaluate(page, paste0(el, ".files.length")), 1)
  expect_equal(pz_evaluate(page, paste0(el, ".files[0].name")), basename(f1))
  expect_equal(
    pz_evaluate(page, paste0(el, ".files[0].size")),
    file.info(f1)$size
  )
  # setFileInputFiles produces a genuine, trusted change event.
  change <- log_ids(log_entries(page), "file", "change")
  expect_length(change, 1)
  expect_true(change[[1]]$isTrusted)

  pz_set_files(page, c(f1, f2), target = "#file-multi")
  el <- "document.getElementById('file-multi')"
  expect_equal(pz_evaluate(page, paste0(el, ".files.length")), 2)
  expect_equal(
    pz_evaluate(
      page,
      sprintf("Array.from(%s.files).map((f) => f.name).join('|')", el)
    ),
    paste(c(basename(f1), basename(f2)), collapse = "|")
  )
})

test_that("pz_set_files rejects non-file inputs and validates paths", {
  page <- local_form_page()
  f <- tempfile()
  writeLines("x", f)

  expect_error(
    pz_set_files(page, f, target = "#text"),
    class = "paparazzi_error_value"
  )

  expect_error(
    pz_set_files(page, tempfile(), target = "#file"),
    class = "paparazzi_error_input"
  )
  dir <- withr::local_tempdir()
  expect_error(
    pz_set_files(page, dir, target = "#file"),
    "is a directory, not a file",
    class = "paparazzi_error_input"
  )
  dir2 <- withr::local_tempdir()
  expect_error(
    pz_set_files(page, c(dir, dir2), target = "#file"),
    "are directories, not files",
    class = "paparazzi_error_input"
  )
  expect_error(
    pz_set_files(page, c(dir, tempfile()), target = "#file"),
    "doesn't exist",
    class = "paparazzi_error_input"
  )
  expect_error(pz_set_files(page, character(0), target = "#file"), "at least 1")
  expect_error(pz_set_files(page, NA, target = "#file"), "NA")
  expect_error(pz_set_files(page, f, "bogus", target = "#file"), "empty")
})

# --- Advanced interactions (pz_act_select_text, pz_act_scroll, pz_act_drag) on the
# advanced.html fixture; helpers in helper-advanced.R. ---

test_that("pz_act_select_text selects an exact substring across inline tags", {
  page <- local_advanced_page()

  page <- expect_invisible(
    pz_act_select_text(page, "galapagos penguins", target = "#rich")
  )
  # The window selection is the real thing: the match starts inside the
  # <em> and ends inside the <strong>, and reads back as one string.
  expect_equal(
    pz_evaluate(page, "window.getSelection().toString()"),
    "galapagos penguins"
  )
  expect_equal(
    pz_evaluate(page, "window.getSelection().anchorNode.parentElement.tagName"),
    "EM"
  )
  expect_equal(
    pz_evaluate(page, "window.getSelection().extentNode.parentElement.tagName"),
    "STRONG"
  )
})

test_that("recorded selection visually drags across a wrapped inline range", {
  skip_if_no_av()
  page <- local_advanced_page()

  pz_evaluate(
    page,
    "document.getElementById('rich').style.cssText = 'width:140px;font:20px monospace'"
  )
  ends <- pz_evaluate(
    page,
    "(() => {
      const el = document.getElementById('rich');
      const r = document.createRange();
      r.setStart(el.querySelector('em').firstChild, 0);
      r.setEnd(el.querySelector('strong').firstChild, 8);
      const rects = [...r.getClientRects()];
      const first = rects[0], last = rects.at(-1);
      return [[first.left, (first.top + first.bottom) / 2],
              [last.right, (last.top + last.bottom) / 2]];
    })()"
  )
  from <- unlist(ends[[1]])
  to <- unlist(ends[[2]])
  expect_gt(to[[2]], from[[2]])
  pz_act_select_text(page, "playful", target = "#editor")
  page <- page |> pz_stage(cursor_scale = 1)
  pz_record_start(page, withr::local_tempfile(fileext = ".mp4"), hold = c(0, 0))
  defer_record_stop(page)
  page |> pz_cursor_move("#editor", duration = 0)
  pz_evaluate(
    page,
    "(() => {
      window.__selectionMoves = [];
      window.__pzAdvLog = [];
      document.addEventListener('mousemove', e => {
        const root = document.getElementById('paparazzi-overlay-root').shadowRoot;
        const glide = root.querySelector('.pz-glide');
        const inner = root.querySelector('.pz-inner');
        const m = new DOMMatrixReadOnly(getComputedStyle(glide).transform);
        window.__selectionMoves.push({
          point: [e.clientX, e.clientY], cursor: [m.e, m.f],
          pressed: inner.style.transform === 'scale(0.8)',
          selected: window.getSelection().toString(),
          buttons: e.buttons, trusted: e.isTrusted
        });
      });
      return true;
    })()"
  )

  at_release <- list(selection = NA_character_, pressed = NA)
  real_cursor_press <- cursor_press
  local_mocked_bindings(
    cursor_press = function(ctx, pressed) {
      real_cursor_press(ctx, pressed)
      if (!pressed) {
        at_release <<- list(
          selection = pz_evaluate(ctx, "window.getSelection().toString()"),
          pressed = page_cursor(ctx$page)$pressed
        )
      }
      ctx_return(ctx)
    }
  )

  pz_act_select_text(page, "galapagos penguins", target = "#rich")

  expect_equal(at_release, list(selection = "", pressed = FALSE))
  expect_equal(
    pz_evaluate(page, "window.getSelection().toString()"),
    "galapagos penguins"
  )
  expect_equal(unname(cursor_overlay_state(page)[2:3]), to, tolerance = 0.01)
  expect_equal(
    c(page_cursor(page)$x, page_cursor(page)$y),
    to,
    tolerance = 0.01
  )
  expect_false(page_cursor(page)$pressed)
  expect_equal(cursor_overlay_scale(page), 1)
  expect_false(any(adv_log_types(adv_log(page)) %in% c("mousedown", "mouseup")))
  samples <- jsonlite::fromJSON(
    pz_evaluate(page, "JSON.stringify(window.__selectionMoves)"),
    simplifyVector = FALSE
  )
  if (length(samples) < 3L) {
    fail(
      "Selection never produced an approach, intermediate move, and final move"
    )
    return(invisible(FALSE))
  }
  expect_equal(unlist(samples[[1]]$point), from, tolerance = 1)
  expect_equal(unlist(samples[[length(samples)]]$point), to, tolerance = 1)
  expect_true(all(vapply(
    samples,
    function(s) s$trusted && s$buttons == 0,
    logical(1)
  )))
  expect_true(all(vapply(
    samples,
    function(s) identical(s$selected, ""),
    logical(1)
  )))
  points <- t(vapply(samples, function(s) unlist(s$point), numeric(2)))
  cursors <- t(vapply(samples, function(s) unlist(s$cursor), numeric(2)))
  segment <- to - from
  along <- as.vector(sweep(points, 2, from) %*% segment) / sum(segment^2)
  drawn <- as.vector(sweep(cursors, 2, from) %*% segment) / sum(segment^2)
  pressed <- vapply(samples, function(s) s$pressed, logical(1))
  expect_false(pressed[[1]])
  expect_true(all(pressed[-1]))
  on_path <- sweep(outer(along, segment), 2, from, "+")
  expect_lt(max(sqrt(rowSums((points - on_path)^2))), 2)
  expect_true(any(along > 0.15 & along < 0.85 & pressed))
  expect_true(any(drawn > 0.15 & drawn < 0.85 & pressed))
})

test_that("selecting text leaves a nonrecorded cursor where it was", {
  page <- local_advanced_page()
  page |> pz_cursor_show("#editor")
  before <- cursor_overlay_state(page)

  pz_act_select_text(page, "galapagos penguins", target = "#rich")

  expect_equal(cursor_overlay_state(page), before)
  expect_equal(
    pz_evaluate(page, "window.getSelection().toString()"),
    "galapagos penguins"
  )
  expect_false(any(adv_log_types(adv_log(page)) %in% c("mousedown", "mouseup")))
})

test_that("recorded selection respects disabled and explicitly hidden cursors", {
  skip_if_no_av()
  page <- local_advanced_page()
  page |> pz_cursor_show("#editor") |> pz_cursor_hide()
  before <- cursor_overlay_state(page)
  pz_record_start(page, withr::local_tempfile(fileext = ".mp4"), hold = c(0, 0))
  defer_record_stop(page)

  pz_act_select_text(page, "galapagos penguins", target = "#rich")

  expect_identical(page_cursor(page)$visibility, "hidden")
  expect_equal(cursor_overlay_state(page), before)
  expect_equal(
    pz_evaluate(page, "window.getSelection().toString()"),
    "galapagos penguins"
  )

  page <- pz_stage(page, cursor = FALSE)
  pz_act_select_text(page, "otters", target = "#editor")
  expect_equal(cursor_overlay_state(page), before)
  expect_equal(pz_evaluate(page, "window.getSelection().toString()"), "otters")
  expect_no_events(adv_log(page))
})

test_that("a range without client rects keeps selection instant while recording", {
  skip_if_no_av()
  page <- local_advanced_page()
  pz_record_start(page, withr::local_tempfile(fileext = ".mp4"), hold = c(0, 0))
  defer_record_stop(page)
  page |> pz_cursor_move("#editor", duration = 0)
  before <- cursor_overlay_state(page)
  pz_evaluate(
    page,
    "document.getElementById('rich').style.display = 'none'; window.__pzAdvLog = []"
  )

  pz_act_select_text(page, "galapagos penguins", target = "#rich")

  expect_equal(cursor_overlay_state(page), before)
  expect_false(page_cursor(page)$pressed)
  expect_equal(
    pz_evaluate(page, "window.getSelection().getRangeAt(0).toString()"),
    "galapagos penguins"
  )
  expect_length(adv_log(page), 0)
})

test_that("a failed selection carry releases the overlay press", {
  skip_if_no_av()
  page <- local_advanced_page()
  pz_record_start(page, withr::local_tempfile(fileext = ".mp4"), hold = c(0, 0))
  defer_record_stop(page)
  page |> pz_cursor_move("#rich", duration = 0)
  during <- NULL
  real_dispatch_mouse <- dispatch_mouse
  local_mocked_bindings(
    dispatch_mouse = function(ctx, action, target, type, ...) {
      if (isTRUE(page_cursor(ctx$page)$pressed)) {
        during <<- pz_evaluate(ctx, "window.getSelection().toString()")
        cli::cli_abort("simulated selection carry failure")
      }
      real_dispatch_mouse(ctx, action, target, type, ...)
    }
  )

  expect_error(
    pz_act_select_text(page, "galapagos penguins", target = "#rich"),
    "simulated selection carry failure"
  )

  expect_identical(during, "")
  expect_false(page_cursor(page)$pressed)
  expect_equal(cursor_overlay_scale(page), ctx_stage(page)$cursor_scale)
  expect_equal(
    pz_evaluate(page, "window.getSelection().toString()"),
    "galapagos penguins"
  )
  expect_false(any(adv_log_types(adv_log(page)) %in% c("mousedown", "mouseup")))
})

test_that("recorded selection re-derives its range after inline nodes change", {
  skip_if_no_av()
  page <- local_advanced_page()
  page <- page |> pz_stage(cursor_scale = 1, typing = "instant")
  pz_record_start(page, withr::local_tempfile(fileext = ".mp4"), hold = c(0, 0))
  defer_record_stop(page)
  page |> pz_cursor_move("#rich", duration = 0)
  pz_evaluate(
    page,
    "(() => {
      window.__changed = false;
      document.addEventListener('mousemove', function mutate() {
        const inner = document.getElementById('paparazzi-overlay-root').shadowRoot.querySelector('.pz-inner');
        if (inner.style.transform !== 'scale(0.8)') return;
        window.__beforeMutation = [window.getSelection().toString(), document.activeElement.id];
        document.getElementById('editor').innerHTML = 'sea <em>ot</em><strong>ters</strong> are playful';
        window.__changed = true;
        document.removeEventListener('mousemove', mutate);
      });
      return true;
    })()"
  )

  pz_act_select_text(page, "otters", target = "#editor")

  expect_true(pz_evaluate(page, "window.__changed"))
  expect_equal(unlist(pz_evaluate(page, "window.__beforeMutation")), c("", ""))
  expect_equal(pz_evaluate(page, "window.getSelection().toString()"), "otters")
  expect_true(pz_evaluate(page, "window.getSelection().anchorNode.isConnected"))
  expect_equal(
    pz_evaluate(page, "window.getSelection().anchorNode.parentElement.tagName"),
    "EM"
  )
  expect_equal(
    pz_evaluate(page, "window.getSelection().extentNode.parentElement.tagName"),
    "STRONG"
  )
  expect_equal(pz_evaluate(page, "document.activeElement.id"), "editor")

  pz_act_type(page, "penguins")
  replaced <- pz_evaluate(page, "document.getElementById('editor').textContent")
  # Native editing can preserve an inline boundary space as a nonbreaking space.
  expect_equal(
    gsub("\u00a0", " ", replaced, fixed = TRUE),
    "sea penguins are playful"
  )
})

test_that("recorded selection fails loudly when its text disappears during the carry", {
  skip_if_no_av()
  page <- local_advanced_page()
  page <- page |> pz_stage(cursor_scale = 1)
  pz_record_start(page, withr::local_tempfile(fileext = ".mp4"), hold = c(0, 0))
  defer_record_stop(page)
  page |> pz_cursor_move("#rich", duration = 0)
  pz_evaluate(
    page,
    "(() => {
      window.__changed = false;
      document.addEventListener('mousemove', function mutate() {
        const inner = document.getElementById('paparazzi-overlay-root').shadowRoot.querySelector('.pz-inner');
        if (inner.style.transform !== 'scale(0.8)') return;
        document.getElementById('editor').textContent = 'seals are playful';
        window.__changed = true;
        document.removeEventListener('mousemove', mutate);
      });
      return true;
    })()"
  )

  expect_error(
    pz_act_select_text(page, "otters", target = "#editor"),
    class = "paparazzi_error_text"
  )

  expect_true(pz_evaluate(page, "window.__changed"))
  expect_false(page_cursor(page)$pressed)
  expect_equal(cursor_overlay_scale(page), 1)
  expect_equal(pz_evaluate(page, "window.getSelection().toString()"), "")
})

test_that("recorded selection refuses a target detached during the carry", {
  skip_if_no_av()
  page <- local_advanced_page()
  page <- page |> pz_stage(cursor_scale = 1)
  pz_record_start(page, withr::local_tempfile(fileext = ".mp4"), hold = c(0, 0))
  defer_record_stop(page)
  page |> pz_cursor_move("#rich", duration = 0)
  pz_evaluate(
    page,
    "(() => {
      window.__changed = false;
      document.addEventListener('mousemove', function mutate() {
        const inner = document.getElementById('paparazzi-overlay-root').shadowRoot.querySelector('.pz-inner');
        if (inner.style.transform !== 'scale(0.8)') return;
        document.getElementById('editor').remove();
        window.__changed = true;
        document.removeEventListener('mousemove', mutate);
      });
      return true;
    })()"
  )

  expect_error(
    pz_act_select_text(page, "otters", target = "#editor"),
    class = "paparazzi_error_text"
  )

  expect_true(pz_evaluate(page, "window.__changed"))
  expect_false(page_cursor(page)$pressed)
  expect_equal(cursor_overlay_scale(page), 1)
  expect_equal(pz_evaluate(page, "window.getSelection().toString()"), "")
})

test_that("pz_act_select_text lets typing replace the selection", {
  page <- local_advanced_page()

  pz_act_select_text(page, "otters", target = "#editor")
  pz_act_type(page, "penguins")
  expect_equal(
    pz_evaluate(page, "document.getElementById('editor').textContent"),
    "penguins are playful"
  )
  # Scoped too: the focusing click pz_act_type() makes would collapse the
  # selection before the insert, so a scope element holding an active
  # selection is typed into directly.
  pz_evaluate(
    page,
    "document.getElementById('editor').textContent = 'otters are playful'"
  )
  ctx <- pz_find(page, "#editor")
  pz_act_select_text(ctx, "otters")
  pz_act_type(ctx, "penguins")
  expect_equal(
    pz_evaluate(page, "document.getElementById('editor').textContent"),
    "penguins are playful"
  )

  # Without a selection, the scoped path still clicks to focus: a
  # trusted mousedown on the editor, the insert at the click's caret.
  pz_evaluate(
    page,
    "document.getElementById('editor').textContent = 'otters are playful'"
  )
  ctx <- pz_find(page, "#editor")
  pz_act_type(ctx, "x")
  log <- adv_log(page)
  expect_true(any(vapply(
    log,
    function(e) {
      identical(e$type, "mousedown") &&
        identical(e$id, "editor") &&
        isTRUE(e$isTrusted)
    },
    logical(1)
  )))
  expect_equal(
    pz_evaluate(page, "document.getElementById('editor').textContent"),
    "otters are playfulx"
  )
})

local_held_selection_page <- function(setup = "", .env = parent.frame()) {
  page <- local_advanced_page(.env = .env)
  pz_evaluate(
    page,
    paste0(
      "(() => {
    document.body.innerHTML = `
      <section id='scope' style='width:500px;padding:30px'>
        <div id='host' contenteditable='true'><span id='first'>otters</span><span id='last'> are playful</span></div>
        <div id='second' contenteditable='true'>second editor</div>
      </section>
      <div id='outside' contenteditable='true'>outside editor</div>
      <button id='button'>Other focus</button>`;
    const host = document.getElementById('host');
    const first = document.getElementById('first');
    const last = document.getElementById('last');
    host.focus();
    const range = document.createRange();
    range.selectNodeContents(first);
    const sel = window.getSelection();
    sel.removeAllRanges();
    sel.addRange(range);
    ",
      setup,
      "
    window.__typingClicks = 0;
    document.addEventListener('mousedown', e => {
      if (e.isTrusted) window.__typingClicks++;
    });
  })()"
    )
  )
  page
}

test_that("scoped typing replaces a focused descendant's held selection", {
  page <- local_held_selection_page()
  ctx <- pz_find(page, "#scope")

  expect_invisible(pz_act_type(ctx, "penguins"))

  expect_equal(pz_get_text(page, "#host"), "penguins are playful")
  expect_equal(pz_evaluate(page, "window.__typingClicks"), 0)
  expect_equal(pz_evaluate(page, "document.activeElement.id"), "host")
})

test_that("scoped typing honors inherited editability across inline descendants", {
  page <- local_held_selection_page(
    "range.setStart(first.firstChild, 0); range.setEnd(last.firstChild, 4);"
  )
  ctx <- pz_find(page, "#scope")

  pz_act_type(ctx, "penguins")

  expect_equal(pz_get_text(page, "#host"), "penguins playful")
  expect_equal(pz_evaluate(page, "window.__typingClicks"), 0)
})

test_that("an explicit typing target takes precedence over its held selection", {
  page <- local_held_selection_page()
  ctx <- pz_find(page, "#scope")

  pz_act_type(ctx, "x", target = "#host")

  expect_match(pz_get_text(page, "#host"), "otters", fixed = TRUE)
  expect_match(pz_get_text(page, "#host"), "x", fixed = TRUE)
  expect_equal(pz_evaluate(page, "window.__typingClicks"), 1)
  expect_equal(pz_evaluate(page, "document.activeElement.id"), "host")
})

test_that("an editable scope still refocuses its held selection without clicking", {
  page <- local_held_selection_page(
    "document.getElementById('button').focus();"
  )
  ctx <- pz_find(page, "#host")
  expect_equal(pz_evaluate(page, "document.activeElement.id"), "button")
  expect_equal(pz_evaluate(page, "window.getSelection().toString()"), "otters")

  pz_act_type(ctx, "penguins")

  expect_equal(pz_get_text(page, "#host"), "penguins are playful")
  expect_equal(pz_evaluate(page, "window.__typingClicks"), 0)
  expect_equal(pz_evaluate(page, "document.activeElement.id"), "host")
})

test_that("a non-editable island outside the selection does not prevent replacement", {
  page <- local_held_selection_page(
    "first.insertAdjacentHTML('afterend', '<span contenteditable=false> frozen</span>');"
  )
  ctx <- pz_find(page, "#scope")

  pz_act_type(ctx, "penguins")

  expect_equal(pz_get_text(page, "#host"), "penguins frozen are playful")
  expect_equal(pz_evaluate(page, "window.__typingClicks"), 0)
})

held_selection_fallbacks <- c(
  "an unfocused descendant" = "document.getElementById('button').focus();",
  "a collapsed selection" = "range.collapse(true);",
  "no selection" = "sel.removeAllRanges();",
  "a selection outside the scope" = "const outside = document.getElementById('outside'); outside.focus(); range.selectNodeContents(outside);",
  "a selection crossing the scope" = "range.setEnd(document.getElementById('outside').firstChild, 7);",
  "endpoints in different editing hosts" = "range.setEnd(document.getElementById('second').firstChild, 6);",
  "an endpoint in a non-editable island" = "first.contentEditable = 'false';",
  "a range spanning a non-editable island" = "first.insertAdjacentHTML('afterend', '<span contenteditable=false> frozen</span>'); range.setStart(first.firstChild, 0); range.setEnd(last.firstChild, 4);",
  "a range spanning a nested editing host" = "first.insertAdjacentHTML('afterend', '<span contenteditable=false><span contenteditable=true>nested</span></span>'); range.setStart(first.firstChild, 0); range.setEnd(last.firstChild, 4);"
)

for (scenario in names(held_selection_fallbacks)) {
  test_that(paste("scoped typing still clicks for", scenario), {
    page <- local_held_selection_page(held_selection_fallbacks[[scenario]])
    ctx <- pz_find(page, "#scope")

    pz_act_type(ctx, "x")

    expect_equal(pz_evaluate(page, "window.__typingClicks"), 1)
  })
}

test_that("scoped typing replaces a selected word in a task title", {
  page <- local_page(pz_example("tasks"))
  task <- pz_find(
    page,
    pz_loc(".task", match = pz_regex("Book dentist appointment", fixed = TRUE))
  )

  task |>
    pz_act_click(".task-edit") |>
    pz_act_select_text("dentist", target = ".task-title") |>
    pz_act_type("eye doctor") |>
    pz_act_press("Enter")

  expect_equal(pz_get_text(task, ".task-title"), "Book eye doctor appointment")
})

test_that("pz_act_select_text selects part or all of an input value", {
  page <- local_select_values_page()

  page <- expect_invisible(
    pz_act_select_text(page, "brave", target = "#field")
  )
  state <- selection_state(page, "field")
  expect_equal(state$text, "brave")
  expect_equal(c(state$start, state$end), c(6, 11))
  expect_true(state$focused)

  pz_act_select_text(page, "hello brave new world", target = "#field")
  state <- selection_state(page, "field")
  expect_equal(c(state$start, state$end), c(0, 21))

  # A masked value selects like any other; the match is on the real value.
  pz_act_select_text(page, "hunter2 hunter2", target = "#secret")
  expect_equal(selection_state(page, "secret")$text, "hunter2 hunter2")
})

test_that("typing replaces a selected input value, at the root and in a scope", {
  page <- local_select_values_page()

  pz_act_select_text(page, "brave", target = "#field")
  pz_act_type(page, "kind")
  expect_equal(pz_get_value(page, target = "#field"), "hello kind new world")

  # Scoped to the input itself: the focusing click pz_act_type() normally
  # makes would collapse the selection, so a held form selection is kept.
  ctx <- pz_find(page, "#field")
  pz_act_select_text(ctx, "new world")
  pz_act_type(ctx, "again")
  expect_equal(pz_get_value(page, target = "#field"), "hello kind again")

  # Scoped to a container: the focused control inside it holds the selection.
  pz_evaluate(
    page,
    "document.body.insertAdjacentHTML('beforeend', '<div id=\"wrap\"><input id=\"inner\" value=\"inner value\"></div>')"
  )
  wrap <- pz_find(page, "#wrap")
  pz_act_select_text(wrap, "value", target = "#inner")
  pz_act_type(wrap, "text")
  expect_equal(pz_get_value(page, target = "#inner"), "inner text")
})

test_that("pz_act_select_text selects within a multiline textarea value", {
  page <- local_select_values_page()

  pz_act_select_text(page, "second line", target = "#notes")
  state <- selection_state(page, "notes")
  expect_equal(state$text, "second line")
  expect_equal(c(state$start, state$end), c(11, 22))
  expect_true(state$focused)

  # A match can span the line break.
  pz_act_select_text(page, "line\nsecond", target = "#notes")
  expect_equal(selection_state(page, "notes")$text, "line\nsecond")

  pz_act_type(page, " / ")
  expect_equal(
    pz_get_value(page, target = "#notes"),
    "first  /  line\nthird line"
  )

  pz_act_select_text(page, "first  /  line\nthird line", target = "#notes")
  pz_act_type(page, "gone")
  expect_equal(pz_get_value(page, target = "#notes"), "gone")
})

test_that("pz_act_select_text still selects DOM text and contenteditable text", {
  page <- local_select_values_page()

  pz_act_select_text(page, "text here", target = "#plain")
  expect_equal(selection_state(page, "plain")$text, "text here")
  expect_false(selection_state(page, "plain")$focused)

  pz_act_select_text(page, "playful", target = "#editor")
  expect_equal(selection_state(page, "editor")$text, "playful")
  expect_true(selection_state(page, "editor")$focused)
  pz_act_type(page, "fierce")
  expect_equal(
    pz_evaluate(page, "document.getElementById('editor').textContent"),
    "otters are fierce"
  )
})

test_that("pz_act_select_text errors clearly on form values it can't select", {
  page <- local_select_values_page()

  expect_error(
    pz_act_select_text(page, "absent", target = "#field"),
    class = "paparazzi_error_text"
  )
  expect_error(
    pz_act_select_text(page, "absent", target = "#notes"),
    "No \"absent\""
  )
  expect_error(
    pz_act_select_text(page, "example", target = "#email"),
    "email"
  )
  expect_error(
    pz_act_select_text(page, "example", target = "#email"),
    class = "paparazzi_error_text"
  )
  expect_error(
    pz_act_select_text(page, "", target = "#field"),
    class = "paparazzi_error_input"
  )
})

test_that("recorded selection of an input value rests on the control", {
  skip_if_no_av()
  page <- local_select_values_page()
  pz_record_start(page, withr::local_tempfile(fileext = ".mp4"), hold = c(0, 0))
  defer_record_stop(page)
  pz_evaluate(
    page,
    "(() => {
      window.__pointerEvents = [];
      for (const type of ['mousedown', 'mouseup', 'click']) {
        document.addEventListener(type, e => window.__pointerEvents.push(type));
      }
    })()"
  )

  pz_act_select_text(page, "brave", target = "#field")

  state <- selection_state(page, "field")
  expect_equal(state$text, "brave")
  expect_true(state$focused)
  expect_false(page_cursor(page)$pressed)
  expect_length(pz_evaluate(page, "window.__pointerEvents"), 0)
  rect <- pz_evaluate(
    page,
    "(() => { const r = document.getElementById('field').getBoundingClientRect(); return [r.left, r.right, r.top, r.bottom]; })()"
  )
  cur <- page_cursor(page)
  expect_gte(cur$x, rect[[1]])
  expect_lte(cur$x, rect[[2]])
  expect_gte(cur$y, rect[[3]])
  expect_lte(cur$y, rect[[4]])

  pz_act_type(page, "kind")
  expect_equal(pz_get_value(page, target = "#field"), "hello kind new world")
})

test_that("pz_act_select_text errors on absent text, emptiness, and multiple matches", {
  page <- local_advanced_page()

  expect_error(
    pz_act_select_text(page, "no such text", target = "#rich"),
    class = "paparazzi_error_text"
  )
  expect_error(
    pz_act_select_text(page, ""),
    class = "paparazzi_error_input"
  )
  expect_error(
    pz_act_select_text(page, "duplicate", target = ".dup-select"),
    class = "paparazzi_error_multiple"
  )
  expect_error(
    pz_act_select_text(page, "otters"),
    class = "paparazzi_error_target"
  )
})

test_that("pz_act_scroll scrolls the page by, to a direction, and a target into view", {
  page <- local_advanced_page()

  page <- expect_invisible(pz_act_scroll(page, by = c(0, 300), duration = 0.1))
  expect_equal(pz_evaluate(page, "window.scrollY"), 300)

  pz_act_scroll(page, to = "bottom")
  expect_true(pz_evaluate(
    page,
    "window.scrollY === document.documentElement.scrollHeight - window.innerHeight"
  ))
  pz_act_scroll(page, to = "top")
  expect_equal(pz_evaluate(page, "window.scrollY"), 0)

  pz_act_scroll(page, target = "#tall-bottom")
  y <- pz_evaluate(
    page,
    "document.getElementById('tall-bottom').getBoundingClientRect().y"
  )
  expect_true(y >= 0 && y < pz_evaluate(page, "window.innerHeight"))
})

test_that("pz_act_scroll by and to act on the scope's scroll container", {
  page <- local_advanced_page()

  # The scope element itself is scrollable: it is the container.
  ctx <- pz_find(page, "#scroller")
  ctx <- expect_invisible(pz_act_scroll(ctx, by = c(0, 120)))
  expect_equal(
    pz_evaluate(page, "document.getElementById('scroller').scrollTop"),
    120
  )
  pz_act_scroll(ctx, to = "bottom")
  expect_true(pz_evaluate(
    page,
    paste(
      "document.getElementById('scroller').scrollTop ===",
      "document.getElementById('scroller').scrollHeight -",
      "document.getElementById('scroller').clientHeight"
    )
  ))

  # A scope inside a scrollable container resolves up to it, and the
  # page never moves.
  ctx <- pz_find(page, "#deep-item")
  pz_act_scroll(ctx, to = "top")
  pz_act_scroll(ctx, by = c(0, 40))
  expect_equal(
    pz_evaluate(page, "document.getElementById('scroller').scrollTop"),
    40
  )
  expect_equal(pz_evaluate(page, "window.scrollY"), 0)
})

test_that("pz_act_scroll validates its modes", {
  page <- local_advanced_page()

  expect_error(pz_act_scroll(page), class = "paparazzi_error_input")
  expect_error(
    pz_act_scroll(page, target = "#rich", by = c(0, 100)),
    class = "paparazzi_error_input"
  )
  expect_error(
    pz_act_scroll(page, to = "bottom", by = c(0, 100)),
    class = "paparazzi_error_input"
  )
  expect_error(
    pz_act_scroll(page, by = "lots"),
    class = "paparazzi_error_input"
  )
  expect_error(
    pz_act_scroll(page, by = 100, duration = -1),
    class = "rlang_error"
  )
  expect_error(
    pz_act_scroll(page, to = "top", duration = Inf),
    class = "rlang_error"
  )
  expect_error(
    pz_act_scroll(page, target = "#rich", duration = "slow"),
    class = "rlang_error"
  )
  expect_error(
    pz_act_scroll(page, to = "sideways"),
    class = "paparazzi_error_input"
  )

  # A multi-match scope has no single container to scroll: both
  # modes error instead of acting on the first match.
  ctx <- pz_find(page, ".dup-select")
  expect_error(
    pz_act_scroll(ctx, by = c(0, 50)),
    class = "paparazzi_error_multiple"
  )
  expect_error(
    pz_act_scroll(ctx, to = "top"),
    class = "paparazzi_error_multiple"
  )
  expect_equal(pz_evaluate(page, "window.scrollY"), 0)
})

test_that("pz_act_scroll by takes an integer offset and surfaces page errors", {
  page <- local_advanced_page()

  # A scalar integer offset is a JSON number, not the invalid literal
  # "100L" the old serialization produced.
  pz_act_scroll(page, by = 100L)
  expect_equal(pz_evaluate(page, "window.scrollY"), 100)

  # A page-side evaluation error surfaces instead of the scroll
  # silently not happening.
  pz_evaluate(
    page,
    "document.documentElement.scrollBy = function () { throw new Error('no scrolling'); };"
  )
  expect_error(
    pz_act_scroll(page, by = c(0, 100)),
    class = "paparazzi_error_js"
  )
})

test_that("pz_act_drag moves a mouse-dragged element onto the destination", {
  page <- local_advanced_page()

  page <- expect_invisible(pz_act_drag(page, "#dragbox", "#dropzone"))

  # The fixture's box follows the pointer while held, so it ends
  # centered where the drag dropped it.
  box <- element_center(page, "#dragbox")
  zone <- element_center(page, "#dropzone")
  expect_lt(abs(box[[1]] - zone[[1]]), 2)
  expect_lt(abs(box[[2]] - zone[[2]]), 2)

  # Real, trusted pointer input in order: down on the box, a move, up.
  log <- adv_log(page)
  expect_true(all(
    adv_log_types(log) %in%
      c("mousemove", "mousedown", "mouseup")
  ))
  box_types <- adv_log_types(log, "dragbox")
  expect_true("mousedown" %in% box_types)
  expect_lt(
    match("mousedown", box_types),
    match("mouseup", box_types)
  )
  moused <- log[vapply(
    log,
    function(e) {
      identical(e$type, "mousedown") && identical(e$id, "dragbox")
    },
    logical(1)
  )][[1]]
  expect_true(moused$isTrusted)
  # A non-draggable source never starts an HTML5 drag.
  expect_false("dragstart" %in% adv_log_types(log))
})

test_that("pz_act_drag moves the cursor to the source before the destination", {
  page <- local_advanced_page()
  source <- element_center(page, "#dragbox")
  destination <- element_center(page, "#dropzone")
  seen <- list()
  local_mocked_bindings(
    stage_move_cursor = function(ctx, point) {
      seen <<- c(seen, list(point))
      invisible(ctx)
    }
  )

  pz_act_drag(page, "#dragbox", to = "#dropzone")

  expect_false(isTRUE(all.equal(source, destination, check.attributes = FALSE)))
  # The seam's point now carries the resolved target's rect for
  # glide-entry timing; compare the coordinates only.
  expect_equal(unname(seen[[1]]), unname(source), ignore_attr = TRUE)
  expect_equal(length(seen), 1L)
})

test_that("pz_act_drag drops at a by offset from the source", {
  page <- local_advanced_page()
  before <- pz_evaluate(
    page,
    paste(
      "(() => { const r = document.getElementById('dragbox').getBoundingClientRect();",
      "return [r.x + r.width / 2, r.y + r.height / 2]; })()"
    )
  )

  pz_act_drag(page, "#dragbox", by = c(80, 0))
  after <- pz_evaluate(
    page,
    paste(
      "(() => { const r = document.getElementById('dragbox').getBoundingClientRect();",
      "return [r.x + r.width / 2, r.y + r.height / 2]; })()"
    )
  )

  expect_lt(abs(after[[1]] - (before[[1]] + 80)), 2)
  expect_lt(abs(after[[2]] - before[[2]]), 2)
})

test_that("pz_act_drag routes an HTML5 source through the drag pipeline", {
  page <- local_advanced_page()

  pz_act_drag(page, "#draggable", "#dropzone")

  # The page's own dragstart ran (trusted) and its payload survived to
  # the drop, which the dropzone records.
  expect_equal(
    pz_evaluate(page, "document.getElementById('dropzone').textContent"),
    "got:payload-123"
  )
  log <- adv_log(page)
  types <- adv_log_types(log)
  expect_true("dragstart" %in% types)
  expect_true("dragend" %in% types)
  expect_true("drop" %in% types)
  starts <- log[vapply(
    log,
    function(e) {
      identical(e$type, "dragstart") && identical(e$id, "draggable")
    },
    logical(1)
  )][[1]]
  expect_true(starts$isTrusted)
  drops <- log[vapply(
    log,
    function(e) {
      identical(e$type, "drop") && identical(e$id, "dropzone")
    },
    logical(1)
  )][[1]]
  expect_true(drops$isTrusted)
})

test_that("a recorded HTML5 drag drops and rests the overlay on the target", {
  skip_if_no_av()
  page <- local_advanced_page()
  page <- page |> pz_stage(pause = 0)
  page |>
    pz_record_start(
      withr::local_tempfile(fileext = ".mp4"),
      fps = 10,
      hold = c(0, 0)
    )
  defer_record_stop(page)

  # Cursor pre-placed on the source: the carry, not the approach glide.
  page |> pz_cursor_move("#draggable", duration = 0)
  pz_act_drag(page, "#draggable", "#dropzone")

  # The drop still lands with the page's payload.
  expect_equal(
    pz_evaluate(page, "document.getElementById('dropzone').textContent"),
    "got:payload-123"
  )

  # The overlay cursor ends on the drop point.
  state <- cursor_overlay_state(page)
  drop <- unlist(pz_evaluate(
    page,
    paste(
      "(() => { const r = document.getElementById('dropzone').getBoundingClientRect();",
      "return [r.x + r.width / 2, r.y + r.height / 2]; })()"
    )
  ))
  expect_lt(abs(state[[2]] - drop[[1]]), 2)
  expect_lt(abs(state[[3]] - drop[[2]]), 2)
  pz_record_stop(page)
})

test_that("a recorded mouse drag drops and rests the overlay on the target", {
  skip_if_no_av()
  page <- local_advanced_page()
  page <- page |> pz_stage(pause = 0)
  page |>
    pz_record_start(
      withr::local_tempfile(fileext = ".mp4"),
      fps = 10,
      hold = c(0, 0)
    )
  defer_record_stop(page)

  # Cursor pre-placed on the source: the carry, not the approach glide.
  page |> pz_cursor_move("#dragbox", duration = 0)
  pz_act_drag(page, "#dragbox", "#dropzone")

  # The page sees held moves streamed along the carry, so the box
  # follows the pointer through the glide and ends at the zone.
  box <- element_center(page, "#dragbox")
  zone <- element_center(page, "#dropzone")
  expect_lt(abs(box[[1]] - zone[[1]]), 2)
  expect_lt(abs(box[[2]] - zone[[2]]), 2)

  # The overlay cursor ends on the drop point.
  state <- cursor_overlay_state(page)
  expect_lt(abs(state[[2]] - zone[[1]]), 2)
  expect_lt(abs(state[[3]] - zone[[2]]), 2)
  pz_record_stop(page)
})

test_that("a recorded mouse drag streams held moves that follow the cursor", {
  skip_if_no_av()
  page <- local_advanced_page()
  page <- page |> pz_stage(pause = 0)
  page |>
    pz_record_start(
      withr::local_tempfile(fileext = ".mp4"),
      fps = 10,
      hold = c(0, 0)
    )
  defer_record_stop(page)

  page |> pz_cursor_move("#dragbox", duration = 0)
  from <- element_center(page, "#dragbox")
  to <- element_center(page, "#dropzone")
  # Page-side log of each held move: the dispatched point, the box the
  # page just moved (this listener is registered after the fixture's),
  # and the overlay cursor's rendered position, read after the drag.
  # Sampling per dispatched move pins samples to the carry steps; a
  # frame-driven sampler can skip the mid-carry window under load.
  pz_evaluate(
    page,
    "(() => {
      window.__carryLog = [];
      document.addEventListener('mousemove', (e) => {
        if (e.buttons !== 1) return;
        const glide = document.getElementById('paparazzi-overlay-root')?.shadowRoot?.querySelector('.pz-glide');
        let cursor = [-1, -1];
        if (glide) {
          const m = new DOMMatrixReadOnly(getComputedStyle(glide).transform);
          cursor = [m.e, m.f];
        }
        const r = document.getElementById('dragbox').getBoundingClientRect();
        window.__carryLog.push({
          point: [e.clientX, e.clientY],
          cursor: cursor,
          box: [r.x + r.width / 2, r.y + r.height / 2]
        });
      });
      return true;
    })()"
  )
  pz_act_drag(page, "#dragbox", "#dropzone")

  # More than one held move lands between the press and the release.
  types <- adv_log_types(adv_log(page))
  down <- match("mousedown", types)
  up <- match("mouseup", types)
  between <- if (up - down > 1) types[(down + 1):(up - 1)] else character(0)
  expect_gt(sum(between == "mousemove"), 1)

  # The box tracks the pointer through the carry, not just at arrival:
  # mid-carry samples have the box at the dispatched point. The box
  # follows the event coordinates exactly (grab at the box center), so
  # the drift is sub-pixel; comparing against the overlay cursor instead
  # would couple the assertion to the overlay's own glide schedule,
  # which lags the dispatched stream under load.
  samples <- jsonlite::fromJSON(
    pz_evaluate(page, "JSON.stringify(window.__carryLog)"),
    simplifyVector = FALSE
  )
  pts <- t(vapply(samples, function(s) unlist(s$point), numeric(2)))
  cur <- t(vapply(samples, function(s) unlist(s$cursor), numeric(2)))
  box <- t(vapply(samples, function(s) unlist(s$box), numeric(2)))
  seg <- to - from
  along <- as.vector(sweep(pts, 2, from) %*% seg) / sum(seg^2)
  mid <- along > 0.15 & along < 0.85
  expect_gte(sum(mid), 1)
  drift <- sqrt((box[mid, 1] - pts[mid, 1])^2 + (box[mid, 2] - pts[mid, 2])^2)
  expect_lt(max(drift), 2)

  # The overlay cursor itself travels the segment during the carry, on
  # its own easing schedule. It shares the carry's total duration with
  # the dispatched stream, so scheduling jitter can only trail it by so
  # much: beyond half the segment the video would show the box detached
  # from the cursor.
  overlay_along <- as.vector(sweep(cur, 2, from) %*% seg) / sum(seg^2)
  expect_true(any(cur[, 1] >= 0 & overlay_along > 0.15 & overlay_along < 0.85))
  valid <- mid & cur[, 1] >= 0
  expect_true(all(abs(overlay_along[valid] - along[valid]) < 0.5))
  pz_record_stop(page)
})

test_that("a recorded HTML5 drag streams drag events along the carry", {
  skip_if_no_av()
  page <- local_task_page(width = 800, height = 900)
  page <- page |> pz_stage(pause = 0)
  page |>
    pz_record_start(
      withr::local_tempfile(fileext = ".mp4"),
      fps = 10,
      hold = c(0, 0)
    )
  defer_record_stop(page)

  drag_source <- ".task:nth-child(5) .task-drag-handle"
  drop_target <- ".task:first-child .task-drag-handle"
  from <- element_center(page, drag_source)
  to <- element_center(page, drop_target)
  page |> pz_cursor_move(drag_source, duration = 0)
  expect_identical(attr(cursor_overlay_state(page), "icon"), "grab")
  # Event log and a hover/dragging/cursor sampler, both page-side and
  # read after the drag.
  pz_evaluate(
    page,
    "(() => {
      const row = (el) => {
        const li = el && el.closest ? el.closest('.task') : null;
        const t = li && li.querySelector('.task-title');
        return t ? t.textContent.trim() : null;
      };
      window.__dragLog = [];
      ['dragstart', 'dragenter', 'dragover', 'dragleave', 'drop', 'dragend', 'mouseup', 'click']
        .forEach((type) => {
          document.addEventListener(type, (e) => {
            window.__dragLog.push({ type: type, row: row(e.target) });
          }, true);
        });
      window.__carrySamples = [];
      const titles = (sel) => [...document.querySelectorAll(sel)]
        .map((li) => li.querySelector('.task-title').textContent.trim());
      const overlay = () => document.getElementById('paparazzi-overlay-root')?.shadowRoot;
      const visibleIcon = () => {
        const icon = [...(overlay()?.querySelectorAll('.pz-icon') || [])]
          .find((svg) => getComputedStyle(svg).visibility === 'visible');
        return icon ? icon.classList[1].slice('pz-icon-'.length) : null;
      };
      // Sample in the dragover handler: one sample per dispatched carry
      // step, positioned by the event's own coordinates. A wall-clock
      // sampler races the carry and can skip the early stretch entirely
      // when timers coalesce under load.
      document.addEventListener('dragover', (e) => {
        const glide = overlay()?.querySelector('.pz-glide');
        let cursor = [-1, -1];
        if (glide) {
          const m = new DOMMatrixReadOnly(getComputedStyle(glide).transform);
          cursor = [m.e, m.f];
        }
        window.__carrySamples.push({
          point: [e.clientX, e.clientY],
          cursor: cursor,
          hover: titles('.task:hover'),
          dragging: titles('.task.dragging'),
          icon: visibleIcon()
        });
      }, true);
      return true;
    })()"
  )

  pz_act_drag(page, drag_source, drop_target)

  # Carry samples pin to the dispatched dragover points, so the early
  # and mid windows below slice the carry's own schedule. The drop row
  # never shows hover styling during the carry (the real pointer stays
  # by the source), and the dragstart styling persists.
  samples <- jsonlite::fromJSON(
    pz_evaluate(page, "JSON.stringify(window.__carrySamples)"),
    simplifyVector = FALSE
  )
  pts <- t(vapply(samples, function(s) unlist(s$point), numeric(2)))
  cur <- t(vapply(samples, function(s) unlist(s$cursor), numeric(2)))
  seg <- to - from
  along <- as.vector(sweep(pts, 2, from) %*% seg) / sum(seg^2)
  icons <- vapply(samples, function(s) s$icon %||% NA_character_, character(1))
  dragging_source <- vapply(
    samples,
    function(s) "Water the plants" %in% unlist(s$dragging),
    logical(1)
  )
  early_drag <- dragging_source & along >= 0 & along < 0.2
  expect_true(any(early_drag))
  expect_true(all(icons[early_drag] == "grabbing"))
  expect_identical(attr(cursor_overlay_state(page), "icon"), "grab")

  mid <- along > 0.15 & along < 0.85
  expect_gte(sum(mid), 1)
  # The overlay cursor itself travels the segment during the carry, on
  # the same easing schedule as the dispatched points.
  overlay_along <- as.vector(sweep(cur, 2, from) %*% seg) / sum(seg^2)
  expect_true(any(cur[, 1] >= 0 & overlay_along > 0.15 & overlay_along < 0.85))

  mid_samples <- samples[mid]
  hovers <- function(s) unlist(s$hover)
  expect_false(any(vapply(
    mid_samples,
    function(s) "Renew passport" %in% hovers(s),
    logical(1)
  )))
  expect_true(all(vapply(
    mid_samples,
    function(s) "Water the plants" %in% unlist(s$dragging),
    logical(1)
  )))

  # Dispatch cadence can skip rows, but encountered rows stay in path order.
  log <- jsonlite::fromJSON(
    pz_evaluate(page, "JSON.stringify(window.__dragLog)"),
    simplifyVector = FALSE
  )
  types <- vapply(log, function(e) e$type, character(1))
  rows <- vapply(log, function(e) e$row %||% NA_character_, character(1))
  enters <- rows[types == "dragenter" & !is.na(rows)]
  enters <- enters[c(TRUE, enters[-1] != enters[-length(enters)])]
  at <- match(
    enters,
    c("Return library books", "Book dentist appointment", "File tax return")
  )
  at <- at[!is.na(at)]
  expect_gte(length(at), 1L)
  expect_true(all(diff(at) > 0))

  # The drop and dragend land with the payload, and the release around
  # the intercepted drag produces no stray mouseup or click.
  expect_true("drop" %in% types)
  expect_true("dragend" %in% types)
  expect_false(any(types %in% c("mouseup", "click")))
  expect_equal(
    pz_evaluate(
      page,
      "document.querySelector('.task:first-child .task-title').textContent.trim()"
    ),
    "Water the plants"
  )
  # The real pointer ends at the drop point with the cursor: the row
  # now there shows hover.
  expect_equal(
    unlist(pz_evaluate(
      page,
      "[...document.querySelectorAll('.task:hover')].map((li) => li.querySelector('.task-title').textContent.trim())"
    )),
    "Water the plants"
  )
  pz_record_stop(page)
})

test_that("a failed staged HTML5 carry restores the resting cursor icon", {
  skip_if_no_av()
  page <- local_task_page(width = 800, height = 900)
  page <- page |> pz_stage(pause = 0)
  pz_record_start(page, withr::local_tempfile(fileext = ".mp4"), hold = c(0, 0))
  defer_record_stop(page)

  source <- ".task:nth-child(5) .task-drag-handle"
  target <- ".task:first-child .task-drag-handle"
  page |> pz_cursor_move(source, duration = 0)
  expect_identical(attr(cursor_overlay_state(page), "icon"), "grab")

  local_mocked_bindings(
    stage_drag_carry = function(ctx, from, to, step) {
      cli::cli_abort("simulated carry failure")
    }
  )

  expect_error(pz_act_drag(page, source, target), "simulated carry failure")

  expect_false(page_cursor(page)$pressed)
  expect_false(
    pz_evaluate(
      page,
      "document.querySelector('.task-list').classList.contains('dragging')"
    )
  )
  expect_identical(attr(cursor_overlay_state(page), "icon"), "grab")
  pz_record_stop(page)
})

test_that("HTML5 carry checkpoints dispatch dragenter in path order", {
  skip_if_no_av()
  page <- local_task_page(width = 800, height = 900)
  page <- page |> pz_stage(pause = 0)
  pz_record_start(page, withr::local_tempfile(fileext = ".mp4"), hold = c(0, 0))
  defer_record_stop(page)

  pz_evaluate(
    page,
    "window.__enteredRows = [];
     document.addEventListener('dragenter', e => {
       const row = e.target.closest('.task');
       if (row) window.__enteredRows.push(row.querySelector('.task-title').textContent.trim());
     });"
  )

  # Fixed checkpoints separate event dispatch from live capture cadence.
  local_mocked_bindings(
    stage_drag_carry = function(ctx, from, to, step) {
      for (target in c(
        ".task:nth-child(4)",
        ".task:nth-child(3)",
        ".task:nth-child(2)"
      )) {
        step(setNames(element_center(ctx, target), c("x", "y")))
      }
    }
  )

  pz_act_drag(page, ".task:nth-child(5)", ".task:first-child")
  entered <- unlist(pz_evaluate(page, "window.__enteredRows"))
  intermediate <- c(
    "Return library books",
    "Book dentist appointment",
    "File tax return"
  )
  expect_equal(unique(entered[entered %in% intermediate]), intermediate)

  expect_equal(
    pz_evaluate(
      page,
      "document.querySelector('.task:first-child .task-title').textContent.trim()"
    ),
    "Water the plants"
  )
  pz_record_stop(page)
})

test_that("a failed staged mouse press does not dispatch a stray mouseup", {
  skip_if_no_av()
  page <- local_advanced_page()
  page <- page |> pz_stage(pause = 0)
  page |>
    pz_record_start(
      withr::local_tempfile(fileext = ".mp4"),
      fps = 10,
      hold = c(0, 0)
    )
  defer_record_stop(page)
  page |> pz_cursor_move("#dragbox", duration = 0)

  real_dispatch_mouse <- dispatch_mouse
  local_mocked_bindings(
    dispatch_mouse = function(ctx, action, target, type, ...) {
      if (type == "mousePressed") {
        cli::cli_abort("simulated mouse press failure")
      }
      real_dispatch_mouse(ctx, action, target, type, ...)
    }
  )
  expect_error(
    pz_act_drag(page, "#dragbox", "#dropzone"),
    "simulated mouse press failure"
  )

  expect_false("mouseup" %in% adv_log_types(adv_log(page)))
  expect_false(page_cursor(page)$pressed)
  expect_equal(cursor_overlay_scale(page), ctx_stage(page)$cursor_scale)
  pz_record_stop(page)
})

test_that("a mid-carry dispatch failure propagates and the drag still releases", {
  skip_if_no_av()
  page <- local_advanced_page()
  page <- page |> pz_stage(pause = 0)
  page |>
    pz_record_start(
      withr::local_tempfile(fileext = ".mp4"),
      fps = 10,
      hold = c(0, 0)
    )
  defer_record_stop(page)

  page |> pz_cursor_move("#dragbox", duration = 0)
  real_dispatch_mouse <- dispatch_mouse
  held <- 0L
  local_mocked_bindings(
    dispatch_mouse = function(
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
      if (type == "mouseMoved" && buttons == 1) {
        held <<- held + 1L
        if (held == 2L) {
          cli::cli_abort("simulated mid-carry dispatch failure")
        }
      }
      real_dispatch_mouse(
        ctx,
        action,
        target,
        type,
        point,
        button,
        buttons,
        clickCount,
        call = call
      )
    }
  )
  expect_error(
    pz_act_drag(page, "#dragbox", "#dropzone"),
    "simulated mid-carry dispatch failure"
  )

  expect_equal(cursor_overlay_scale(page), ctx_stage(page)$cursor_scale)

  # The exit defer released the held button: the page saw a mouseup
  # after the press, so a following drag works.
  types <- adv_log_types(adv_log(page))
  up <- match("mouseup", types)
  expect_false(is.na(up))
  expect_gt(up, match("mousedown", types))
  pz_act_drag(page, "#dragbox", "#dropzone")
  box <- element_center(page, "#dragbox")
  zone <- element_center(page, "#dropzone")
  expect_lt(abs(box[[1]] - zone[[1]]), 2)
  expect_lt(abs(box[[2]] - zone[[2]]), 2)
  pz_record_stop(page)
})

test_that("without a recording both drag paths stay instant", {
  page <- local_advanced_page()
  pauses <- numeric()
  local_mocked_bindings(
    pump_loop = function(loop, duration, ...) {
      pauses <<- c(pauses, duration)
    }
  )

  # HTML5 first: the mouse drag parks #dragbox over #dropzone, which
  # would then block the HTML5 drag's destination probe.
  pz_act_drag(page, "#draggable", "#dropzone")
  pz_act_drag(page, "#dragbox", "#dropzone")
  expect_length(pauses, 0L)
  expect_equal(
    pz_evaluate(page, "document.getElementById('dropzone').textContent"),
    "got:payload-123"
  )
})

test_that("pz_act_drag validates its input and errors on multiple matches", {
  page <- local_advanced_page()

  for (preview in list(NULL, NA, 1, "true", c(TRUE, FALSE))) {
    expect_error(
      pz_act_drag(page, "#draggable", "#dropzone", preview = preview),
      "preview"
    )
  }
  expect_error(
    pz_act_drag(page, "#draggable", "#dropzone", FALSE),
    "must be empty"
  )

  expect_error(pz_act_drag(page, "#dragbox"), class = "paparazzi_error_input")
  expect_error(
    pz_act_drag(page, "#dragbox", "#dropzone", by = c(10, 10)),
    class = "paparazzi_error_input"
  )

  expect_error(
    pz_act_drag(page, ".dup-select", "#dropzone"),
    class = "paparazzi_error_multiple"
  )
  expect_error(
    pz_act_drag(page, "#dragbox", ".dup-select"),
    class = "paparazzi_error_multiple"
  )
})

test_that("pz_act_drag requires a destination when `to` is NULL", {
  page <- local_advanced_page()

  # An explicit to = NULL is absent, not document.body.
  expect_error(
    pz_act_drag(page, "#dragbox", NULL),
    class = "paparazzi_error_input"
  )
})

test_that("pz_act_drag handles uppercase draggable values case-insensitively", {
  page <- local_advanced_page()

  # An uppercase draggable keyword still routes through the HTML5 pipeline.
  pz_act_drag(page, "#draggable-uc", "#dropzone")
  expect_equal(
    pz_evaluate(page, "document.getElementById('dropzone').textContent"),
    "got:payload-uc"
  )
})

test_that("pz_act_drag refuses a destination outside the viewport after scrolling the source", {
  page <- local_advanced_page()

  # Bringing a far source into view pushes the destination out of the
  # viewport; the drag errors instead of dropping on empty space.
  expect_error(
    pz_act_drag(page, "#tall-bottom", "#editor"),
    regexp = "outside the viewport",
    class = "paparazzi_error_target"
  )
})

test_that("pz_act_drag refuses a destination clipped by the source's scroll", {
  for (html5 in c(TRUE, FALSE)) {
    page <- local_page(test_path("fixtures", "drag-clipped.html"))
    if (!html5) {
      pz_evaluate(page, "document.querySelector('#last').draggable = false")
    }
    expect_identical(
      pz_evaluate(page, "document.querySelector('#last').draggable"),
      html5
    )

    error <- expect_error(
      pz_act_drag(page, "#last", "#first"),
      class = "paparazzi_error_obstructed"
    )
    expect_s3_class(error, "paparazzi_error_target")
    expect_match(conditionMessage(error), "#first", fixed = TRUE)
    expect_match(conditionMessage(error), "input#overlap-input", fixed = TRUE)
    expect_gt(
      pz_evaluate(page, "document.querySelector('#task-list').scrollTop"),
      0
    )

    events <- pz_evaluate(page, "window.dragEvents")
    expect_length(events, 0L)
    pz_close(page)
  }
})

test_that("pz_act_drag errors when the destination hides after the source's scroll", {
  page <- local_advanced_page()

  # The fixture hides #vanishing-zone the moment #tall-bottom is
  # scrolled into view, so the final destination probe fails; the
  # drag errors instead of dropping at the zone's earlier point.
  expect_error(
    pz_act_drag(page, "#tall-bottom", "#vanishing-zone"),
    regexp = "no longer visible",
    class = "paparazzi_error_target"
  )

  # Nothing was dispatched: the error fires before any press.
  expect_false("mousedown" %in% adv_log_types(adv_log(page)))
})

test_that("press records original and resolved keys only while unpaused", {
  skip_if_no_av()
  page <- local_record_page()
  page <- pz_stage(page, show_keys = "both")

  pz_act_press(page, "Mod+k")
  expect_null(page_recorder(page))

  pz_record_start(page, tempfile(fileext = ".mp4"), fps = 10, hold = c(0, 0.1))
  defer_record_stop(page)
  rec <- page_recorder(page)

  pz_act_press(page, c("Mod+k", "Enter"))
  expect_length(rec$keypresses, 1L)
  event <- rec$keypresses[[1]]
  expect_identical(event$style, "both")
  expect_identical(
    vapply(event$keys, `[[`, character(1), "spec"),
    c("Mod+k", "Enter")
  )
  mac <- pz_evaluate(
    page,
    "/^mac/i.test(navigator.userAgentData?.platform || navigator.platform || '')"
  )
  expect_identical(
    event$keys[[1]]$resolved$pressed_modifiers,
    if (isTRUE(mac)) "Meta" else "Control"
  )
  expect_gte(event$last, event$vt)

  pz_record_pause(page)
  pz_act_press(page, "Shift+Tab")
  expect_length(rec$keypresses, 1L)

  pz_record_resume(page)
  pz_act_press(page, "Tab", show_keys = "none")
  expect_length(rec$keypresses, 1L)

  pz_act_press(page, "Tab", show_keys = "mac")
  expect_length(rec$keypresses, 2L)
  expect_identical(rec$keypresses[[2]]$style, "mac")
})

test_that("key callouts keep the font_family staged at press time", {
  skip_if_no_av()
  page <- local_record_page()
  # Silkscreen 400 (latin subset), OFL 1.1 -- see fixtures/fonts/
  pz_stage_fonts(
    page,
    pz_font_file(
      "Silkscreen",
      test_path("fixtures", "fonts", "silkscreen-400.woff2")
    )
  )
  pz_record_start(page, tempfile(fileext = ".mp4"), fps = 10, hold = c(0, 0.1))
  defer_record_stop(page)

  page <- pz_stage_annotate(page, font_family = '"Silkscreen", sans-serif')
  pz_act_press(page, "a", show_keys = "words")
  # Changing the staged default after the press must not retroactively
  # restyle the recorded callout
  page <- pz_stage_annotate(page, font_family = "monospace")

  events <- page_recorder(page)$keypresses
  expect_length(events, 1)
  expect_equal(events[[1]]$font_family, '"Silkscreen", sans-serif')
})

test_that("root scroll source retains arrays and full numeric precision", {
  expect_identical(scroll_arg_json(by = 1.23456789), '{"by":[1.23456789]}')
  expect_identical(scroll_arg_json(to = c(3, 4)), '{"to":[3,4]}')
  expect_identical(scroll_arg_json(by = numeric()), '{"by":[]}')
})
