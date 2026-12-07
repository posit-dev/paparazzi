# Platform smoke suite: the only browser tests everyday macOS/Windows CI
# runs (PAPARAZZI_SMOKE_ONLY=true makes tests/testthat.R filter to this
# file); rc-v* branches and all ubuntu jobs run it as part of the full
# suite. It covers the seams where platforms genuinely differ —
# scrollbars and layout geometry, DPR, font machinery, process/port
# management, overlay rasterization, and the video encoder — with
# assertions over persistent state only, so a failure here names a
# product problem. Keep it under a few minutes; platform-sensitive
# behavior earns a spot, everything else belongs in the full suite.

test_that("framed element screenshots honor DPR and scrollbar geometry", {
  page <- local_frame_page()
  path <- withr::local_tempfile(fileext = ".png")
  dpr <- page_dpr(page)

  pz_screenshot(page, path, frame = "#card")
  expect_identical(png_dimensions(path), as.integer(round(c(120, 90) * dpr)))
})

test_that("a staged frame's pad expands the capture", {
  page <- local_frame_page()
  path <- withr::local_tempfile(fileext = ".png")
  dpr <- page_dpr(page)

  staged <- pz_stage_frame(page, pad = 32)
  pz_screenshot(staged, path, frame = "#card")
  expect_identical(png_dimensions(path), as.integer(round(c(184, 154) * dpr)))
})

test_that("the device scale factor round-trips", {
  page <- local_device_page()
  pz_device(page, width = 800, height = 600)

  expect_equal(pz_evaluate(page, "innerWidth"), 800)
  expect_equal(pz_evaluate(page, "devicePixelRatio"), 2)

  pz_device(page, scale = 1)
  expect_equal(pz_evaluate(page, "devicePixelRatio"), 1)
})

test_that("a staged cursor rasterizes into a screenshot", {
  page <- local_cursor_page()
  staged <- page |>
    pz_stage(cursor = TRUE) |>
    pz_cursor_move("#btn")

  shot <- withr::local_tempfile(fileext = ".png")
  staged |> pz_screenshot(shot)
  ink <- cursor_png_ink(page, shot, band = c(280, 370))
  expect_true(ink$count > 50)
  expect_true(abs(ink$x - 660) < 15)
  expect_true(abs(ink$y - 322) < 30)
})

test_that("a staged file font loads into document.fonts", {
  page <- local_page()
  font <- pz_font_file(
    "Silkscreen",
    test_path("fixtures", "fonts", "silkscreen-400.woff2")
  )
  pz_stage_fonts(page, font)

  expect_true(pz_evaluate(
    page,
    "[...document.fonts].some(f => f.family === 'Silkscreen' && f.status === 'loaded')"
  ))
})

test_that("Mac editing chords act on the focused field", {
  page <- local_select_values_page()
  skip_if_not_mac_page(page)

  place_caret(page, "field", 6)
  pz_act_press(page, "Meta+ArrowLeft")
  expect_equal(selection_state(page, "field")$start, 0)

  pz_act_press(page, "Meta+a")
  pz_act_press(page, "Meta+x")
  expect_equal(pz_get_value(page, target = "#field"), "")
  pz_act_press(page, "Meta+v")
  expect_equal(pz_get_value(page, target = "#field"), "hello brave new world")

  # Control chords are the Mac text field's emacs bindings.
  place_caret(page, "field", 6)
  pz_act_press(page, "Control+e")
  expect_equal(selection_state(page, "field")$start, 21)
  pz_act_press(page, "Control+h")
  expect_equal(pz_get_value(page, target = "#field"), "hello brave new worl")

  # The Shift variants extend the selection instead of moving the caret.
  place_caret(page, "field", 6)
  pz_act_press(page, "Control+F")
  state <- selection_state(page, "field")
  expect_equal(state$start, 6)
  expect_equal(state$end, 7)

  # Control plays Meta for word movement with Alt.
  place_caret(page, "field", 16)
  pz_act_press(page, "Control+Alt+b")
  expect_equal(selection_state(page, "field")$start, 12)
})

test_that("a served Shiny app boots and responds", {
  app <- local_shiny_app(shiny_app_fixture_dir())
  page <- local_page(app)

  pz_poll(
    function() {
      grepl("hello paparazzi", pz_evaluate(page, "document.body.innerText"))
    },
    timeout = 10,
    loop = page$page$child_loop,
    what = "the Shiny app's rendered greeting"
  )
  expect_true(grepl(
    "hello paparazzi",
    pz_evaluate(page, "document.body.innerText")
  ))
})

test_that("a short recording yields frames and a playable video", {
  skip_if_no_av()
  page <- local_frame_page()
  out <- withr::local_tempfile(fileext = ".mp4")
  frames_dir <- paste0(tools::file_path_sans_ext(out), "_frames")
  withr::defer(unlink(frames_dir, recursive = TRUE))
  page |> pz_record_start(out, fps = 5, hold = c(0.3, 0.3), keep_frames = TRUE)

  rec <- page_recorder(page)
  pz_poll(
    function() length(rec$files) >= 2L,
    timeout = 5,
    loop = page$page$child_loop,
    what = "two frames of the static page"
  )
  page |> pz_record_stop()

  expect_true(file.exists(out))
  info <- recorded_video_info(out)
  expect_true(info$duration >= 0.6)
  expect_gte(length(list.files(frames_dir)), 2L)
})
