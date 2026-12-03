# Agent guide: Recording and staging

A recording is a browser script captured as MP4, WebM, or GIF. The
script still uses the same actions and expectations as a test; recording
adds a video timeline, staged motion, framing, and annotations around
those steps.

## Record a complete task

This example records adding a task: the home frame holds the heading and
list while the camera visits the form and returns after the new row
appears.

``` r

library(paparazzi)

page <- pz_open(
  pz_example("tasks"),
  width = 1000,
  height = 720,
  color_scheme = "light"
)
page <- page |> pz_stage(enter = "bottom", pause = 0.5, cursor_speed = 480)
video <- tempfile(fileext = ".mp4")
basil <- pz_loc(".task", match = pz_regex("Water the basil"))

page |>
  pz_record_start(
    video,
    frame = pz_frame(
      list("h1", ".task-list"),
      pad = 24,
      ratio = 16 / 9,
      when = "start"
    ),
    fps = 12,
    scale = 0.75,
    hold = c(0.5, 1.5)
  ) |>
  pz_annotate_caption("Add a task") |>
  pz_camera(pz_frame("#new_task", zoom = 2), wait = TRUE) |>
  pz_act_type("Water the basil", target = "#task_title") |>
  pz_act_click(
    "#add_task",
    effect = "ring",
    effect_color = "#2563eb"
  ) |>
  pz_expect_visible(basil) |>
  pz_camera_reset() |>
  pz_annotate_caption("Water the basil was added", side = "top") |>
  pz_record_hold(0.6) |>
  pz_record_stop()

page |> pz_annotate_clear(id = "caption")
```

