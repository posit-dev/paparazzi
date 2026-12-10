---
title: System overview
description: Read for a compact map of paparazzi's current components, primary flows, ownership boundaries, and source entry points.
---

# System overview

## Purpose and boundaries

Paparazzi turns an R script into browser interactions, screenshots, recordings, and browser-test assertions. The package owns the R API, context and scope model, staged presentation, capture orchestration, and output handoff.

Several boundaries matter when tracing behavior:

- **chromote, the Chrome DevTools Protocol (CDP), and Chrome** execute browser commands and page-side JavaScript. Paparazzi constructs those calls but does not implement a browser.
- **PaparazziServe** owns static, Shiny, Quarto, and command-backed servers when paparazzi starts them. Existing URLs and chromote sessions remain external inputs.
- **av, gifski, ffmpeg, and png** perform media encoding and image operations. **knitr, Quarto, R Markdown, and pkgdown** consume implicit media outputs.
- **later and promises** drive the event loops on which browser commands, waits, and frame capture depend.

## Component map

```mermaid
flowchart LR
  Script["R script or document"] --> API["pz_* API and R6 contexts"]
  Serve["PaparazziServe"] --> API
  Serve -->|serves app or page| Chrome["Chrome page"]
  API --> Core["Context, scope, resolution, actions"]
  API --> Present["Staging and presentation"]
  API --> Capture["Screenshot and recording"]
  Core --> CDP["chromote / CDP"]
  Present --> CDP
  Capture --> CDP
  CDP --> Chrome
  Capture --> Encode["av / gifski / ffmpeg"]
  Encode --> Media["Files, previews, knitr media"]
  Capture -->|still images| Media
```

The functional `pz_*()` API and R6 contexts share the same underlying objects. `PaparazziPage` is the root context and owns the chromote session. `PaparazziContext` adds chain-local scope, staging, and recording information without replacing the page.

Locators are lazy specifications until an operation resolves them. Resolution uses CDP against the document or a pinned scoped element set. Actions then dispatch browser input or evaluate page-side JavaScript; getters and expectations read the resulting page state.

Presentation code adds a separate overlay and staged behavior around those operations. Capture code synchronizes presentation state, obtains frames through CDP, and either writes a still image or hands a retained frame sequence to media encoders.

The Shiny value bridge reads one value per call — an input, an output, or an app-defined value the app registers with `exportTestValues()`. `pz_get_shiny_value()` and `pz_expect_shiny_value()` resolve the current document's Shiny session and its test endpoint on every read through page-side JavaScript, fetch the value as RDS, and decode it in R, so R value types survive. Apps paparazzi launches run Shiny in test mode by default (`test.mode = TRUE`, overridable through `shiny_options`), because the test endpoint exists only in test mode. The bridge distinguishes an absent name from a present `NULL`, and the expectation retries until the value matches or its timeout expires.

## Two primary flows

### Action chain

A typical chain opens a page, derives a scoped context, acts on it, and reads a result. The sequence below starts after `pz_open()` has created the page and completed its requested load or Shiny wait.

```mermaid
sequenceDiagram
  actor User
  participant API as pz_* API
  participant Resolver as Locator resolver
  participant CDP as chromote / CDP
  User->>API: pz_find(target)
  API->>Resolver: resolve with bounded polling
  Resolver->>CDP: evaluate in document or pinned root
  CDP-->>Resolver: matching element set
  Resolver-->>API: pinned element set
  API-->>User: derived scoped context
  User->>API: pz_act_click()
  API->>CDP: resolve target and check actionability
  API->>CDP: dispatch mouse events
  API-->>User: chainable context
  User->>API: pz_get_text()
  API->>CDP: read resolved element state
  API-->>User: text value
```

Locator resolution supplies auto-waiting; expectations add retrying checks with their own deadlines. Chainable operations return a context, getters return values, and expectations report through testthat. Navigation invalidates pinned scope, so subsequent operations resolve against fresh page state.

### Screenshot and recording chain

Screenshots resolve a frame and clip, synchronize cursor and annotation overlays, call `Page.captureScreenshot()` once, and write or embed the resulting image. Recordings reuse those capture mechanics on a timeline.

```mermaid
sequenceDiagram
  actor User
  participant API as pz_* API
  participant Stage as Staging and overlays
  participant Rec as Page recorder
  participant CDP as chromote / CDP
  participant Encode as Media encoders
  User->>API: pz_stage() and pz_record_start()
  API->>Rec: initialize frame, clock, and output state
  User->>API: staged action
  API->>Stage: animate and pause while recording
  Stage->>CDP: update presentation overlay
  API->>CDP: dispatch page input
  loop Poll-driven ticks or pushed screencast frames
    Rec->>CDP: synchronize overlays and capture PNG
    CDP-->>Rec: retained frame and video timestamp
  end
  User->>API: pz_record_stop()
  API->>Rec: drain pending work and capture final frame
  Rec->>Encode: resample timeline and apply output transforms
  Encode-->>User: file, preview, or knitr media
```

Staged cursor movement and related presentation animate only while recording; otherwise actions proceed to their final state. The recorder retains frame files and timestamps, tracks one pending capture, and adjusts video time for pauses and holds. At stop, resampling produces the output timeline before av or gifski encodes it. Camera moves and caption rendering become output transforms rather than changes to the application's DOM.

## Ownership and reliability landmarks

