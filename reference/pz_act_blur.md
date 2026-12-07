# Blur the focused element

Removes focus from the current scope's element, or at the root context
from whatever element currently has focus (`document .activeElement`). A
no-op when the body is focused. Useful to clear focus rings before a
screenshot.

## Usage

``` r
pz_act_blur(ctx, ...)
```

## Arguments

- ctx:

  A paparazzi context.

- ...:

  Checked empty; reserved for future use.

## Value

`ctx`, invisibly.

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

[`pz_act_focus()`](https://posit-dev.github.io/paparazzi/reference/pz_act_focus.md)

## Examples

``` r
if (FALSE) { # paparazzi:::examples_run()
page <- pz_open(pz_example("tasks"))
page |> pz_act_focus("#task_title")

# Remove the focus ring, e.g. before a screenshot
page |> pz_act_blur()
pz_expect_focused(page, target = "#task_title", not = TRUE)
pz_close(page)
}
```
