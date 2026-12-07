#' Wait while pumping the page's event loop
#'
#' Pauses for `seconds`, driving chromote's child event loop so timers
#' scheduled on it (e.g. recording capture) keep firing during the wait.
#' Never sleeps without pumping the loop.
#'
#' @inheritParams pz_act_click
#' @param seconds Number of seconds to wait.
#'
#' @return `ctx`, invisibly.
#'
#' @examplesIf paparazzi:::examples_run()
#' page <- pz_open(pz_example("tasks"))
#'
#' # A fixed pause; prefer an expectation or wait_for function when you
#' # know what you're waiting for
#' page |>
#'   pz_act_click("#toggle_help") |>
#'   pz_wait(0.5)
#' pz_close(page)
#'
#' @export
pz_wait <- function(ctx, seconds) {
  check_context(ctx)
  check_number_decimal(seconds, min = 0)
  pump_loop(ctx$page$child_loop, seconds)
  ctx_return(ctx)
}

#' Wait until a Shiny page is idle
#'
#' Waits for the Shiny connection and for `<html>` to lose `shiny-busy`,
#' both holding continuously for at least 200ms, including brief busy
#' transitions. These track Shiny's own busy signal -- the same contract
#' shinytest2 uses. An output suspended on a hidden tab keeps its
#' `.recalculating` class until the tab shows, because the server reports
#' it invalidated but never recomputes it; the wait deliberately does not
#' inspect per-output recalculating state, so such apps settle.
#'
#' Idle means Shiny's busy signal has stayed clear; it does not acknowledge
#' a particular input update or prove an output was delivered or is ready
#' to capture. Expect the content you rely on (e.g. [pz_expect_text()])
#' before reading or capturing it.
#'
#' A page without the Shiny global errors instead of waiting; a page whose
#' Shiny app never connects times out.
#'
#' @inheritParams pz_wait_for_js
#' @return `ctx`, invisibly.
#' @seealso [pz_open()]
#' @examplesIf paparazzi:::examples_run("shiny")
#' page <- pz_open(pz_example("tasks-app"))
#'
#' # Clicking Add makes the server re-render the task list, which takes a moment
#' page |>
#'   pz_set_value("Buy milk", target = "#title") |>
#'   pz_act_click("#add") |>
#'   pz_wait_for_shiny_idle() |>
#'   pz_expect_text("3 tasks", target = "#summary")
#' pz_get_text(page, target = "#summary")
#' pz_close(page)
#'
#' @export
pz_wait_for_shiny_idle <- function(ctx, ..., timeout = NULL) {
  check_dots_empty()
  check_context(ctx)
  timeout <- resolve_timeout(timeout, ctx$page)
  deadline <- Sys.time() + timeout
  remaining <- function() {
    as.numeric(difftime(deadline, Sys.time(), units = "secs"))
  }
  wait_for_load(ctx$page, timeout = timeout)
  if (
    !isTRUE(pz_evaluate(
      ctx,
      "!!window.Shiny",
      timeout = max(0.1, remaining())
    ))
  ) {
    cli::cli_abort(
      "This is not a Shiny page; {.fn pz_wait_for_shiny_idle} requires a Shiny app.",
      class = "paparazzi_error_unsupported"
    )
  }

  budget <- max(0, remaining())
  idle_js <- paste0(
    "new Promise((resolve) => {",
    "  const budget = ",
    ceiling(budget * 1000),
    ";",
    "  let hold = null;",
    "  let deadlineTimer;",
    "  const events = 'shiny:connected shiny:disconnected shiny:busy shiny:idle';",
    "  const idle = () => !!window.Shiny?.shinyapp?.$socket &&",
    "    Shiny.shinyapp.$socket.readyState === WebSocket.OPEN &&",
    "    !document.documentElement.classList.contains('shiny-busy');",
    "  const finish = (value) => {",
    "    clearTimeout(hold); clearTimeout(deadlineTimer);",
    "    window.jQuery(document).off(events, changed);",
    "    window.removeEventListener('pagehide', pagehide);",
    "    resolve(value);",
    "  };",
    "  const check = () => {",
    "    clearTimeout(hold); hold = null;",
    "    if (idle()) hold = setTimeout(() => {",
    "      if (idle()) finish(true); else check();",
    "    }, 200);",
    "  };",
    "  const changed = () => check();",
    "  const pagehide = () => finish(false);",
    "  window.jQuery(document).on(events, changed);",
    "  window.addEventListener('pagehide', pagehide);",
    "  deadlineTimer = setTimeout(() => finish(false), budget);",
    "  check();",
    "})"
  )
  passed <- if (budget > 0) {
    tryCatch(
      isTRUE(pz_evaluate(ctx, idle_js, timeout = max(0.1, remaining() + 0.1))),
      paparazzi_error_timeout = function(e) FALSE
    )
  } else {
    FALSE
  }
  if (!passed) {
    cli::cli_abort(
      "Timed out after {timeout}s waiting for Shiny idle.",
      class = "paparazzi_error_timeout"
    )
  }
  ctx_return(ctx)
}