- **Page and server lifetime:** closing a `PaparazziPage` closes its browser session and any one-off server started from a path. Pages opened from a shared `PaparazziServe` handle leave that server running; the handle owns server shutdown.
- **Browser-context lifetime:** a `PaparazziBrowserContext` (`R/browser-context.R`) is a browser-state container, deliberately not a `PaparazziContext`: it holds the CDP browser-context ID, its originating `Chromote` browser, and its tracked pages. Pages opened with `browser_context =` borrow the context and keep a strong reference to it (`PaparazziPage`'s `browser_context_` field), deregistering themselves as they close. Closing the context runs one ordered path -- every tracked page closes through the normal page-close path, stopping recordings and page-owned apps, and then paparazzi disposes the CDP browser context. Disposal alone would close untracked targets without paparazzi's closed-state bookkeeping, which is why pages close first.
- **Browser loss and stale handles:** Chrome owns the browser-side context. It is created with `disposeOnDetach`, so browser process exit or a dropped CDP connection destroys the context and its state; a context disposed outside paparazzi is likewise gone, without a CDP event. After such a loss the handle reports closed and lost, `pz_open()` reconciles a handle against the browser before reuse (one `Target.getBrowserContexts()` round trip) and reusing a stale handle raises `paparazzi_error_lost`, which is also a `paparazzi_error_closed`; `pz_close()` on a page or context whose browser side is gone still runs the local cleanup -- recordings and owned apps -- and skips the browser commands that can no longer succeed. A garbage-collection finalizer disposes fire-and-forget as a backstop and never waits synchronously.
- **Scope lifetime:** scoped contexts carry pinned element handles, while the page owns their CDP object groups. Cleanup releases those groups, and navigation makes old pinned contexts unusable rather than silently retargeting them.
- **Presentation state:** staged overrides and frames travel with derived contexts. Presentation DOM lives under a pointer-transparent shadow-root overlay that locator resolution excludes from application targets.
- **Recording state:** the page owns the recorder, including retained frames, pending capture, and video-clock state. Recording contexts carry that association through a chain, and stopping the recorder restores staged presentation state.
- **Waiting and pumping:** `pz_poll()` and retrying expectations use bounded deadlines. `pump_loop()` advances chromote's child event loop through `later::run_now()` so browser callbacks and frame capture continue during waits.
- **Test isolation:** setup helpers guard Chrome, Quarto, CRAN, subprocess temporary directories, and browser teardown. `PAPARAZZI_SMOKE_ONLY=true` restricts everyday platform runs to `test-platform-smoke.R`; the full suite remains the main integration gate.

## Source map

| Area | Repository paths | Key symbols |
| --- | --- | --- |
| Opening and closing | `R/open.R` | `pz_open()`, `pz_close()` |
| Browser contexts | `R/browser-context.R` | `pz_browser_context()`, `pz_local_browser_context()`, `pz_with_browser_context()`, `PaparazziBrowserContext`, `open_context_session()` |
| Serving backends | `R/serve.R` | `PaparazziServe`, `pz_serve_shiny()`, `pz_serve_quarto()`, `pz_serve_static()`, `pz_serve_command()` |
| Page and context state | `R/context.R` | `PaparazziPage`, `PaparazziContext`, `ctx_derive()`, `ctx_return()` |
| Locators and scope | `R/loc.R`, `R/scope.R`, `R/resolve.R` | `pz_loc()`, `pz_find()`, `find_push()`, `loc_resolve()`, `target_resolver()` |
| Browser operations | `R/actions.R`, `R/get.R`, `R/expect.R`, `R/js.R` | `pz_act_click()`, `get_impl()`, `expect_impl()`, `pz_evaluate()` |
| Waits and CDP errors | `R/wait.R`, `R/utils.R` | `pz_poll()`, `pump_loop()`, `pz_wait_for_shiny_idle()`, `cdp_call()` |
| Staging and overlays | `R/stage.R`, `R/overlay.R`, `R/cursor.R`, `R/drag-preview.R` | `pz_stage()`, `ctx_stage()`, `stage_move_cursor()`, `cursor_sync()` |
| Frames and screenshots | `R/frame.R`, `R/screenshot.R` | `frame_effective()`, `frame_clip()`, `pz_screenshot()`, `screenshot_capture()` |
| Recording and output transforms | `R/record.R`, `R/camera.R`, `R/caption.R` | `page_recorder()`, `record_capture()`, `record_resample()`, `record_encode()` |
| Shiny and document integration | `R/shiny-input.R`, `R/shiny-value.R`, `R/screenshot.R`, `R/record.R` | `pz_set_shiny_input()`, `pz_get_shiny_value()`, `pz_expect_shiny_value()`, `knit_capture_path()`, `record_knit_media()` |
| Browser-test infrastructure | `tests/testthat.R`, `tests/testthat/setup-*.R`, `tests/testthat/helper-*.R`, `.agents/TESTING.md` | `PAPARAZZI_SMOKE_ONLY`, `skip_if_no_chrome()`, `skip_if_no_quarto()` |
| External package seams | `DESCRIPTION` | chromote, later, promises, processx, av, gifski, httpuv, knitr |

Use this map to choose a source module, then read its mirrored `tests/testthat/test-*.R` file for concrete behavior. Subsystem mechanics and exhaustive option or state catalogs intentionally remain in source and tests rather than in this overview.
