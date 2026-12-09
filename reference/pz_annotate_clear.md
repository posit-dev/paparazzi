# Clear page annotations

Remove an annotation by id, or remove every annotation when `id` is
`NULL`. During an active recording, marks play their reveal in reverse
before removal; paused recordings and stills clear instantly.

## Usage

``` r
pz_annotate_clear(ctx, id = NULL, ...)
```

## Arguments

- ctx:

  A paparazzi context.

- id:

  Id to clear; `NULL` clears all. Reserved ids are allowed.

- ...:

  Checked empty; reserved for future use.

## Value

`ctx`, invisibly.

## Examples

``` r
page <- pz_open(pz_example("tasks"))
path <- file.path(tempdir(), "cleared.png")

# Two annotations with their own ids
page |>
  pz_annotate("#new_task", type = "box", id = "form") |>
  pz_annotate_callout("Add the task", target = "#add_task", id = "hint") |>
  pz_screenshot(path)
file.exists(path)
#> [1] TRUE

# Clear one by id, then everything
page |> pz_annotate_clear(id = "hint")
pz_screenshot(page, path)
pz_annotate_clear(page)
pz_close(page)
```
