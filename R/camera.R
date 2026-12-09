#' Move the recording camera
#'
#' Moves an encode-time camera over a recording. The shot comes from
#' `frame`: a [pz_frame()] spec, or a bare locator (a CSS selector
#' string, a [pz_loc()] spec, or a list of either) promoted to one,
#' whose union is the shot. In a scoped context `frame` may be omitted
#' or `NULL` to shoot the scope's box; at the root it is required
#' ([pz_camera_reset()] returns to the home view). `frame = FALSE`
#' shoots the scope's box, or the viewport at the root, unframed. The
#' camera does not change the live page or still screenshots. Outside a
#' recording it does nothing, and each [pz_record_start()] begins at
#' the recording frame.
#'
#' @inheritParams pz_act_click
#' @param frame The shot's what-and-how: a [pz_frame()] spec or a bare
#'   locator promoted to one. Camera shots never inherit the staged
#'   frame: unset fields use the camera defaults (`pad = 24`,
#'   `target_box = "element"`, everything else as in [pz_frame()]).
#'   `ratio` and `when` are ignored, with a warning when set. `zoom`
#'   is magnification relative to the recording frame: `NULL` fits the
#'   padded target, capped at the capture's pixel density; a number
#'   fixes the shot at the home frame divided by `zoom`. `anchor`
#'   places the padded target in the shot.
#'
#'   `frame` is required at the root. In a scoped context, leaving it out
#'   (or `NULL`) shoots the scope's box. A spec without a target also
#'   frames the scope's box, or the viewport at the root, so
#'   `pz_frame(zoom = 2)` zooms in on the middle of the view. `FALSE`
#'   shoots the scope's box or the viewport with no padding.
#' @param duration Movement duration in seconds. `NULL` chooses a duration
#'   based on the pan and zoom distance. When the move wouldn't change the
#'   view, `NULL` takes the new shot instantly, adding no video time, so the
#'   camera follows the new target if the page scrolls later. A number holds
#'   the camera still for that long.
#' @param wait Whether to wait for the move to finish before the next step.
#'   `FALSE` (the default) lets the next step run while the camera moves,
#'   so a cursor glide can happen during a zoom. Either way, a camera call
#'   first lets an earlier camera move finish, so calling `pz_camera()` on
#'   the same target again settles the camera there. [pz_record_hold()],
#'   [pz_record_pause()] and [pz_record_stop()] always let a move finish
#'   first.
#' @return `ctx`, invisibly.
#'
#' @examplesIf paparazzi:::examples_run("av")
#' page <- pz_open(pz_example("tasks"), width = 800, height = 900)
#' path <- file.path(tempdir(), "camera.mp4")
#'
#' # The camera zooms in on the form, then waits before the click lands
#' page |>
#'   pz_record_start(path) |>
#'   pz_camera(pz_frame("#new_task", zoom = 2), wait = TRUE) |>
#'   pz_act_click("#toggle_help") |>
#'   pz_expect_visible("#help") |>
#'   pz_record_stop()
#' file.exists(path)
#'
#' # In a scoped context the camera can shoot the scope's box without `frame`
#' scoped <- file.path(tempdir(), "camera-scoped.mp4")
#' page |>
#'   pz_record_start(scoped) |>
#'   pz_find(".task-list") |>
#'   pz_camera() |>
#'   pz_camera_reset() |>
#'   pz_record_stop()
#' pz_close(page)
#'
#' @export
pz_camera <- function(ctx, frame, ..., duration = NULL, wait = FALSE) {
  check_context(ctx)
  check_dots_empty()
  check_bool(wait)
  check_number_decimal(
    duration,
    min = 0,
    allow_infinite = FALSE,
    allow_null = TRUE
  )
  if (missing(frame)) {
    frame <- NULL
  }
  frame <- as_frame_spec(frame)
  if (is.null(frame) && is.null(scope_top(ctx))) {
    cli::cli_abort(
      c(
        "{.arg frame} is absent but must be supplied.",
        i = "Use {.fn pz_camera_reset} to return the camera to the home view."
      ),
      class = "paparazzi_error_input"
    )
  }
  if (inherits(frame, "paparazzi_frame")) {
    if (!is.null(frame$ratio)) {
      cli::cli_warn("{.arg ratio} is ignored by camera shots.")
    }
    if (!is.null(frame$when)) {
      cli::cli_warn("{.arg when} is ignored by camera shots.")
    }
    frame <- frame_fill(frame, defaults = frame_camera_defaults)
  } else {
    frame <- frame_fill(
      new_frame_spec(pad = if (identical(frame, FALSE)) 0),
      defaults = frame_camera_defaults
    )
  }
  rec <- page_recorder(ctx$page)
  if (is.null(rec) || !rec$active) {
    return(ctx_return(ctx))
  }
  box <- frame_content_box(ctx, frame)
  geometry <- page_geometry(ctx)
  if (is.null(box)) {
    box <- c(0, 0, geometry$viewport_width, geometry$viewport_height)
  }
  pad <- frame$pad
  box <- box + c(-pad[4], -pad[1], pad[2], pad[3])
  box <- box + rep(frame$offset, 2)
  if (!is.null(frame$bounds)) {
    els <- loc_resolve(ctx, frame$bounds, multiple = "all")
    withr::defer(release_elements(els))
    bounds <- box_union(el_rects(els))
    box <- c(
      max(box[1], bounds[1]),
      max(box[2], bounds[2]),
      min(box[3], bounds[3]),
      min(box[4], bounds[4])
    )
  }
  frame_region(box)
  box <- box + rep(c(geometry$scroll_x, geometry$scroll_y), 2)
  camera_move(
    ctx,
    rec,
    box,
    zoom = frame$zoom,
    anchor = frame$anchor,
    duration = duration,
    wait = wait
  )
  ctx_return(ctx)
}