#' Wait until a JavaScript condition holds
#'
#' Polls `expr` until it evaluates truthy, then returns `ctx` invisibly.
#' Each poll awaits a promise `expr` returns, so async conditions work;
#' JavaScript truthiness applies (a non-empty string or a non-zero
#' number counts). An `expr` that throws is a JavaScript error, not a
#' failed poll.
#'
#' `expr` is an expression about the whole page, not a function of an
#' element: it has no `el` and no `target`. A function such as
#' `"el => el.disabled"` is itself truthy, so the wait passes at the
#' first poll without calling it. To check a predicate on selected
#' elements, use [pz_expect_js()], which takes a function.
#'
#' There is deliberately no element-state wait (`pz_wait_for(target,
#' state =)`): [pz_expect_visible()], [pz_expect_hidden()], and
#' [pz_expect_exists()] with `not = TRUE` already retry, so they wait.
#'
#' @inheritParams pz_act_click
#' @param expr A string of JavaScript that evaluates truthy when the
#'   condition holds. It is an expression about the page, not a function of
#'   an element. A returned promise is awaited first.
#' @param timeout Seconds before giving up; `NULL` uses the session
#'   default.
#'
#' @return `ctx`, invisibly.
#' @seealso [pz_expect_js()], [pz_wait_for_stable()],
#'   [pz_wait_for_navigation()]
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' page <- pz_open(pz_example("tasks"))
#' page |>
#'   pz_act_type("Buy milk", target = "#task_title") |>
#'   pz_act_press("Enter") |>
#'   pz_wait_for_js("document.querySelectorAll('.task').length === 8")
#' pz_get_text(page, target = pz_loc(".task-title", which = "first"))
#' pz_close(page)
#'
#' @export
pz_wait_for_js <- function(ctx, expr, ..., timeout = NULL) {
  check_dots_empty()
  check_context(ctx)
  check_string(expr)
  timeout <- resolve_timeout(timeout, ctx$page)
  check <- paste0("Promise.resolve(", expr, ").then((v) => !!v)")
  pz_poll(
    fn = function() isTRUE(pz_evaluate(ctx, check, timeout = timeout)),
    timeout = timeout,
    loop = ctx$page$child_loop,
    what = paste0("JS condition ", expr)
  )
  ctx_return(ctx)
}

