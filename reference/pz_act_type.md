# Type text into an element

With a `target`, auto-waits for the element to be actionable – stable,
visible with a non-empty box, and receiving pointer events at its center
(not covered by another element) – then scrolls it into view, clicks the
center of it (real mouse events, so the element genuinely gains focus),
and inserts `text` at the caret – the caret lands where the click lands,
just like a real user. With `target = NULL` at the root context, inserts
into whatever element currently has focus; if nothing editable is
focused, the text goes nowhere, exactly like typing into a page with no
focused field.

With `target = NULL` inside a scope, paparazzi normally clicks the
scope's element before typing. It can preserve a non-collapsed text
selection instead: if the scope itself is `contenteditable`, paparazzi
focuses it without clicking. Otherwise, paparazzi preserves a selection
inside an already-focused `contenteditable` descendant without clicking.
That selection must stay inside the scope and one editing host (an
editable element whose parent is not editable), without crossing any
`contenteditable="false"` islands. paparazzi also preserves the selected
range of a focused `<input>` or `<textarea>` value, such as
[`pz_act_select_text()`](https://posit-dev.github.io/paparazzi/reference/pz_act_select_text.md)
leaves, when the control is the scope or inside it. An explicit `target`
always takes the click path.

Insertion is instant (one `insertText`), except while recording with
`typing = "natural"` (the default; see
[`pz_stage()`](https://posit-dev.github.io/paparazzi/reference/pz_stage.md)):
one `insertText` per character with randomized delays around
`typing_speed`, so the video shows the text appearing. While recording,
paparazzi fades the cursor out during typing so it doesn't cover the
text. The next pointer action fades it back in. For a value-setting
primitive that works on selects, checkboxes, and range inputs, see
[`pz_set_value()`](https://posit-dev.github.io/paparazzi/reference/pz_set_value.md).

## Usage

``` r
pz_act_type(ctx, text, ..., target = NULL)
```

## Arguments

- ctx:

  A paparazzi context.

- text:

  A string to type.

- ...:

  Checked empty; reserved for future use.

- target:

  A CSS selector string, a
  [`pz_loc()`](https://posit-dev.github.io/paparazzi/reference/pz_loc.md)
  spec, or a list of specs (a union matching any of them). `NULL` uses
  the current scope or, at the root context, the focused element.

## Value

`ctx`, invisibly.

## Acting on the page

The `pz_act_*()` functions use the page the way a person would. They
send real browser input, such as pointer moves, clicks and key presses,
or use the browser's own focus and text-selection methods. They never
set a form value directly.

An action with a `target` looks for it in the current scope and waits
until it matches an element. Inside a scope, `target = NULL` normally
acts on the scope's element; `pz_act_type()` can instead preserve a held
selection in a focused editable descendant. Scrolling with `by` or `to`
scrolls the scope's container. An explicit target is scrolled into view
first when needed. A few actions, like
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

[`pz_act_press()`](https://posit-dev.github.io/paparazzi/reference/pz_act_press.md)
for key combos (Enter, Control+A, ...) and
[`pz_act_click()`](https://posit-dev.github.io/paparazzi/reference/pz_act_click.md).

## Examples

``` r
page <- pz_open(pz_example("tasks"))
page |> pz_act_type("Buy milk", target = "#task_title")
pz_get_value(page, target = "#task_title")
#> [1] "Buy milk"

# Typing fires input events, so the page reacts: Add is now enabled
pz_expect_enabled(page, target = "#add_task")

# At the root, target = NULL types into the focused element
page |> pz_act_type(" and eggs")
pz_get_value(page, target = "#task_title")
#> [1] "Buy milk and eggs"
pz_close(page)
```
