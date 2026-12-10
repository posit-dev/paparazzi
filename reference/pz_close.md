# Close a page or browser context

Closes the page's browser session and any server it started. A page
opened from a shared serving handle leaves the server running. Closing
an already-closed page is a no-op. Closing a browser context from
[`pz_browser_context()`](https://posit-dev.github.io/paparazzi/reference/pz_browser_context.md)
closes every page still open in it, then discards the browser-side
state; closing a closed context is a no-op.

## Usage

``` r
pz_close(page)
```

## Arguments

- page:

  A `PaparazziPage` from
  [`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md),
  or any context on it (such as the end of a chain), or a browser
  context from
  [`pz_browser_context()`](https://posit-dev.github.io/paparazzi/reference/pz_browser_context.md).
  A chain from
  [`pz_record_start()`](https://posit-dev.github.io/paparazzi/reference/pz_record_start.md)
  whose recording is still running stops and writes it first.

## Value

The page, invisibly.

## Details

Closing also works after the browser side is gone. A page whose tab was
closed outside paparazzi, whose browser context was disposed, or whose
browser disconnected or exited already reports closed; `pz_close()`
still stops its recording and the app it started, and skips the browser
commands that can no longer succeed. Closing a browser context whose
browser is gone, or that was disposed outside paparazzi, closes its
pages and marks the handle closed without error. A browser-side failure
on a live browser still raises, and leaves the context open so a later
`pz_close()` can retry.

## Examples

``` r
if (FALSE) { # paparazzi:::examples_run()
page <- pz_open(pz_example("tasks"))
pz_close(page)

# Closing a closed page does nothing
pz_close(page)
}
```