[`pz_record_start()`](https://posit-dev.github.io/paparazzi/reference/pz_record_start.md)
returns a recording context.
[`pz_record_stop()`](https://posit-dev.github.io/paparazzi/reference/pz_record_stop.md)
encodes its frames and writes the output.
[`pz_record()`](https://posit-dev.github.io/paparazzi/reference/pz_record.md)
writes the video on normal completion or after a `code` error, then
rethrows that error.

The first caption labels the form; the second replaces it after the task
appears, fading the outgoing caption during recording. Captions use
screen space at the top or bottom; color, font family, and size are
configurable. The default side is staged with
`pz_stage_annotate(caption_side =)`, and the per-call `side` above
overrides it. Captions persist across navigation and recordings, appear
in stills, and remain through the last frame.
`pz_annotate_clear(id = "caption")` clears one; clearing it here leaves
later examples uncaptioned.

The start frame is the **home frame**.
[`pz_camera()`](https://posit-dev.github.io/paparazzi/reference/pz_camera.md)
moves to a shot within it, applied when the video is encoded: here
`zoom = 2` frames the form at twice the home zoom, and
[`pz_camera_reset()`](https://posit-dev.github.io/paparazzi/reference/pz_camera_reset.md)
goes back to the home frame. The camera changes the video, not the
browser viewport.
[`pz_camera()`](https://posit-dev.github.io/paparazzi/reference/pz_camera.md)
picks a good move duration from the pan and zoom distance; pass
`duration` only in extreme cases, with a good reason. With `wait = TRUE`
the next action starts after the move finishes; the default, `FALSE`,
overlaps them.

Frames accept a
[`pz_frame()`](https://posit-dev.github.io/paparazzi/reference/pz_frame.md)
spec or locator. `when = "start"` measures the recording crop at capture
start; the default uses the final layout. Numeric `zoom` sizes a portion
of the viewport for the home frame or a portion of the home frame for a
camera shot. `camera_follow = TRUE` pans a zoomed camera to keep pointer
and typing targets in view.

## Choose a format and pace

A path extension selects its output format. MP4 and WebM need the av
package; GIF needs gifski. A framed GIF also needs png, and GIFs with
camera movement or burned-in captions need `av`. `fps` sets the output
frame rate, and `scale` controls output size.

``` r

formats <- c("mp4", "webm", "gif")
outputs <- setNames(
  file.path(tempdir(), paste0("tasks-demo.", formats)),
  formats
)

for (format in formats) {
  page |> pz_nav_reload()
  pz_record(
    page,
    outputs[[format]],
    fps = 8,
    scale = 0.5,
    code = {
      page |>
        pz_act_click("#toggle_help") |>
        pz_expect_visible(target = "#help")
    }
  )
}
```

`scale = 0.5` halves each dimension; a value above 4 sets the output
width in pixels (`scale = 800`), and `NULL` (the default) keeps the
captured size: the recorded region’s CSS size times the device pixel
ratio. `fps` defaults to 15. The default capture method polls at that
rate, repeating the previous frame when nothing changed;
`method = "screencast"` captures on visual changes instead and can catch
more of an animation’s in-between states.

The `hold` argument to
[`pz_record_start()`](https://posit-dev.github.io/paparazzi/reference/pz_record_start.md)
adds seconds to the first and last frames; its default is `c(0.5, 1)`.
`pz_record_hold(seconds)` adds a hold at a chosen point in the script.
It changes the video timeline, not how long the R script waits.

Pace the video for a first-time viewer: high-quality videos move slowly
so viewers can follow along. Give most pauses about 1 second, step them
in 0.5-second increments, and never go below 0.5 seconds. The rule
covers
[`pz_record_hold()`](https://posit-dev.github.io/paparazzi/reference/pz_record_hold.md),
the `hold` argument, and the staged `pause`.

## Pause and resume a recording

Use
[`pz_record_pause()`](https://posit-dev.github.io/paparazzi/reference/pz_record_pause.md)
and
[`pz_record_resume()`](https://posit-dev.github.io/paparazzi/reference/pz_record_pause.md)
to leave a stretch of browser work out of the video while keeping it in
the same script. The recording clock excludes the paused interval. This
example opens the help panel, pauses while it is open, closes it during
the pause, then resumes on the closed state.

``` r

page |> pz_nav_reload()
paused_video <- tempfile(fileext = ".webm")
recording <- pz_record_start(page, paused_video, fps = 10, scale = 0.5)
recording |>
  pz_act_click("#toggle_help") |>
  pz_expect_visible(target = "#help") |>
  pz_record_hold(0.5) |>
  pz_record_pause()

page |> pz_act_click("#toggle_help")
recording |>
  pz_record_resume() |>
  pz_expect_hidden(target = "#help") |>
  pz_record_hold(0.5) |>
  pz_record_stop()
```

[`pz_record_pause()`](https://posit-dev.github.io/paparazzi/reference/pz_record_pause.md)
and
[`pz_record_resume()`](https://posit-dev.github.io/paparazzi/reference/pz_record_pause.md)
return the recording context, so the chain can continue on either side
of the pause. The second click still changes the live page; the
recording resumes with the panel closed. A
[`pz_record_hold()`](https://posit-dev.github.io/paparazzi/reference/pz_record_hold.md)
in an active recording adds a hold, while the same call outside a
recording returns the page context without waiting.

For a short script,
[`pz_record()`](https://posit-dev.github.io/paparazzi/reference/pz_record.md)
owns the start/stop pair and forwards recording options to
[`pz_record_start()`](https://posit-dev.github.io/paparazzi/reference/pz_record_start.md):

``` r

page |> pz_nav_reload()
block_video <- tempfile(fileext = ".gif")
pz_record(
  page,
  block_video,
  fps = 8,
  scale = 0.5,
  code = {
    page |>
      pz_act_click("#toggle_help") |>
      pz_expect_visible(target = "#help") |>
      pz_record_hold(0.5)
  }
)
```

## Stage pointer and typing actions

[`pz_stage()`](https://posit-dev.github.io/paparazzi/reference/pz_stage.md)
carries presentation settings on the chain: each step hands them to the
next, and a new chain from the same page starts from the defaults.
Assign the staged page (`page <- page |> pz_stage(...)`) to keep the
settings for every later chain, recordings included. They animate
actions only during an active, unpaused recording; outside one, the same
actions run at full speed. An omitted argument leaves its setting alone,
and an explicit `NULL` restores its default for the rest of the chain.

``` r

page <-
  page |>
  pz_stage(
    cursor_speed = 460,
    cursor_scale = 1.5,
    enter = "bottom",
    typing = "natural",
    typing_speed = 18,
    pause = 0.5,
    camera_follow = TRUE,
    show_keys = "mac",
    click_effect = "ring",
    click_effect_color = "#2563eb"
  )
```

By default the cursor shows only while recording; `cursor = TRUE` also
draws it in stills, and `FALSE` hides it. `cursor_speed` is the glide
and scroll speed in pixels per second, and `cursor_scale` sizes the
cursor relative to its original artwork. `enter` picks where the cursor
first appears, a side or corner such as `"bottom"` or `"top left"`.

`typing = "natural"` types one character at a time with randomized
delays, and `"instant"` enters the whole string at once. `typing_speed`
is in characters per second. `pause` holds for that many seconds after
each action while recording. `camera_follow` decides whether a zoomed
camera pans to follow pointer and typing targets.

`show_keys` sets how
[`pz_act_press()`](https://posit-dev.github.io/paparazzi/reference/pz_act_press.md)
displays keys: `"none"`, `"words"`, `"mac"` or `"both"`. `click_effect`
sets the click feedback for
[`pz_act_click()`](https://posit-dev.github.io/paparazzi/reference/pz_act_click.md):
`"press"` (the default) shrinks the cursor while pressed, `"ring"` draws
a fading ring instead, and `"none"` shows nothing. `click_effect_color`
is the ring’s CSS color. Override them for a single call with
`pz_act_click(effect =, effect_color =)` and
`pz_act_press(show_keys =)`:

``` r

page <-
  page |>
  pz_stage(
    cursor_speed = NULL,
    pause = NULL,
    typing = NULL,
    show_keys = NULL,
    click_effect = NULL
  )

per_call_video <- tempfile(fileext = ".mp4")
pz_record(
  page,
  per_call_video,
  fps = 10,
  scale = 0.5,
  code = {
    page |>
      pz_act_type("Review the garden", target = "#task_title") |>
      pz_act_click(
        "#add_task",
        effect = "ring",
        effect_color = "#16a34a"
      ) |>
      pz_expect_visible(
        pz_loc(".task", match = pz_regex("Review the garden"))
      ) |>
      pz_act_type("Plant the mint", target = "#task_title") |>
      pz_act_press("Enter", show_keys = "mac") |>
      pz_expect_visible(pz_loc(".task", match = pz_regex("Plant the mint")))
  }
)
```

Assigning with `NULL` values puts the cursor speed, pause, typing, key
display and click feedback back to their defaults. The click then asks
for a green ring just for that action, and the Enter press shows a Mac
keycap while it submits the second task. Each
[`pz_act_press()`](https://posit-dev.github.io/paparazzi/reference/pz_act_press.md)
replaces the previous key callout.

## Show the wait or skip past it

A click in a Shiny app can start reactive work that outlives the action.
paparazzi never waits for that work on its own: auto-waiting would skip
the transition states a recording exists to show and tax clicks that
trigger nothing. The script makes the choice visible instead.

Wait for the result, then hold on it — the viewer skips the busy state
and rests on the outcome:

``` r

page |>
  pz_act_click("#add") |>
  pz_wait_for_shiny_idle() |>
  pz_record_hold(1.5)
```

Interact while work is in flight — the viewer watches the app stay busy
between the click and the result:

``` r

page |>
  pz_act_click("#add") |>
  pz_set_shiny_input("priority", "high", wait = FALSE) |>
  pz_expect_text("3 tasks", target = "#summary")
```

Either way, end on the applied state: the idle wait for a settled page,
an expectation for a specific result.

## Turn a tested script into a demo

Write the steps once as a function with its expectations, run it as a
check, then stage the page and record the same function. This example
needs shiny.

``` r

app <- pz_open(
  pz_example("tasks-app"),
  width = 900,
  height = 700,
  color_scheme = "light"
)

add_task <- function(ctx, title) {
  ctx |>
    pz_act_type(title, target = "#title") |>
    pz_act_click("#add") |>
    pz_wait_for_shiny_idle() |>
    pz_expect_visible(pz_loc(".task", match = title))
}

add_task(app, "Check the seedlings")
app |> pz_expect_count(3, target = ".task")

app <- app |> pz_stage(typing = "natural", typing_speed = 20, pause = 0.5)
shiny_demo <- tempfile(fileext = ".mp4")
pz_record(
  app,
  shiny_demo,
  fps = 12,
  scale = 0.6,
  code = add_task(app, "Prepare the garden")
)

app |> pz_expect_count(4, target = ".task")
pz_close(app)
```

Staging only animates while recording, so the check runs at full speed,
and the expectations that stay in the recorded function confirm that the
demo reached the state it shows.

``` r

pz_close(page)
unlink(c(video, outputs, paused_video, block_video, per_call_video, shiny_demo))
```
