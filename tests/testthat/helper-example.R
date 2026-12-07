# Every help page's examples run here with the interactive guard forced on,
# so an example that rots fails the suite instead of only a pkgdown build.
example_rd_db <- function() {
  root <- test_path("..", "..")
  if (dir.exists(file.path(root, "man"))) {
    tools::Rd_db(dir = root)
  } else {
    tools::Rd_db("paparazzi")
  }
}

# The example chunks are split across this many test-example-*.R files.
example_n_chunks <- 5L

# Registers one test per Rd with examples, for the `chunk`-th of
# `example_n_chunks` round-robin slices over the sorted Rd names. testthat
# parallelizes by file, so test-example-*.R each claim one slice.
test_example_chunk <- function(chunk, n_chunks = example_n_chunks) {
  rd_db <- example_rd_db()
  has_examples <- vapply(
    rd_db,
    function(rd) "\\examples" %in% vapply(rd, attr, "", "Rd_tag"),
    logical(1)
  )
  rd_names <- sort(names(rd_db)[has_examples])
  selected <- rd_names[seq_along(rd_names) %% n_chunks == chunk]

  for (rd_name in selected) {
    test_that(paste("examples run:", rd_name), {
      script <- withr::local_tempfile(fileext = ".R")
      tools::Rd2ex(rd_db[[rd_name]], script, commentDontrun = TRUE)
      skip_if_no_chrome()
      withr::local_options(rlang_interactive = TRUE)
      withr::local_dir(withr::local_tempdir())
      # Examples may intentionally print caught expectation errors, and
      # pz_inspect() reports where it wrote an annotated screenshot. Capture
      # that message stream and assert the documented output instead of
      # letting it leak into the test reporter.
      messages <- capture.output(
        expect_no_error(utils::capture.output(
          source(script, local = new.env(parent = globalenv()))
        )),
        type = "message"
      )
      expected <- switch(
        rd_name,
        "pz_expect_exists.Rd" = c(
          "Error : Expected an element to match",
          "Target: `.error-message`",
          "Last seen: 0 matches",
          "Waited <elapsed>s."
        ),
        "pz_expect_text.Rd" = c(
          "Error : Expected text to be \"otters\"",
          "Target: `h1`",
          "Last seen: \"Tasks\"",
          "Waited <elapsed>s."
        ),
        "pz_expect_shiny_value.Rd" = c(
          "Error in pz_get_shiny_value(page, input = \"no_such_input\") : ",
          "  Shiny input \"no_such_input\" is not present in the page's session.",
          "i Inputs are present once the browser has sent their first value.",
          "i Names are passed to Shiny unchanged, so a name inside a module carries its module ids as a prefix, as in \"module-name\"."
        ),
        "pz_inspect.Rd" = "Annotated screenshot: <path>",
        character()
      )
      if (rd_name %in% c("pz_expect_exists.Rd", "pz_expect_text.Rd")) {
        expect_match(tail(messages, 1), "^Waited [0-9]+(\\.[0-9]+)?s\\.$")
        messages[[length(messages)]] <- "Waited <elapsed>s."
      }
      if (identical(rd_name, "pz_inspect.Rd")) {
        expect_length(messages, 1L)
        expect_match(messages[[1]], "^Annotated screenshot: '.+\\.png'$")
        messages <- "Annotated screenshot: <path>"
      }
      expect_identical(messages, expected)
    })
  }
}
