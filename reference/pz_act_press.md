# Press key combinations

Presses one or more key combinations against whatever the page currently
has focused, e.g. `"Enter"`, `"Control+A"`, `c("Shift+Tab", "Escape")`.
A vector presses each combination fully (down then up) in order. Specs
are `"Mod+Mod+Key"` strings with the modifiers Control, Shift, Alt,
Meta, and Mod (matched case-insensitively) and a named key (Enter, Tab,
Escape, Backspace, arrows, F1-F12, ...) or a single printable character.
`Mod` resolves to Meta on browsers reporting a Mac platform
(`navigator.userAgentData.platform` or `navigator.platform`), and
Control otherwise. Following Playwright, an uppercase letter or shifted
symbol implies Shift: `"Control+A"` sends Control+Shift+A. Use lowercase
`"Mod+a"` to select all in the focused input, textarea, or editable
element.

On Mac, Chrome ignores a Command key event unless it also names the
editing command, so paparazzi sends the command with these chords:
`Meta+a`, `Meta+c`, `Meta+x`, `Meta+v`, `Meta+z`, `Meta+Shift+z`,
`Meta+Backspace`, `Meta+Delete`, the four arrow keys with Meta, and
ArrowUp and ArrowDown with Alt. Arrow chords also work with Shift added.
Control chords get the same treatment, because a Mac user's Control keys
are text-field bindings rather than shortcuts: `Control+a` and
`Control+e` move to the start and end of the paragraph, `Control+k`
deletes to the paragraph's end, `Control+d` and `Control+h` delete
forward and backward, `Control+b` and `Control+f` move by a character,
`Control+p` and `Control+n` move up and down a line, and `Control+t`
transposes the characters around the caret. With Shift added, the same
Control chords extend the selection instead of moving the caret:
`Control+A`/`E` reach the paragraph's start and end, `Control+B`/`F`
move a character, and `Control+P`/`N` a line, whether the key is written
capitalized or as `Control+Shift+a`. `Control+Alt+b` and `Control+Alt+f`
move by a word. So `Control+a` doesn't select all on Mac; use `Mod+a`.
Other chords go through as plain key events.

Keys only reach focused elements; call
[`pz_act_click()`](https://posit-dev.github.io/paparazzi/reference/pz_act_click.md)
or
[`pz_act_focus()`](https://posit-dev.github.io/paparazzi/reference/pz_act_focus.md)
first to focus the element you're typing into.

## Usage

``` r
pz_act_press(ctx, key, ..., show_keys = NULL)
```

## Arguments

- ctx:

  A paparazzi context.

- key:

  A character vector of key specs.

- ...:

  Checked empty; reserved for future use.

- show_keys:

  `NULL` uses the page's
  [`pz_stage()`](https://posit-dev.github.io/paparazzi/reference/pz_stage.md)
  setting (initially `"none"`). `"words"` shows named modifier keycaps,
  `"mac"` uses Mac symbols, and `"both"` shows `Mod` as `Ctrl / Cmd`.
  Keystroke callouts appear only in recordings; subsequent calls replace
  earlier ones. A vector is displayed as a single sequence. In a GIF
  recording, keystroke callouts need the av package.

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
`pz_act_press()`, take no target and act on the focused element instead.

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

[`pz_act_type()`](https://posit-dev.github.io/paparazzi/reference/pz_act_type.md)
to insert text.

## Examples

``` r
page <- pz_open(pz_example("tasks"))
page |>
  pz_act_type("Buy milkk", target = "#task_title") |>
  pz_act_press("Backspace")
pz_get_value(page, target = "#task_title")
#> [1] "Buy milk"

# Enter submits the form; the page shows "Saving..." before the task appears
page |> pz_act_press("Enter")
pz_expect_text(page, pz_regex("Saved"), target = "#status")
pz_get_text(page, target = pz_loc(".task-title", which = "first"))
#> [1] "Buy milk"

# A vector presses keys in sequence; + joins keys pressed together
page |> pz_act_press(c("Tab", "Shift+Tab"))
pz_expect_focused(page, target = "#task_title")
pz_close(page)
```
