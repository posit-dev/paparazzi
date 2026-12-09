# Reset the recording camera

Returns the camera to the recording frame (or the full viewport).
Outside a recording it does nothing.

## Usage

``` r
pz_camera_reset(ctx, ..., wait = FALSE)
```

## Arguments

- ctx:

  A paparazzi context.

- ...:

  Checked empty; reserved for future use.

- wait:

  Whether to wait for the move to finish before the next step. `FALSE`
  (the default) lets the next step run while the camera moves, so a
  cursor glide can happen during a zoom. Either way, a camera call first
  lets an earlier camera move finish, so calling
  [`pz_camera()`](https://posit-dev.github.io/paparazzi/reference/pz_camera.md)
  on the same target again settles the camera there.
  [`pz_record_hold()`](https://posit-dev.github.io/paparazzi/reference/pz_record_hold.md),
  [`pz_record_pause()`](https://posit-dev.github.io/paparazzi/reference/pz_record_pause.md)
  and
  [`pz_record_stop()`](https://posit-dev.github.io/paparazzi/reference/pz_record_stop.md)
  always let a move finish first.

## Value

`ctx`, invisibly.

## Examples

``` r
if (FALSE) { # paparazzi:::examples_run("av")
page <- pz_open(pz_example("tasks"), width = 800, height = 900)
path <- file.path(tempdir(), "camera-reset.mp4")

# Zoom in on the form, then pull back to the full view
page |>
  pz_record_start(path) |>
  pz_camera(pz_frame("#new_task", zoom = 2), duration = 1, wait = TRUE) |>
  pz_act_click("#toggle_help") |>
  pz_camera_reset() |>
  pz_record_stop()
file.exists(path)
pz_close(page)
}
```
