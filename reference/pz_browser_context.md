# Open a browser context

Creates an isolated container for browser-side state – cookies,
localStorage, sessionStorage, IndexedDB, and cache – and returns a
`PaparazziBrowserContext` handle. Pages opened in the same browser
context share that state the way tabs in one browser profile do;
separate browser contexts start independently, and a fresh context
starts clean even on an origin another page has dirtied.

## Usage

``` r
pz_browser_context(browser = NULL)

pz_local_browser_context(browser = NULL, .env = caller_env())

pz_with_browser_context(code, browser = NULL)
```

## Arguments

- browser:

  A
  [chromote::Chromote](https://rstudio.github.io/chromote/reference/Chromote.html)
  browser to create the context in, or `NULL` (the default) to use
  paparazzi's default browser, starting it if none is running. An
  explicit browser is retained as the context's own, regardless of later
  changes to the default browser. A
  [chromote::ChromoteSession](https://rstudio.github.io/chromote/reference/ChromoteSession.html)
  is rejected: a session is one target inside a browser, not a browser
  itself; pass the browser that owns it (`session$parent`) instead.

- .env:

  The frame whose exit closes the context.

- code:

  Code to run with the browser context open. An expression (evaluated
  as-is) or a function, called with the browser context as its only
  argument. A braced [`{ }`](https://rdrr.io/r/base/Paren.html) block is
  always treated as an expression, even if it returns a function.

## Value

A `PaparazziBrowserContext` handle. `pz_with_browser_context()` returns
it invisibly.

## Details

Browser contexts isolate **browser-side** state only. A Shiny app's R
process, its server-side state, the filesystem, and the app's port are
not isolated by a browser context.

Existing
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
calls keep using Chrome's default browser context; browser-state
isolation is opt-in through `browser_context`.

### Lifecycle

A browser context can outlive any of its pages, and closing one page
leaves the context, its state, and its sibling pages alive. Closing the
context closes every page still open in it through the normal
[`pz_close()`](https://posit-dev.github.io/paparazzi/reference/pz_close.md)
path, then discards the browser-side state. Closing a closed context is
a no-op.

The family supports three cleanup styles; all three create the same kind
of resource and differ only in how cleanup is arranged:

    # Caller-managed: cleanup is arranged by the caller
    browser_context <- pz_browser_context()
    withr::defer(pz_close(browser_context))

    # Frame-managed: closes when the calling test or function exits
    browser_context <- pz_local_browser_context()

    # Block-managed: closes when the block exits
    pz_with_browser_context(function(browser_context) {
      page <- pz_open(url, browser_context = browser_context)
    })

`pz_local_browser_context()` defers
[`pz_close()`](https://posit-dev.github.io/paparazzi/reference/pz_close.md)
in the frame that called it, or in `.env`, so the context closes when
that function or test exits – whether it returns normally or errors. It
mirrors
[`pz_local_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)
and suits the common case of a single isolated test page:

    task_count <- function() {
      browser_context <- pz_local_browser_context()
      page <- pz_open(pz_example("tasks"), browser_context = browser_context)
      pz_evaluate(page, "document.querySelectorAll('.task').length")
    }

`pz_with_browser_context()` creates the context, evaluates `code`, and
closes the context when `code` finishes, including on error. It follows
[`pz_with_page()`](https://posit-dev.github.io/paparazzi/reference/pz_with_page.md)'s
conventions: a braced [`{ }`](https://rdrr.io/r/base/Paren.html) block
is evaluated as-is, and any other expression whose value is a function
is called with the new browser context as its only argument. It returns
the context invisibly.

Both helpers arrange the deterministic cleanup. A garbage-collection
finalizer is a backstop, not the primary lifecycle contract: a context
handle that is simply dropped is disposed fire-and-forget, without
waiting or pumping the event loop, and its disposal errors – the browser
may already be gone – are handled rather than left as an unhandled
rejection. Contexts are also created with disposal-on-detach, so Chrome
itself destroys a context whose browser process exits or whose CDP
connection disconnects.

### Browser loss and stale handles

Chrome owns the browser-side context, so process exit, a dropped
connection, or a context disposed outside paparazzi destroys it and its
browser-side state; paparazzi can't bring either back. What paparazzi
owns is the local side. After such a loss every page in the context
reports closed, and
[`pz_close()`](https://posit-dev.github.io/paparazzi/reference/pz_close.md)
on a page or on the context still runs local cleanup where it can –
stopping recordings and the apps the pages started – skips the browser
commands that can no longer succeed, and is safe to repeat. Closing a
context whose browser-side context is already gone is not an error. A
disposal that fails on a live browser for any other reason is an error,
and leaves the context open so a later
[`pz_close()`](https://posit-dev.github.io/paparazzi/reference/pz_close.md)
can retry.

A handle whose context is gone is *stale*. Passing it to
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
fails with an error of class `paparazzi_error_lost` (which is also a
`paparazzi_error_closed`) that names the loss, as opposed to the plain
`paparazzi_error_closed` for a handle you closed yourself, and to
`paparazzi_error_input` for something that was never a browser context.
A stale handle is never recreated, in the same browser or another one.
Opening with a handle checks that the context still exists, which costs
one browser round trip.

Closing a
[chromote::Chromote](https://rstudio.github.io/chromote/reference/Chromote.html)
browser doesn't clean up paparazzi's R-side objects automatically; that
would need support in chromote itself. Close pages or the context first,
or call
[`pz_close()`](https://posit-dev.github.io/paparazzi/reference/pz_close.md)
afterward to run the local cleanup.

## See also

[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
for the `browser_context` argument, and
[`pz_close()`](https://posit-dev.github.io/paparazzi/reference/pz_close.md)
for closing.

## Examples

``` r
# Pages in one context share browser-side state across page lifetimes.
# Serve the app once so both pages share an origin: localStorage is
# per origin, and pz_open() on a file starts a new server each time.
server <- pz_serve_static(pz_example("tasks"))
# (A context abandoned midway is disposed by a finalizer when it is
# garbage collected.)
browser_context <- pz_browser_context()

first <- pz_open(server, browser_context = browser_context)
pz_evaluate(first, "localStorage.setItem('paparazzi-example', 'one')")
#> NULL
pz_close(first)

second <- pz_open(server, browser_context = browser_context)
pz_evaluate(second, "localStorage.getItem('paparazzi-example')")
#> [1] "one"
pz_close(second)
pz_close(browser_context)
server$stop()

# Frame-managed: the context closes when the calling function exits,
# even if it errors
task_count <- function() {
  browser_context <- pz_local_browser_context()
  page <- pz_open(pz_example("tasks"), browser_context = browser_context)
  pz_evaluate(page, "document.querySelectorAll('.task').length")
}
task_count()
#> [1] 7

# Block-managed: the context closes when the block exits, even on error
pz_with_browser_context(function(browser_context) {
  page <- pz_open(pz_example("tasks"), browser_context = browser_context)
  pz_evaluate(page, "localStorage.setItem('paparazzi-example', 'one')")
})
```
