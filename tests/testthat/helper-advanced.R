advanced_fixture_file <- function() {
  test_path("fixtures", "advanced.html")
}

local_advanced_page <- function(.env = parent.frame()) {
  local_page(advanced_fixture_file(), .env = .env)
}

# The advanced fixture records real browser events into window
# .__pzAdvLog: one entry per event, {type, id, isTrusted}. isTrusted
# separates CDP-dispatched input from JS-synthesized events.
adv_log <- function(page) {
  pz_evaluate(page, "window.__pzAdvLog")
}

adv_log_types <- function(log, id = NULL) {
  keep <- vapply(
    log,
    function(e) is.null(id) || identical(e$id, id),
    logical(1)
  )
  vapply(log[keep], function(e) e$type, character(1))
}

select_values_fixture_file <- function() {
  test_path("fixtures", "select-values.html")
}

local_select_values_page <- function(.env = parent.frame()) {
  local_page(select_values_fixture_file(), .env = .env)
}

# The selected range of a form control, or the window selection's string
# for anything else: what the next insertText would replace.
selection_state <- function(page, id) {
  pz_evaluate(
    page,
    sprintf(
      "(() => {
        const el = document.getElementById('%s');
        const form = 'selectionStart' in el && el.selectionStart !== null;
        return {
          focused: document.activeElement === el,
          start: form ? el.selectionStart : null,
          end: form ? el.selectionEnd : null,
          text: form
            ? el.value.slice(el.selectionStart, el.selectionEnd)
            : window.getSelection().toString()
        };
      })()",
      id
    )
  )
}

# These chords only need paparazzi's editing commands on a Mac browser;
# elsewhere Chrome handles them from the key event alone.
skip_if_not_mac_page <- function(page) {
  mac <- pz_evaluate(
    page,
    "/^mac/i.test(navigator.userAgentData?.platform || navigator.platform || '')"
  )
  testthat::skip_if_not(isTRUE(mac), "The page doesn't report a Mac platform.")
}

# Focus a form control and put its caret (or a range) at fixed offsets, so
# a chord's effect doesn't depend on where a click happened to land.
place_caret <- function(page, id, start, end = start) {
  pz_evaluate(
    page,
    sprintf(
      "(() => {
        const el = document.getElementById('%s');
        el.focus();
        el.setSelectionRange(%d, %d);
      })()",
      id,
      start,
      end
    )
  )
  invisible(page)
}
