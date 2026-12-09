---
title: Browser Context Isolation
description: Read for the proposed Playwright-style browser-context isolation model and its caller, frame, and block lifecycle helpers.
status: accepted
created: 2026-12-09
accepted: 2026-12-09
source: shinychat browser-test storage investigation and operator design review
---

# Proposal: Browser Context Isolation

Accepted on 2026-12-09.

- **Question:** Should paparazzi adopt isolated browser contexts as its browser-state isolation model, and what public API makes both single-page tests and multi-page scenarios natural?
- **Related:** [Composable primitives over one-off magic](../design/principles.md#composable-primitives-over-one-off-magic); [Reference-ecosystem vocabulary](../design/invariants.md#reference-ecosystem-vocabulary); [System overview](../design/overviews/system.md)

## Summary

Paparazzi would adopt Playwright-style browser contexts as the isolation boundary for cookies, Web Storage, IndexedDB, cache, and related browser-side state. An explicit `PaparazziBrowserContext` would let a test decide how long that state lives and which pages share it, with caller-managed, frame-managed, and block-managed lifecycle helpers covering both single-page and multi-page tests. Existing calls would continue using Chrome's default browser context unchanged.

## Motivation

A Shiny test app can execute stale browser state before test code gets control. Chrome keys localStorage by origin—scheme, host, and port—and paparazzi's `random_port()` selects among a finite range. Two apps launched in one R process can therefore receive the same origin. If the first app leaves browser state behind, the second app's client JavaScript reads it during its initial boot.

A shinychat investigation demonstrated the resulting failure. Its client restores the conversation identified by `localStorage["shinychat-current:chat"]`. A colliding origin can supply a conversation ID from an earlier test app. The new app's server has a fresh store, so restoration fails and the failure path calls `new_chat()`, erasing the model state the test had seeded. Clearing storage after `pz_open()` returns is too late: the unwanted server-side effect has already happened.

The current package already limits cross-process persistence. Verified in `R/open.R`, `open_default_browser()` gives a paparazzi-started default Chrome a unique profile under `tempdir()` unless the caller supplied a profile. Chromote has merged the same policy for its development version. Neither change isolates two launches that share the default browser within one R process, and caller-supplied persistent profiles remain a supported case.

A same-origin probe page running `localStorage.clear()` before the real app page can solve the immediate ordering problem. It does not provide the broader testing model. It clears selected technologies rather than starting clean, cannot express state that should persist across page closures, and gives no way to treat several pages as one browser user. Browser contexts provide those semantics directly.

Playwright uses this model for test isolation: each test receives a fresh browser context, pages within it share state, and separate contexts do not. Paparazzi would make that explicit context its only browser-state ownership model. Its local and block lifecycle helpers would remove cleanup boilerplate without adding a competing page-owned shorthand.

### Verified mechanism and limits

Local experiments with Chrome 158 and the current chromote release verified that paparazzi can create a CDP browser context, create a target in it, attach a `ChromoteSession`, and navigate it with existing paparazzi operations. Pages in one context shared localStorage; a second context and the default context did not. Closing one page left its context and sibling pages alive. Disposing the context closed its remaining targets without changing the default context. Twenty create, navigate, close, and dispose cycles took about 2.5 seconds locally; this is a feasibility observation, not a performance guarantee.

The experiments also established two integration constraints. Attaching chromote to an existing target bypasses its normal 992 by 1323 viewport setup, so paparazzi must preserve that default itself. Disposing a context marks chromote sessions inactive but does not update `PaparazziPage`'s own closed flag, so managed cleanup must close paparazzi pages before disposing their context.

A browser context isolates **browser-side** state only. It does not isolate a Shiny app's R process, server-side store, filesystem, or port.

## Agreed

### Browser contexts are the isolation primitive

- A fresh browser context starts without browser-side state from the default context or other contexts.
- Pages opened in the same browser context share origin storage and cookies as ordinary tabs in one browser profile would.
- Separate browser contexts represent separate browser users or independent test scenarios.
- A browser context can outlive any one page. This supports persistence across tab closure, desktop and phone views of one user, multiple pages in one scenario, and multiple users with several pages each.
- A browser context cannot outlive its originating Chrome process or browser-level CDP connection. Orderly callers close contexts before closing Chrome; process exit or browser disconnection destroys the context and makes its R handle stale.
- Existing `pz_open()` calls keep their current behavior. Isolation is opt-in through the explicit browser-context handle and its lifecycle helpers.

### One explicit resource supports three cleanup styles

Paparazzi would introduce a `PaparazziBrowserContext` handle and document these three constructors together on the `?pz_browser_context` help topic:

```r
# Caller-managed: cleanup is arranged by the caller
browser_context <- pz_browser_context()
withr::defer(pz_close(browser_context))

# Frame-managed: closes when the calling test or function exits
browser_context <- pz_local_browser_context()

# Block-managed: closes when the block exits
pz_with_browser_context(function(browser_context) {
  page <- pz_open(url, browser_context = browser_context)
  # Use the page.
})
```

All three create the same kind of resource and differ only in how cleanup is arranged. The local and block helpers provide deterministic cleanup on error as well as normal exit. A finalizer is a last resort, not the primary lifecycle contract.

`pz_browser_context(browser = NULL)` would create the CDP context immediately. With `browser = NULL`, it would call `open_default_browser()` and use chromote's current default browser. A caller could instead pass an explicit `Chromote` object, which is useful when working with more than one browser or avoiding a later change to the default. The local and block constructors would accept the same optional `browser` argument. The handle would store its originating `Chromote` object and the context ID. Creating a context is not deferred until `pz_open()` or `pz_local_page()`; those functions create pages inside the existing context.

`PaparazziBrowserContext` would not inherit from `PaparazziContext`. The existing class represents an operation chain's page, scope, staging, and recording state; the new class represents a browser-state container. Public arguments, documentation, and errors would consistently say **browser context**, not bare **context**.

### `pz_open()` borrows an explicit browser context

The open API would gain one named argument after `...`:

```r
pz_open(
  x,
  ...,
  browser_context = NULL
)
```

Its ownership contract is consistent for every page:

- `browser_context = NULL` preserves the current default-context behavior.
- `browser_context = <PaparazziBrowserContext>` borrows the caller's context. Closing one page leaves the context, its state, and its other pages alive.
- Supplying `browser_context` with an existing `ChromoteSession` is an error. That session already belongs to a target and cannot be moved into another context.

`pz_local_page()` and `pz_with_page()` would forward `browser_context` to `pz_open()` as they do other open settings. They remain page-only lifecycle helpers; they would not accept a browser context as their main input or return one.

`pz_close(browser_context)` would close every tracked page through the normal paparazzi page-close path, then dispose of the context. This ordering stops recordings, releases page resources, stops page-owned app processes, and leaves page closed-state bookkeeping truthful. Closing a browser context is idempotent. A failed page opening leaves the caller-owned context alive.

If Chrome has already exited or disconnected, the browser context no longer exists. Closing its R handle would still run local page and app cleanup and mark the handle and pages closed, without trying to preserve or recreate the context. Reusing that handle with a new Chrome process would fail clearly.

A single isolated test page uses the same explicit model as a multi-page scenario:

```r
browser_context <- pz_local_browser_context()
page <- pz_local_page(serve, browser_context = browser_context)
```

Closing the page early leaves the context available for another page. Closing the context through its caller, local, or block lifecycle closes all of its pages and discards the state. One interface therefore covers clean single-page tests, persistence across page lifetimes, multiple pages or viewports as one user, and multiple users.

## Set aside

- **A storage-clearing primitive such as `pz_storage_reset()`.** It would address selected browser state at one origin but would not provide a reusable isolation and ownership model. The operator prefers the Playwright-style alternative.
- **Clear-on-close.** Cleanup after a test cannot guarantee clean state before another app's first boot, depends on the close path running, and can disturb another live page on the same origin.
- **Overloading `pz_local_page()` or `pz_with_page()` to manage browser contexts.** Those functions would otherwise return or yield a non-page resource, weakening their names and contracts. The operator prefers dedicated browser-context lifecycle helpers documented as one family.
- **A page-owned `isolated = TRUE` shorthand.** The operator prefers one interface that covers single-page and multi-page cases over two competing ownership models. `pz_local_browser_context()` and `pz_with_browser_context()` remove the cleanup boilerplate without sacrificing composition. Sharing a context owned by a page would also make closing that page invalidate its siblings or require ownership-transfer and reference-counting semantics.

## Open questions

None. Automatic R-side cleanup on `Chromote$close()` will be pursued as a separate chromote lifecycle enhancement rather than required for the initial paparazzi feature. Paparazzi will not monkey-patch `Chromote$close()` or introduce a parallel browser wrapper for it.

## Changes on acceptance

Acceptance selects the browser-context model, public APIs, implementation, tests, and documentation below. It does not start implementation, change the default behavior of existing calls, or make user documentation and design overviews current before the corresponding work lands.

### Canon

None. Clean-slate isolation remains the rationale for this API and its documentation, but the operator judged that it does not need to guide unrelated paparazzi code areas and therefore does not rise to a durable canon principle. No invariants change, and no **Planned** invariant is proposed.

### Work selected

- Add `PaparazziBrowserContext` with a CDP browser-context ID, its originating `Chromote` browser, tracked pages, and closed-state handling. Use `Target.createBrowserContext()`, `Target.createTarget(browserContextId = ...)`, and `ChromoteSession$new(targetId = ..., parent = <originating browser>)`; no high-level chromote feature or new package dependency is required.
- Add `pz_browser_context(browser = NULL)`, `pz_local_browser_context(browser = NULL, .env = caller_env())`, and `pz_with_browser_context(code, browser = NULL)` as one documented function family. With `browser = NULL`, start paparazzi's default browser when needed and use chromote's current default. Accept an explicit `Chromote` object as an alternative, retaining it as the context's parent regardless of later default-browser changes. Mirror the expression/function behavior and error-safe cleanup conventions of the existing page block helper where they apply.
- Extend `pz_open()` and `pz_close()` with the borrowed-context contract above. Keep `PaparazziBrowserContext` distinct from `PaparazziContext` and preserve the functional and R6 lifecycle styles.
- Create contexts with disposal-on-detach as a browser-disconnection backstop. Chrome remains the owner of the context and destroys it on process exit; contexts are never persisted or transferred to another Chrome process. Normal managed close closes tracked pages first and then waits for context disposal, before an orderly browser shutdown. Finalizers dispose fire-and-forget with error callbacks; they must never perform a synchronous chromote wait, which can pump the event loop at an unsafe time.
- Preserve ordinary page behavior in a context-created target, including chromote's default 992 by 1323 viewport before navigation, device overrides, load and Shiny waits, navigation errors, and app ownership. A context-created page must not differ visually merely because chromote attached to an existing target.
- Keep a strong reference from each page to its browser context. Deregister pages as they close so individual page cleanup and whole-context disposal use one ordered path without recursive close calls.
- Make closed-page behavior truthful when a session has already become inactive, including after external context disposal or target failure. Managed context close must not leave paparazzi pages appearing open.
- Reject invalid browser arguments and invalid, closed, or stale browser-context handles with classed, actionable errors attributed to the exported call. If the originating browser has died or disconnected, treat the context as already gone during close while still cleaning up local pages and app processes. Closing an already-closed handle remains safe; reusing a stale handle is an error.
- Add behavioral tests proving that default calls retain current sharing; fresh explicit contexts start clean on a dirty origin; pages in one context share localStorage and cookies; separate contexts do not; state survives page closure and reopening; and contexts are disposed on normal close, error cleanup, and local/block cleanup.
- Test whole-context close with several pages, including normal page-resource cleanup and page-owned app shutdown; idempotent close; reuse after close; browser-death and disconnection handling; default and explicit browser selection; invalid browser and handle validation; wrapped-session rejection; viewport parity; and ordinary device, navigation, and Shiny-open behavior. Browser tests use the package's CRAN-skipping helpers.
- Document that browser contexts isolate client-side state, not Shiny server state or app processes. Use `pz_local_browser_context()` for the common single-page test, and show the same interface for persistence across page lifetimes, multiple pages or viewports as one user, and multiple users.

Not selected: making isolation the default, an ambient or implicit current context, persisting or transferring contexts across Chrome processes, storage-state import/export, cookie or IndexedDB manipulation APIs, storage-clearing helpers, clear-on-close flags, per-test framework integration, automatic migration of consumer suites, or changes to auxiliary caption/keycap rendering sessions. Those ideas can be reconsidered after the core lifecycle is established.

Documentation affected: add the shared `pz_browser_context` roxygen topic and update `pz_open()`, `pz_close()`, `pz_with_page()`, and `pz_local_page()` documentation; update `_pkgdown.yml` reference navigation. Add isolation guidance and examples to `inst/skills/paparazzi/references/pages-and-serving.md`, `inst/skills/paparazzi/references/testing.md`, and `inst/skills/paparazzi/references/shiny.md`; update `vignettes/articles/shiny.Rmd` where it discusses multiple pages and test cleanup, and name the isolation model in `man/fragments/testing.Rmd`. Rebuild rendered README and pkgdown content from their owning sources. Update `.agents/design/overviews/system.md` with the browser-context ownership boundary and source map; no new overview is expected.
