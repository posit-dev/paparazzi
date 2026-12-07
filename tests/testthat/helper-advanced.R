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
