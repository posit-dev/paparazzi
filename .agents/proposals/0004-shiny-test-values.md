---
title: Shiny Test Values
description: Read for the proposed boundary and API for reading and expecting Shiny input, output, and exported values.
status: accepted
created: 2026-12-04
accepted: 2026-12-04
source: shinychat bookmark E2E migration spike and operator design review
---

# Proposal: Shiny Test Values

- **Question:** Should paparazzi expose Shiny input, output, and exported test values, and if so, what explicit reading and expectation model fits its browser-testing API?
- **Related:** [Shiny Child-Process Setup](0003-shiny-development-package-loading.md); [Composable primitives over one-off magic](../design/principles.md#composable-primitives-over-one-off-magic); [shinychat spike](https://github.com/posit-dev/shinychat/pull/477)

## Summary

This proposal would add a deliberate API for reading Shiny input, output, and application-exported values from the current app session, plus retrying expectations over explicit expected values. It is for Shiny tests whose important result is server-side state rather than visible DOM. Neither getters nor expectations would create snapshot files, and actions would not infer their results.

## Motivation

Some Shiny test outcomes live in server-side R state rather than in the page. A test may need to check a reactive calculation, the number of requests an app made, or an app-defined record without adding test-only text to the UI. Browser actions can trigger those outcomes, but DOM expectations cannot observe them directly. A focused value API would let the same test act in the browser and check a specific input, output, or app-defined R value without building a private JavaScript bridge or adopting snapshot-file testing.

Paparazzi already combines browser actions, terminal getters, and retrying expectations. It also documents a clear limit: idle means Shiny's connection and busy signals have settled, not that a particular input was acknowledged or a particular application side effect finished. The proposed API preserves that explicit act-then-expect boundary rather than treating idle or a value read as proof of an arbitrary result.

Verified in the current package: `pz_set_shiny_input()` and `pz_wait_for_shiny_idle()` are the only Shiny-specific operation APIs. `shiny_options = list(test.mode = TRUE)` is passed through to `shiny::runApp()` but paparazzi does not enable test mode itself. There is no input/output/export reader or snapshot-endpoint integration. Generic `pz_evaluate()` uses JavaScript/CDP serialization, which is not a contract for preserving arbitrary R value types.

## Verified Shiny and shinytest2 behavior

Shiny 0.14.2 introduced `exportTestValues()` so a test driver could query values internal to an app's server function ([Shiny NEWS, #1436](https://github.com/rstudio/shiny/blob/main/NEWS.md#shiny-0142)). Shiny 1.0.4 added the snapshot preprocessing hooks. The proposal adopts Shiny 1.0.4 as a pragmatic minimum supported version rather than claiming a complete audit of historical releases. In the verified Shiny 1.14.0 implementation, the session-scoped test-snapshot endpoint is available only in test mode. It can return selected inputs, outputs, and exported values as RDS, preserving R objects better than browser JSON serialization. Inputs and outputs use Shiny's snapshot preprocessing hooks; output errors appear as values describing the error. Exported values registered with `exportTestValues()` are stored as expressions and evaluated in the live app session every time the endpoint is read. Test mode therefore exposes server state and read-time evaluation, so it belongs in tests rather than production apps.

Shinytest2 0.5.1 uses that RDS endpoint for programmatic reads. Its single-value getter returns `NULL` when a name is absent, conflating absence with an actual `NULL`; its waiting helper also ignores `NULL` and the empty string. It captures the session-specific endpoint once during initialization and has no reload support. Paparazzi should not copy those limitations: absence and `NULL` can be distinguished from the returned named lists, and the endpoint can be resolved against the current page session on every read.

The word "snapshot" in Shiny's endpoint name describes the transport, not the proposed testing model. `pz_get_shiny_value()` would return an ordinary R value. `pz_expect_shiny_value(value, ...)` would retry until the named value matches the explicit `value` or a bounded timeout expires. It would not read or write a baseline, use `testthat::expect_snapshot*()`, or provide snapshot-update tooling. A user who wants snapshots could pass getter results to testthat's ordinary snapshot helpers.

## What an export is

Shiny's [`exportTestValues()`](https://shiny.posit.co/r/reference/shiny/latest/exporttestvalues.html) reference says that the function "registers expressions" for test mode. Shinytest2's AppDriver guide has a section titled ["Exporting reactive values"](https://rstudio.github.io/shinytest2/reference/AppDriver.html#exporting-reactive-values) and calls it an "underutilized method" for exposing internal app values without creating a corresponding input or output. Thus `export` is established API vocabulary, but an exported value is best introduced in prose as an **app-defined test value**.

In the shinychat spike, `provider_calls` is a counter for calls to the model provider. The test app owns that counter and increments it when its deterministic fake provider is invoked. A simplified version is:

```r
server <- function(input, output, session) {
  provider_calls <- shiny::reactiveVal(0L)

  reply_for <- function(...) {
    provider_calls(provider_calls() + 1L)
    # Return a deterministic response.
  }

  session$exportTestValues(provider_calls = provider_calls())
}
```

`provider_calls` is not an input named `input$provider_calls` or an output named `output$provider_calls`. It is server-side state that the app author deliberately makes available to tests. `pz_get_shiny_value(page, export = "provider_calls")` would return the current integer count. A test could distinguish a display-only action from one that called the provider even when the visible transcript alone could not. Paparazzi cannot read this value from an app that does not register it.

Inputs and outputs do not need `exportTestValues()` registration; Shiny makes their test values available in test mode. Exported values are the additional, app-defined kind.

All three kinds support modules through their fully qualified Shiny names. Inside `moduleServer("editor", ...)`, `ns("priority")` produces the input or output ID `"editor-priority"`; Shiny also applies that namespace when the module session calls `exportTestValues(provider_calls = ...)`, producing the export name `"editor-provider_calls"`. Nested modules concatenate their prefixes. Shinytest2 passes the requested name to Shiny unchanged rather than adding a namespace for the caller. Paparazzi would do the same: `input = "editor-priority"` and `export = "editor-provider_calls"` need no separate module argument or namespace resolution.

The exported name is usually registered once during server setup. It does not disappear and reappear as the counter changes: after registration, an expectation for `2` can observe an existing value of `0` or `1` and keep polling until it becomes `2`. The name is absent before registration, after a new session starts but before its setup reaches registration, or when the app never registers it. A registered export whose current value is `NULL` is present, not absent. Inputs can be absent before their first client value, and outputs before their first recorded flush.

The proposed getter would fail informatively when a requested name is absent; the expectation would keep polling for a present, matching value until its deadline. This distinguishes a not-yet-registered name from a registered `NULL`, while avoiding shinytest2's conflation of those states.

Only inputs have a direct Shiny-specific setter: the existing `pz_set_shiny_input()`. Outputs and app-defined test values remain read-only. Browser actions and input changes can make the server update them indirectly, after which a test can get or expect the result. Generic DOM setters do not become Shiny output or export setters.

## Agreed

- **Getter and explicit-value expectation.** The design includes both a terminal getter and a retrying expectation. The expectation compares against an expected value written in the call.
- **No implicit snapshot testing.** Getters return values that users can pass to ordinary testthat expectations or snapshot helpers; paparazzi would not add a snapshot workflow.
- **One named value per call.** Each read or expectation selects exactly one input, output, or app-defined test value. All-value and multi-value reads are outside the initial scope.
- **One selector-based family.** The public functions are `pz_get_shiny_value()` and `pz_expect_shiny_value()`, with exactly one of `input =`, `output =`, or `export =` per call. This preserves shinytest2's selector vocabulary without adding six kind-specific functions.
- **Tolerant equality by default.** The expectation uses base R `all.equal()` semantics by default, allowing ordinary numeric tolerance.
- **Custom comparators.** `compare =` accepts a function of `(actual, expected)`. Logical `TRUE`/`FALSE` results and character vectors of differences are supported, so `all.equal`, `identical`, custom functions, and `waldo::compare` compose directly. Documentation recommends `waldo::compare()` for structured R values, but paparazzi keeps base R equality as the default and does not require waldo.

## Set aside

- **Implicit snapshot expectations.** The operator does not want shinytest2-style snapshot-file primitives or expectations that silently create snapshots.
- **Separate functions for each value kind.** A single selector-based family is preferable to three getters plus three expectations.
- **Name plus `from =` selector.** Named `input =`, `output =`, and `export =` selectors are clearer and closer to the reference ecosystem.
- **Fixed-only or logical-only comparison.** The comparator preserves custom asynchronous checks and character difference output, including direct use of `waldo::compare()`.

## Open questions

None.

## Changes on acceptance

Acceptance (amended by the operator after acceptance to enable test mode by default for paparazzi-launched apps) selects the Shiny value API, implementation, tests, and documentation below. It does not start implementation or adopt a snapshot-testing workflow.

### Canon

None. Existing canon already covers composable primitives, consistent API families, bounded polling, informative failures, and dual chaining. The `input =`, `output =`, and `export =` selector names are this proposal's own decision, informed by shinytest2 rather than required by the existing Reference-ecosystem vocabulary invariant.

### Work selected

- Add `pz_get_shiny_value(ctx, input = NULL, output = NULL, export = NULL, ...)` and `pz_expect_shiny_value(ctx, value, input = NULL, output = NULL, export = NULL, ..., compare = all.equal, not = FALSE, timeout = NULL)`. Exactly one selector must contain a single name. Preserve the functional/R6 dual interface and the terminal-getter versus chainable-expectation contracts.
- Support Shiny 1.0.4 and later for the value API, with an actionable version failure from these functions for older Shiny installations. Keep the existing unversioned Shiny dependency for other features rather than imposing a new package-wide floor. Read one value from Shiny's session-scoped test endpoint using its RDS representation. Return inputs, outputs, and app-defined test values with Shiny's snapshot preprocessing. Output errors remain the descriptive values Shiny returns rather than becoming R errors. Unsupported serialization fails clearly.
- Enable test mode by default for apps paparazzi launches. `pz_serve_shiny()` (and so `pz_open()` and `pz_app()` on app paths) sets `test.mode = TRUE` unless `shiny_options` sets `test.mode` itself, so users need not handle this detail when launching the app by hand is the only alternative. An explicit `test.mode = FALSE` is honored. Already-running servers are supported when their current session exposes an accessible test endpoint. Non-Shiny pages and sessions without test mode fail with actionable guidance, including how to enable test mode for apps paparazzi did not launch. Document the default and the opt-out, and that test mode exposes server state and re-evaluates exports on each read.
- Resolve the current page's Shiny session and endpoint on every read. Same-session navigation retains values; reloads or navigations that create a new session read the new session. Do not cache values or reuse a previous document's session endpoint.
- Distinguish absence from `NULL`. The getter fails immediately with the missing kind and name. The expectation retries while the name is absent or the comparison fails, then reports the last observation or absence at a bounded timeout. A present `NULL` can match an expected `NULL`; absence cannot. `not = TRUE` also requires the name to exist and negates only the comparison.
- Use `all.equal()` semantics by default. A custom comparator receives `(actual, expected)` and returns `TRUE`/`FALSE` or a character vector of differences, with an empty vector meaning equality. Invalid comparator results or errors fail clearly. Preserve comparator difference text in timeout diagnostics alongside the named value and last observation.
- Document that every read evaluates exported expressions in the live app session. Exported expressions must be side-effect-free, especially when an expectation polls them. Value reads and Shiny idle do not acknowledge filesystem writes or other application persistence.
- Recommend `waldo::compare()` as an optional comparator for structured R values without making it the default or an imported dependency. Any test/example use remains optional and guarded by package availability.
- Test all three value kinds, including fully qualified input, output, and export names from nested modules, scalar validation, R value fidelity, missing names versus `NULL`, output errors, test-mode diagnostics, same-session navigation and reload, retry and timeout behavior, `not = TRUE`, default and custom comparators, testthat integration, and failures outside testthat. Include a real app-defined value such as a provider-call counter rather than testing only static fixtures.

Not selected: all-value or multi-value reads, output/export setters, snapshot files or snapshot-update tooling, enabling test mode for apps paparazzi did not launch, automatic development-package loading, arbitrary filesystem polling, and automatic shinytest2 suite conversion.

Documentation affected: add Shiny value guidance to `inst/skills/paparazzi/references/shiny.md` and `inst/skills/paparazzi/references/testing.md`, the corresponding roxygen, and `vignettes/articles/shiny.Rmd`. Update the shinytest2 comparisons in `man/fragments/testing.Rmd` and `vignettes/articles/shiny.Rmd`, then rebuild rendered README/pkgdown content from their owning sources. Document explicit test mode, app-defined values through `exportTestValues()`, fully qualified module names for all three kinds, absence versus `NULL`, navigation, side-effect-free exports, and optional `waldo::compare()`. Update `.agents/design/overviews/system.md` with the current-session Shiny value bridge; no new overview is expected.