#' Reset the recording camera
#'
#' Returns the camera to the recording frame (or the full viewport).
#' Outside a recording it does nothing.
#'
#' @inheritParams pz_camera
#' @return `ctx`, invisibly.
#'
#' @examplesIf paparazzi:::examples_run("av")
#' page <- pz_open(pz_example("tasks"), width = 800, height = 900)
#' path <- file.path(tempdir(), "camera-reset.mp4")
#'
#' # Zoom in on the form, then pull back to the full view
#' page |>
#'   pz_record_start(path) |>
#'   pz_camera(pz_frame("#new_task", zoom = 2), duration = 1, wait = TRUE) |>
#'   pz_act_click("#toggle_help") |>
#'   pz_camera_reset() |>
#'   pz_record_stop()
#' file.exists(path)
#' pz_close(page)
#'
#' @export
pz_camera_reset <- function(ctx, ..., wait = FALSE) {
  check_context(ctx)
  check_dots_empty()
  check_bool(wait)
  rec <- page_recorder(ctx$page)
  if (is.null(rec) || !rec$active) {
    return(ctx_return(ctx))
  }
  camera_move(ctx, rec, reset = TRUE, wait = wait)
  ctx_return(ctx)
}

camera_move <- function(
  ctx,
  rec,
  box = NULL,
  zoom = NULL,
  anchor = "center",
  duration = NULL,
  reset = FALSE,
  wait = FALSE
) {
  if (rec$format == "gif") {
    rlang::check_installed(
      "av",
      reason = "to apply the recording camera to GIFs."
    )
  }
  camera_settle(ctx$page, rec)
  now <- rec_vt(rec)
  home <- camera_home_estimate(rec, ctx)
  density <- camera_density(rec, ctx)
  scroll <- page_geometry(ctx)
  scroll <- c(scroll$scroll_x, scroll$scroll_y)
  moves <- camera_resolve(rec$camera, home, density)
  from <- camera_at(moves, now, home, density)
  from <- camera_viewport(
    as.numeric(from),
    scroll,
    home,
    reset = isTRUE(attr(from, "reset"))
  ) +
    rep(scroll, 2)
  to <- if (reset) {
    home + rep(scroll, 2)
  } else {
    camera_shot(box, home, zoom, density, anchor)
  }
  if (is.null(duration)) {
    same <- all(
      abs(camera_viewport(to, scroll, home) + rep(scroll, 2) - from) < 0.5
    )
    duration <- if (same) 0 else camera_duration(from, to, home)
  }
  duration <- camera_effective_duration(rec, duration)
  rec$camera[[length(rec$camera) + 1L]] <- list(
    start = now,
    end = now + duration,
    box = box,
    zoom = zoom,
    anchor = anchor,
    reset = reset,
    scroll = scroll
  )
  if (wait && duration > 0) {
    pump_loop(ctx$page$child_loop, duration)
  }
  invisible(rec)
}