#' Wait until an element stops changing
#'
#' Samples the `prop` property of every element matching `target` (or
#' the current context) until the sampled value has held still for
#' `for_ms` milliseconds: text has stopped arriving, or an animation
#' has come to rest. `prop = "rect"` samples the bounding box instead
#' of a property, rounded to whole pixels.
#'
#' The wait first waits (up to `timeout`) for `target` to match, then
#' samples within a second, separate `timeout` budget of its own: a
#' target that appears near the locator deadline still gets its full
#' `for_ms` window.
#'
#' Pointer actions such as [pz_act_click()] already wait for their own
#' target's bounding box to hold still between two animation frames. Use
#' `pz_wait_for_stable()` when a step depends on more than that: several
#' elements, a whole container, or text that is still arriving.
#'
#' There is deliberately no element-state wait: [pz_expect_visible()],
#' [pz_expect_hidden()], and [pz_expect_exists()] with `not = TRUE` already
#' retry, so they wait.
#'
#' @inheritParams pz_act_click
#' @param target A CSS selector string, a [pz_loc()] spec, or a list of
#'   specs and strings (a union matching any of them). `NULL` means the
#'   current context: the pinned set at a scoped context, the page body
#'   at the root.
#' @param prop The element property to sample: any single JavaScript
#'   property name (`"textContent"`, `"value"`, `"scrollTop"`, ...),
#'   or `"rect"` for the bounding box.
#' @param for_ms Milliseconds the sampled value must hold still before
#'   the wait passes.
#' @param timeout Seconds before giving up; `NULL` uses the session
#'   default.
#'
#' @return `ctx`, invisibly.
#' @seealso [pz_wait_for_js()], [pz_wait_for_navigation()]
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' page <- pz_open(pz_example("tasks"))
#'
#' # The status line reads "Saving..." and then "Saved"; wait for it to settle
#' page |>
#'   pz_act_type("Buy milk", target = "#task_title") |>
#'   pz_act_click("#add_task") |>
#'   pz_wait_for_stable(target = "#status", for_ms = 500)
#' pz_get_text(page, target = "#status")
#' pz_close(page)
#'
#' @export
pz_wait_for_stable <- function(
  ctx,
  ...,
  target = NULL,
  prop = "textContent",
  for_ms = 500,
  timeout = NULL
) {
  check_dots_empty()
  check_context(ctx)
  prop <- check_stable_prop(prop)
  check_number_decimal(for_ms, min = 0)
  timeout <- resolve_timeout(timeout, ctx$page)

  sample_js <- stable_sample_js(prop)
  scoped <- scope_top(ctx)
  target_expr <- target_resolver(target)
  if (!is.null(target) || is.null(scoped)) {
    release_elements(
      loc_resolve(ctx, target, timeout = timeout, multiple = "all")
    )
  }
  sample <- function() {
    els <- if (is.null(target) && !is.null(scoped)) {
      scope_connected(ctx)
    } else {
      loc_resolve_once(
        ctx,
        target_expr$fn,
        target_expr$description,
        root = scope_connected(ctx)
      )
    }
    if (!inherits(els, "paparazzi_pinned")) {
      withr::defer(release_elements(els))
    }
    if (els$count == 0L) {
      return("0")
    }
    paste0(
      els$count,
      "\u0001",
      paste(els_values_flat(els, sample_js), collapse = "\u0001")
    )
  }

  last <- NULL
  stable_since <- NULL
  pz_poll(
    fn = function() {
      s <- sample()
      now <- Sys.time()
      if (is.null(last) || !identical(last, s)) {
        last <<- s
        stable_since <<- now
      }
      as.numeric(difftime(now, stable_since, units = "secs")) >= for_ms / 1000
    },
    timeout = timeout,
    interval = min(0.1, max(for_ms / 2000, 0.01)),
    loop = ctx$page$child_loop,
    what = paste0("the page to be stable for ", for_ms, "ms")
  )
  ctx_return(ctx)
}

#' Wait for a navigation to finish
#'
#' The explicit wait after an action that navigates -- a clicked link, a
#' submitted form, a JS redirect. Paparazzi never detects navigations on
#' its own, so a wait marks exactly where one is expected. Call it
#' immediately after the action. It waits for the new document to finish
#' loading and then hold still for a moment. Three cases pass:
#'
#' * the navigation finished before the wait started: the current document
#'   differs from the document where the preceding action began (including
#'   a page restored from the back/forward cache);
#' * the navigation is in flight when the wait starts, and is waited out;
#' * the navigation begins while the wait is running. One scheduled beyond
#'   the timeout can't be caught -- block on its trigger with
#'   [pz_wait_for_js()] first.
#'
#' A page where nothing navigates times out with a classed error rather
#' than passing, and so does a second wait after the same action: a
#' successful wait uses up the action's navigation.
#'
#' On success the wait resets the scope to the root and releases every
#' pinned scope object: contexts scoped before the navigation error on
#' their next use instead of acting on a stale set.
#'
#' @inheritParams pz_act_click
#' @param wait What to wait for: `"load"` settles the navigation;
#'   `"shiny"` also waits for Shiny idle after load. `"auto"` uses
#'   `"shiny"` only when the page was opened on an app handle or app path
#'   and lands on that app's origin; otherwise it uses `"load"`.
#'   `"none"` skips settling and only resets the scope.
#' @param timeout Seconds before giving up; `NULL` uses the session
#'   default.
#'
#' @return `ctx`, invisibly, with the scope reset to the root.
#' @seealso [pz_find_reset()], [pz_wait_for_js()], [pz_wait_for_stable()]
#' @examplesIf paparazzi:::examples_run(site = TRUE)
#' page <- pz_open(pz_example("tasks"))
#' page |>
#'   pz_act_click(
#'     pz_loc(
#'       ".task-done",
#'       within = pz_loc(".task", match = pz_regex("bank"))
#'     )
#'   )
#' pz_get_count(page, target = ".task.done")
#'
#' # "Start over" is a link to a new copy of the page
#' page |>
#'   pz_act_click("#start_over") |>
#'   pz_wait_for_navigation()
#' pz_get_count(page, target = ".task.done")
#' pz_close(page)
#'
#' @export
pz_wait_for_navigation <- function(
  ctx,
  ...,
  wait = c("auto", "load", "shiny", "none"),
  timeout = NULL
) {
  check_dots_empty()
  check_context(ctx)
  wait <- arg_match(wait)
  timeout <- resolve_timeout(timeout, ctx$page)

  if (identical(wait, "none")) {
    return(ctx_return(wait_nav_reset(ctx)))
  }
  snapshot <- nav_snapshot(ctx, timeout)
  wait_for_load(ctx$page, timeout = timeout)
  nav_settle(
    ctx,
    settle = nav_settle_secs,
    timeout = timeout,
    snapshot = snapshot,
    action_loader = ctx$page$pre_action_loader
  )
  root <- wait_nav_reset(ctx)
  device_css_reapply(ctx$page)
  nav_settle_shiny(ctx$page, wait, timeout)
  ctx_return(root)
}

