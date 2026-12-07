# Select text inside an element

Auto-waits for a match, then highlights the exact `text` inside it.
Typing afterwards replaces the selection – call
[`pz_act_type()`](https://posit-dev.github.io/paparazzi/reference/pz_act_type.md)
with `target = NULL`, which inserts into whatever has focus.

## Usage

``` r
pz_act_select_text(ctx, text, ..., target = NULL)
```

## Arguments

- ctx:

  A paparazzi context.

- text:

  A string to select. Must appear exactly in the element, across tags if
  needed; not found is an error.

- ...:

  Checked empty; reserved for future use.

- target:

  A CSS selector string, a
  [`pz_loc()`](https://posit-dev.github.io/paparazzi/reference/pz_loc.md)
  spec, or a list of specs (a union matching any of them). `NULL` uses
  the current scope; at the root context a target is required.

## Value

`ctx`, invisibly.

## Details

paparazzi selects text differently depending on the target:

- **Form values.** In an `<input>` or `<textarea>`, paparazzi focuses
  the control and selects the first occurrence of `text` in its value.
  The value isn't part of the page's DOM text, so this selection is
  separate from the window selection. A masked password value matches on
  the real value, and a textarea value can span lines. Input types that
  can't hold a selection, such as `email` and `number`, raise an error.

- **DOM text.** In other elements, paparazzi finds the substring among
  the element's text nodes and sets the page's real window selection,
  even when the match spans inline tags such as `<em>` and `<strong>`. A
  static target isn't focused.

- **Contenteditable text.** This is selected like DOM text, but the
  target is also focused, because that focus is where typing lands.

While recording with a visible cursor, paparazzi animates a drag across
DOM or contenteditable text, then sets the exact selection with the
browser's Range API. The drag sends real mouse-move events, which can
trigger page hover effects such as tooltips or hover menus. A form value
has no text geometry to drag across, so paparazzi moves the cursor to
the control and selects the text there without a drag. Outside a
recording, selection is instant and leaves the cursor where it was,
without sending mouse-move events.

To select a control's entire value, press `Mod+a` with
[`pz_act_press()`](https://posit-dev.github.io/paparazzi/reference/pz_act_press.md)
after focusing it.

## Acting on the page

The `pz_act_*()` functions use the page the way a person would. They
send real browser input, such as pointer moves, clicks and key presses,
or use the browser's own focus and text-selection methods. They never
set a form value directly.

An action with a `target` looks for it in the current scope and waits
until it matches an element. Inside a scope, `target = NULL` normally
acts on the scope's element;
[`pz_act_type()`](https://posit-dev.github.io/paparazzi/reference/pz_act_type.md)
can instead preserve a held selection in a focused editable descendant.
Scrolling with `by` or `to` scrolls the scope's container. An explicit
target is scrolled into view first when needed. A few actions, like
[`pz_act_press()`](https://posit-dev.github.io/paparazzi/reference/pz_act_press.md),
take no target and act on the focused element instead.

Before a pointer action such as
[`pz_act_click()`](https://posit-dev.github.io/paparazzi/reference/pz_act_click.md)
sends input, paparazzi waits for its target to be actionable: holding
still, visible with a non-empty box, and receiving pointer events at its
center instead of being covered. Holding still means the same bounding
box in two consecutive animation frames, so a button inside a sliding
drawer is clicked where the drawer comes to rest. Animations elsewhere
on the page, or a color fade on the target, don't delay the action.

If the target isn't actionable by the page's timeout, the error names
the condition it was waiting for, such as the target still moving or the
element that covered it. To wait for several elements or a whole
container to settle, use
[`pz_wait_for_stable()`](https://posit-dev.github.io/paparazzi/reference/pz_wait_for_stable.md)
first.

In a background tab or an occluded window, Chrome pauses animation
frames. paparazzi compares the box between timer ticks instead, and a
timeout for a target that is still moving says the page isn't producing
animation frames.

While the page is recording, actions are staged as
[`pz_stage()`](https://posit-dev.github.io/paparazzi/reference/pz_stage.md)
sets them up: the cursor glides to pointer targets, typing is paced,
scrolls normally use the mouse wheel, and the page holds for the staged
`pause` afterward. Without a recording, actions go straight to their
final state.

To set a value directly instead, without staging, use
[`pz_set_value()`](https://posit-dev.github.io/paparazzi/reference/pz_set_value.md),
[`pz_set_files()`](https://posit-dev.github.io/paparazzi/reference/pz_set_files.md),
or
[`pz_set_shiny_input()`](https://posit-dev.github.io/paparazzi/reference/pz_set_shiny_input.md).

## See also

[`pz_act_type()`](https://posit-dev.github.io/paparazzi/reference/pz_act_type.md),
[`pz_set_value()`](https://posit-dev.github.io/paparazzi/reference/pz_set_value.md)

## Examples

``` r
page <- pz_open(pz_example("tasks"))

# Typing replaces the selection
page |>
  pz_find(pz_loc(".task", match = pz_regex("Renew passport"))) |>
  pz_act_click(".task-edit") |>
  pz_find(".task-title") |>
  pz_act_select_text("passport") |>
  pz_act_type("driving licence") |>
  pz_act_press("Enter") |>
  pz_get_text()
#> [1] "Renew driving licence"
pz_close(page)
```
