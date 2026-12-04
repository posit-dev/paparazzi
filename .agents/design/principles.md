---
title: Principles
description: Read when choosing between implementation or API trade-offs in paparazzi.
---

# Principles

Principles rank competing goods. They guide choices without removing judgment.

## Interpretable failures over additional coverage

Tests add weight to the system. Prefer a test whose failure names the problem over additional coverage whose failure starts an investigation into the test itself. Complexity and coverage are not worth hours of ambiguous debugging.

## Shared mental models over per-function novelty

Group related functions into API families whose behavior and expectations are consistent. Users should be able to transfer what they know from one `act_*`, `set_*`, or other family member to another. Consistent families make a large package easier to understand and navigate. Stay close to familiar Playwright ideas while making the API feel natural in R.

## Composable primitives over one-off magic

Prefer explicit, clear primitives that compose to cover many situations over one-off magical functions. A proposed per-output Shiny wait was rejected because an idle wait composed with a semantic class expectation already covered the practical need. A correct generic helper would also require delivered-since-call ordering state. When an explicit expectation can name the needed state, use it instead of adding a magical readiness helper.

## Sensible defaults over API minimalism

Choose defaults that produce reasonably good behavior without configuration. Give advanced users arguments that let them tune behavior they care about, but do not force any user through a painful tweaking process just to get a decent result. A larger configuration surface is worthwhile when it remains optional.

## Polished presentation over client-side simplicity

Tolerate client-side complexity when it improves what users see. Cursors and magical movement make recordings better, even though they require substantial front-end work. Turn that staging off for fully non-interactive testing so presentation code does not become the test's subject.

## Tidyverse-consistent R over project-specific idioms

Follow tidyverse patterns and write modern idiomatic R. Use shared purrr helpers, rlang, and related established patterns rather than inventing project-specific conventions.