nav_settle_secs <- 0.5

NAV_IN_FLIGHT <- list(complete = FALSE, origin = NULL)

nav_snapshot <- function(ctx, timeout) {
  s <- tryCatch(
    pz_evaluate(
      ctx,
      "JSON.stringify([document.readyState === 'complete', performance.timeOrigin])",
      timeout = timeout
    ),
    error = function(e) {
      if (inherits(e, c("paparazzi_error_closed", "paparazzi_error_js"))) {
        stop(e)
      }
      NULL
    }
  )
  if (is.null(s)) {
    NAV_IN_FLIGHT
  } else {
    state <- jsonlite::fromJSON(s, simplifyVector = FALSE)
    list(complete = isTRUE(state[[1]]), origin = state[[2]])
  }
}

nav_settle <- function(
  ctx,
  settle,
  timeout,
  snapshot,
  action_loader = NULL,
  call = caller_env()
) {
  read <- function() {
    tryCatch(
      list(
        loader = ctx$page$session$Page$getFrameTree(
          timeout_ = timeout
        )$frameTree$frame$loaderId,
        js = pz_evaluate(
          ctx,
          "JSON.stringify([document.readyState === 'complete', performance.timeOrigin])",
          timeout = timeout
        )
      ),
      # Mid-navigation reads can fail while the renderer swaps documents;
      # that's a changing state, not an error.
      error = function(e) NULL
    )
  }
  last <- NULL
  last_ok <- NULL
  last_poll <- NULL
  stable_since <- NULL
  pz_poll(
    fn = function() {
      s <- read()
      now <- Sys.time()
      last_poll <<- now
      if (is.null(s) || !identical(last, s)) {
        last <<- s
        stable_since <<- now
      }
      if (is.null(s)) {
        return(FALSE)
      }
      last_ok <<- s
      # simplifyVector = FALSE keeps the boolean a boolean: the mixed
      # [boolean, number] JSON would coerce TRUE to 1 otherwise.
      state <- jsonlite::fromJSON(s$js, simplifyVector = FALSE)
      isTRUE(state[[1]]) &&
        nav_happened(state[[2]], s$loader, snapshot, action_loader) &&
        as.numeric(difftime(now, stable_since, units = "secs")) >= settle
    },
    timeout = timeout,
    loop = ctx$page$child_loop,
    what = "the navigation to complete",
    detail = function() {
      nav_settle_detail(
        last_ok,
        read_failed = is.null(last),
        stable_for = if (!is.null(stable_since)) {
          as.numeric(difftime(last_poll, stable_since, units = "secs"))
        },
        settle,
        snapshot,
        action_loader
      )
    },
    call = call
  )
}