camera_settle <- function(page, rec) {
  if (!rec$active || rec$paused || !length(rec$camera)) {
    return(invisible())
  }
  moves <- camera_resolve(
    rec$camera,
    camera_home_estimate(rec, page),
    camera_density(rec, page)
  )
  remaining <- moves[[length(moves)]]$end - rec_vt(rec)
  if (remaining > 0) {
    pump_loop(page$child_loop, remaining)
  }
  invisible()
}

camera_follow_move <- function(ctx, rect, duration) {
  page <- ctx$page
  rec <- page_recorder(page)
  if (
    is.null(rec) ||
      !rec$active ||
      !length(rec$camera) ||
      !isTRUE(ctx_stage(ctx)$camera_follow)
  ) {
    return(FALSE)
  }
  now <- rec_vt(rec)
  home <- camera_home_estimate(rec, ctx)
  geometry <- page_geometry(ctx)
  scroll <- c(geometry$scroll_x, geometry$scroll_y)
  density <- camera_density(rec, ctx)
  moves <- camera_resolve(rec$camera, home, density)
  target <- c(
    rect[["x"]],
    rect[["y"]],
    rect[["x"]] + rect[["width"]],
    rect[["y"]] + rect[["height"]]
  ) +
    rep(scroll, 2)
  rec$camera[[length(rec$camera) + 1L]] <- list(
    start = now,
    end = now + camera_effective_duration(rec, duration),
    target = target,
    scroll = scroll,
    reset = FALSE,
    follow = TRUE
  )
  length(camera_resolve(rec$camera, home, density)) > length(moves)
}

camera_resolve <- function(moves, home, density) {
  resolved <- list()
  for (move in moves) {
    if (!isTRUE(move$follow)) {
      resolved[[length(resolved) + 1L]] <- move
      next
    }
    shot_at <- function(time) {
      at <- camera_at(resolved, time, home, density)
      camera_viewport(
        as.numeric(at),
        move$scroll,
        home,
        reset = isTRUE(attr(at, "reset"))
      ) +
        rep(move$scroll, 2)
    }
    last_end <- if (length(resolved)) resolved[[length(resolved)]]$end
    heading_to_target <- !is.null(last_end) &&
      last_end > move$end &&
      is.null(camera_follow_shot(
        shot_at(last_end),
        move$target,
        home,
        move$scroll
      ))
    if (heading_to_target) {
      next
    }
    shot <- camera_follow_shot(
      shot_at(move$end),
      move$target,
      home,
      move$scroll
    )
    if (is.null(shot)) {
      next
    }
    resolved[[length(resolved) + 1L]] <- list(
      start = move$start,
      end = move$end,
      box = shot,
      zoom = (home[3] - home[1]) / (shot[3] - shot[1]),
      scroll = move$scroll,
      reset = FALSE,
      follow = TRUE
    )
  }
  resolved
}

camera_effective_duration <- function(rec, duration) {
  if (rec$paused) 0 else duration
}

