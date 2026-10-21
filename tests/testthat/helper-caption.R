# Ink gap above and below a rendered caption's text, in PNG rows, plus the
# returned pill height. The text must use flat, capital-only glyphs with no
# descenders so the ink extents match the cap band caption_render() centers on.
caption_ink_gaps <- function(page, text, scale = 1.5, font_size = 20) {
  skip_if_not_installed("png")
  if (
    !isTRUE(pz_evaluate(
      page,
      "CSS.supports('text-box','trim-both cap alphabetic')"
    ))
  ) {
    testthat::skip("caption centering uses text-box trim (Chrome 133+)")
  }
  path <- withr::local_tempfile(fileext = ".png")
  caption <- list(
    text = text,
    side = "bottom",
    color = "white",
    font_family = "sans-serif",
    font_size = font_size
  )
  height <- caption_render(page, caption, 720, 480, scale, path)
  image <- png::readPNG(path)
  pill <- which(image[,, 4] > 0.05, arr.ind = TRUE)
  ink <- which(image[,, 4] > 0.5 & image[,, 1] > 0.8, arr.ind = TRUE)
  expect_gt(nrow(ink), 0L) # the caption drew its text
  list(
    top = min(ink[, 1]) - min(pill[, 1]),
    bottom = max(pill[, 1]) - max(ink[, 1]),
    height = height
  )
}