# Reported on nav_settle() timeout so a flake shows which settle condition
# never held (a single poll gives no visibility otherwise).
nav_settle_detail <- function(
  last_ok,
  read_failed,
  stable_for,
  settle,
  snapshot,
  action_loader
) {
  if (is.null(last_ok)) {
    return(
      "Every read failed; the renderer was mid-navigation for the whole timeout."
    )
  }
  state <- jsonlite::fromJSON(last_ok$js, simplifyVector = FALSE)
  ready <- isTRUE(state[[1]])
  happened <- nav_happened(state[[2]], last_ok$loader, snapshot, action_loader)
  snapshot_origin <- snapshot$origin %||% "none (in flight)"
  action_loader <- action_loader %||% "none"
  lines <- c(
    cli::format_inline(
      "Last good read: readyState {.val {if (ready) 'complete' else 'incomplete'}}, timeOrigin {.val {state[[2]]}}, loaderId {.val {last_ok$loader}}."
    ),
    if (read_failed) {
      "The final read before the timeout failed; the renderer was mid-navigation."
    },
    cli::format_inline(
      "Pre-action snapshot: complete={snapshot$complete}, timeOrigin {.val {snapshot_origin}}, action loaderId {.val {action_loader}}."
    ),
    cli::format_inline(
      "State stable for {round(stable_for, 2)}s of the required {settle}s."
    )
  )
  unmet <- c(
    if (!ready) "readyState never complete",
    if (!happened) "navigation never detected",
    if (ready && happened && stable_for < settle) {
      "state changed within the settle window"
    }
  )
  if (length(unmet) > 0) {
    lines <- c(
      lines,
      paste0("Unmet at timeout: ", paste(unmet, collapse = "; "), ".")
    )
  }
  lines
}

nav_happened <- function(origin, loader, snapshot, action_loader) {
  !identical(origin, snapshot$origin) ||
    !isTRUE(snapshot$complete) ||
    (!is.null(action_loader) && !identical(loader, action_loader))
}

pump_loop <- function(loop, seconds, interval = 0.1) {
  deadline <- Sys.time() + seconds
  repeat {
    remaining <- as.numeric(difftime(deadline, Sys.time(), units = "secs"))
    if (remaining <= 0) {
      break
    }
    later::run_now(timeoutSecs = min(remaining, interval), loop = loop)
  }
  invisible(TRUE)
}

#' Poll `fn()` until it returns `TRUE` or `timeout` seconds elapse
#'
#' Between checks, pumps `loop` (the page's child loop) instead of sleeping,
#' so timers scheduled on the loop keep firing during the poll. `detail`, if
#' given, is called on timeout and its return value appended to the error as
#' info bullets.
#' @noRd
pz_poll <- function(
  fn,
  timeout,
  interval = 0.1,
  loop,
  what = "condition",
  detail = NULL,
  call = caller_env()
) {
  result <- expect_retry(
    function() list(pass = isTRUE(fn())),
    timeout = timeout,
    loop = loop,
    interval = interval
  )
  if (!result$pass) {
    info <- if (is.function(detail)) cli_escape(detail())
    cli::cli_abort(
      c(
        # Plain interpolation: descriptions may carry their own quotes
        # (match: "..."), and {.val} would escape them.
        "Timed out after {timeout}s waiting for {what}.",
        if (length(info) > 0) rlang::set_names(info, "i")
      ),
      class = "paparazzi_error_timeout",
      call = call
    )
  }
  invisible(TRUE)
}

check_stable_prop <- function(prop, call = caller_env()) {
  check_string(prop, call = call)
  if (identical(prop, "rect")) {
    return(prop)
  }
  if (!grepl("^[A-Za-z_$][A-Za-z0-9_$]*$", prop)) {
    cli::cli_abort(
      c(
        "{.arg prop} must be a single JavaScript property name (e.g. {.str textContent}) or {.str rect}.",
        i = "For custom conditions, use {.fn pz_wait_for_js}."
      ),
      class = "paparazzi_error_input",
      call = call
    )
  }
  prop
}

stable_sample_js <- function(prop) {
  if (identical(prop, "rect")) {
    paste0(
      "function() {
        return this.map((el) => {
          const r = el.getBoundingClientRect();
          return [r.x, r.y, r.width, r.height].map((v) => Math.round(v)).join(',');
        });
      }"
    )
  } else {
    paste0(
      "function() {
        return this.map((el) => {
          const v = el[",
      js_literal(prop),
      "];
          return v == null ? '' : String(v);
        });
      }"
    )
  }
}

wait_nav_reset <- function(ctx) {
  ctx$page$pre_action_loader <- NULL
  ctx$page$release_object_group()
  record_nav_rebased(ctx$page)
  device_css_forget(ctx$page)
  if (length(ctx$scope) == 0) {
    ctx
  } else {
    ctx_derive(ctx, list())
  }
}