camera_follow_shot <- function(current, target, home, scroll) {
  home_width <- home[3] - home[1]
  home_height <- home[4] - home[2]
  width <- current[3] - current[1]
  if (width >= home_width - 1e-7) {
    return(NULL)
  }
  padded <- target + c(-24, -24, 24, 24)
  if (
    all(padded[1:2] >= current[1:2] - 1e-7) &&
      all(padded[3:4] <= current[3:4] + 1e-7)
  ) {
    return(NULL)
  }
  width <- min(
    home_width,
    max(
      width,
      padded[3] - padded[1],
      (padded[4] - padded[2]) * home_width / home_height
    )
  )
  size <- c(width, width * home_height / home_width)
  origin <- pmin(pmax(current[1:2], padded[3:4] - size), padded[1:2])
  proposed <- c(origin, origin + size)
  shot <- camera_viewport(proposed, scroll, home) + rep(scroll, 2)
  if (all(abs(shot - current) < 1e-7)) NULL else shot
}

# Before the first frame, screencast frames arrive at CSS resolution and
# poll frames at the page's DPR.
camera_density <- function(rec, ctx) {
  if (length(rec$files) && !is.null(rec$camera_viewport_width)) {
    png_read_size(rec$files[[1]])$width / rec$camera_viewport_width
  } else if (identical(rec$method, "screencast")) {
    1
  } else {
    pz_evaluate(ctx, "window.devicePixelRatio")
  }
}

camera_home_estimate <- function(rec, ctx) {
  if (!is.null(rec$crop)) {
    return(c(
      rec$crop$x,
      rec$crop$y,
      rec$crop$x + rec$crop$width,
      rec$crop$y + rec$crop$height
    ))
  }
  geometry <- page_geometry(ctx)
  c(0, 0, geometry$viewport_width, geometry$viewport_height)
}

camera_shot <- function(
  box,
  home,
  zoom = NULL,
  density = 1,
  anchor = "center"
) {
  width <- home[3] - home[1]
  height <- home[4] - home[2]
  shot_width <- if (is.null(zoom)) {
    fitted <- frame_grow_ratio(width / height, box, anchor)
    min(width, max(fitted[3] - fitted[1], width / density))
  } else {
    width / max(zoom, 1)
  }
  frame_place(c(shot_width, shot_width * height / width), box, anchor)
}

camera_viewport <- function(shot, scroll, home, reset = FALSE) {
  if (reset) {
    return(home)
  }
  shot <- shot - rep(scroll, 2)
  width <- min(shot[3] - shot[1], home[3] - home[1])
  height <- min(shot[4] - shot[2], home[4] - home[2])
  x <- min(max((shot[1] + shot[3] - width) / 2, home[1]), home[3] - width)
  y <- min(max((shot[2] + shot[4] - height) / 2, home[2]), home[4] - height)
  c(x, y, x + width, y + height)
}

camera_duration <- function(from, to, home) {
  center <- function(box) c((box[1] + box[3]) / 2, (box[2] + box[4]) / 2)
  diagonal <- sqrt((home[3] - home[1])^2 + (home[4] - home[2])^2)
  d <- sqrt(sum((center(to) - center(from))^2)) /
    diagonal +
    0.5 * abs(log2((from[3] - from[1]) / (to[3] - to[1])))
  min(2, max(0.66, 0.66 + 2 * d))
}

camera_interpolate <- function(from, to, progress) {
  progress <- min(1, max(0, progress))
  eased <- if (progress < 0.5) 4 * progress^3 else 1 - 4 * (1 - progress)^3
  center <- function(box) c((box[1] + box[3]) / 2, (box[2] + box[4]) / 2)
  from_center <- center(from)
  to_center <- center(to)
  width <- (from[3] - from[1]) * ((to[3] - to[1]) / (from[3] - from[1]))^eased
  height <- (from[4] - from[2]) * ((to[4] - to[2]) / (from[4] - from[2]))^eased
  midpoint <- from_center + (to_center - from_center) * eased
  c(midpoint - c(width, height) / 2, midpoint + c(width, height) / 2)
}

