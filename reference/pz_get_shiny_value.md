# Read a Shiny input, output, or app-defined test value

`pz_get_shiny_value()` returns one value from the Shiny session of the
page's current document, as an ordinary R value. Name exactly one of
`input`, `output`, or `export`. It ends the chain: it returns the value,
not the context.

## Usage

``` r
pz_get_shiny_value(ctx, input = NULL, output = NULL, export = NULL, ...)
```

## Arguments

- ctx:

  A paparazzi context.

- input, output, export:

  One name, as a single non-empty string, of the Shiny input, output, or
  app-defined test value to read. Supply exactly one of the three.

- ...:

  Checked empty; reserved for future use.

## Value

The value as R holds it in the app, after Shiny's snapshot preprocessing
for inputs and outputs. Integers, doubles, factors, data frames, and
lists keep their types.

## Details

The three kinds are:

- `input`: a Shiny input, as `input$name` would hold it in the app's
  server. Inputs don't need any app setup.

- `output`: the value an output last sent to the browser. An output
  whose render function failed gives Shiny's description of the error as
  the value, not an R error.

- `export`: an **app-defined test value**, registered by the app with
  `session$exportTestValues()`. Paparazzi can't read a value the app
  doesn't register.

Names are passed to Shiny unchanged, so a name inside a module is the
fully qualified one: `"editor-priority"` for an input or output, and
`"editor-provider_calls"` for an export registered from the module
session of `moduleServer("editor", ...)`. Nested modules concatenate
their prefixes. A name can't be `"1"` or contain a comma, because
Shiny's endpoint reads every value for the former and splits names at
the latter.

Every call resolves the current document's session again and reads the
value afresh; nothing is cached. After a navigation that keeps the
session, values are still there. After a reload or navigation that
starts a new session, you read the new session.

A name that isn't present is an error naming the kind and name: an input
before the browser has sent its first value, an output before its first
render, or an export the app hasn't registered yet. A present value of
`NULL` is not absent, and comes back as `NULL`.

Reading relies on Shiny's test mode. Apps launched by
[`pz_open()`](https://posit-dev.github.io/paparazzi/reference/pz_open.md)
and
[`pz_serve_shiny()`](https://posit-dev.github.io/paparazzi/reference/pz_serve_shiny.md)
run with `test.mode = TRUE` unless `shiny_options` sets `test.mode`
itself. For an app you started yourself, run it with
`shiny::runApp(test.mode = TRUE)`. Test mode exposes server state, and
every read evaluates the app's exported expressions in the live session,
so exports must be free of side effects. It belongs in tests, not
production apps. Reading a value needs shiny 1.0.4 or later installed.

## See also

[`pz_expect_shiny_value()`](https://posit-dev.github.io/paparazzi/reference/pz_expect_shiny_value.md)
to wait for a value to match. To check an exact value once, read it with
`pz_get_shiny_value()` and pass it to a testthat expectation.

## Examples

``` r
if (FALSE) { # paparazzi:::examples_run("shiny")
page <- pz_open(pz_example("tasks-app"))
pz_get_shiny_value(page, input = "title")

page |> pz_set_shiny_input("title", "Buy milk")
pz_get_shiny_value(page, input = "title")

# An output holds what the app last sent to the browser
pz_get_shiny_value(page, output = "summary")
pz_close(page)
}
```