camera_at <- function(moves, time, home, density) {
  current <- home
  if (!length(moves)) {
    return(structure(current, reset = TRUE))
  }
  prior <- NULL
  for (move in moves) {
    if (time < move$start) {
      break
    }
    if (!is.null(prior)) {
      progress <- if (prior$end <= prior$start) {
        1
      } else {
        (move$start - prior$start) / (prior$end - prior$start)
      }
      current <- camera_interpolate(current, prior$to, progress)
      at_home <- prior$reset && progress >= 1
    } else {
      at_home <- TRUE
    }
    current <- camera_viewport(
      current,
      move$scroll,
      home,
      reset = at_home
    ) +
      rep(move$scroll, 2)
    to <- if (move$reset) {
      home + rep(move$scroll, 2)
    } else {
      camera_shot(move$box, home, move$zoom, density, move$anchor %||% "center")
    }
    prior <- list(
      start = move$start,
      end = move$end,
      to = to,
      reset = move$reset
    )
  }
  if (is.null(prior)) {
    return(structure(current, reset = TRUE))
  }
  progress <- if (prior$end <= prior$start) {
    1
  } else {
    (time - prior$start) / (prior$end - prior$start)
  }
  structure(
    camera_interpolate(current, prior$to, progress),
    reset = prior$reset && progress >= 1
  )
}

camera_filter <- function(rec, sampled, out, png_size, call = caller_env()) {
  density <- png_size$width / rec$camera_viewport_width
  if (
    any(vapply(
      rec$camera,
      function(move) {
        !isTRUE(move$follow) && !is.null(move$zoom) && move$zoom > density
      },
      logical(1)
    ))
  ) {
    cli::cli_warn(
      "Camera zoom exceeds the capture's {density}x pixel density; the image may look soft."
    )
  }
  source <- if (is.null(out$crop)) {
    c(0, 0, png_size$width, png_size$height)
  } else {
    crop <- out$crop
    c(crop$x, crop$y, crop$x + crop$width, crop$y + crop$height)
  }
  home <- source / density
  moves <- camera_resolve(rec$camera, home, density)
  corners <- matrix(0, nrow = sampled$n_ticks, ncol = 4)
  for (i in seq_len(sampled$n_ticks)) {
    at <- camera_at(
      moves,
      sampled$vts[[i]],
      home,
      density
    )
    box <- camera_viewport(
      as.numeric(at),
      rec$scroll[[sampled$index[[i]]]],
      home,
      reset = isTRUE(attr(at, "reset"))
    )
    corners[i, ] <- box * density
  }
  x0 <- camera_expression(corners[, 1])
  y0 <- camera_expression(corners[, 2])
  x1 <- camera_expression(corners[, 3])
  y1 <- camera_expression(corners[, 4])
  format <- if (rec$format == "gif") "rgb24" else "yuv420p"
  paste0(
    "perspective=sense=source:eval=frame:interpolation=linear:",
    "x0=",
    x0,
    ":y0=",
    y0,
    ":x1=",
    x1,
    ":y1=",
    y0,
    ":x2=",
    x0,
    ":y2=",
    y1,
    ":x3=",
    x1,
    ":y3=",
    y1,
    ",scale=",
    out$width,
    ":",
    out$height,
    ",format=",
    format
  )
}

camera_expression <- function(values) {
  values <- sprintf("%.5f", values)
  runs <- rle(values)
  if (length(runs$values) == 1L) {
    return(runs$values[[1]])
  }
  starts <- cumsum(c(1L, utils::head(runs$lengths, -1L)))
  build <- function(lo, hi) {
    if (lo == hi) {
      return(runs$values[[lo]])
    }
    mid <- (lo + hi) %/% 2L
    paste0(
      "if(lt(in\\,",
      starts[[mid + 1L]],
      ")\\,",
      build(lo, mid),
      "\\,",
      build(mid + 1L, hi),
      ")"
    )
  }
  build(1L, length(runs$values))
}
