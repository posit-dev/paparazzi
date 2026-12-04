---
title: Shiny Child-Process Setup
description: Read for the rejected r_setup proposal, the accepted app-owned documentation pattern, and evidence that could reopen the API question.
status: rejected
created: 2026-12-04
source: shinychat bookmark E2E migration spike and operator design review
---

# Proposal: Shiny Child-Process Setup

Rejected on 2026-12-04: app-owned setup is sufficient for accessible app sources, keeps test bootstrap with the app, and avoids a general child-code API in paparazzi. The discussion is preserved for reconsideration if concrete evidence changes that judgment.

- **Question:** How should paparazzi let package authors explicitly run a Shiny test app against development package sources, without weakening the boundary between the calling R session and the child app process?
- **Related:** [Shiny Test Values](0004-shiny-test-values.md); [Composable primitives over one-off magic](../design/principles.md#composable-primitives-over-one-off-magic); `paparazzi#ewrr`; [shinychat spike](https://github.com/posit-dev/shinychat/pull/477)

## Summary

This proposal considered an opt-in child-process setup hook for paparazzi-started Shiny apps. Its first use was letting package authors load development sources before the app runs, and the operator initially preferred a general hook named `r_setup` over a package-only option. After comparing the app-owned counterfactual, the operator rejected the API in favor of documenting the package-owned pattern.

## Motivation

This is a general package-testing problem, not a shinychat-specific one: any test that exercises an app created by, or relying on, functionality from the package under test can resolve the installed package instead of the development sources. In the shinychat spike, that meant paparazzi launched installed shinychat 0.5.0 instead of the worktree's 0.5.0.9000. The versions differed in navigation, branch persistence, and legacy-schema behavior. An app-specific `pkgload::load_all()` hook fixed the immediate problem. Other packages need the same distinction whenever their browser tests depend on worktree code.

Paparazzi's documented process boundary is deliberate: the app process inherits environment variables but none of the calling session's R objects, and the app loads its own dependencies. `envvars` and `shiny_options` already provide explicit process configuration. The initial design also rejected serializing Shiny app objects or inverting the process boundary. `r_setup` would preserve that boundary: authors supply code text to run in the independent child during setup; paparazzi does not serialize app objects, caller environments, or a live R session.

Verified in `R/serve.R`: `pz_serve_shiny()` serializes `shiny::runApp()` configuration and starts `Rscript -e "do.call(shiny::runApp, ...)"`. The child inherits the environment plus `envvars` overrides, but there is no package-loading hook or `.libPaths()` propagation. `pz_open()` starts that server for an app path, and `pz_local_page()` forwards to `pz_open()`, so one launch contract can cover direct, shared, and test-local pages. The test suite has a `pkgload::load_all()` helper for Quarto child processes, but nothing analogous for Shiny. A general setup hook would not add a paparazzi dependency on `pkgload`; users would install it when their setup code calls it.

Verified shinytest2 0.5.1 prior art is deliberately testthat-shaped: it infers a package by walking upward from the caller's working directory, disables development loading during R CMD check, and overrides `library()`/`require()` in the child so the first request for that package calls `pkgload::load_all(export_all = FALSE)`. It also prevents double-sourcing when the app directory is the package root. Copying that design would import working-directory inference and global function overrides. A general code hook avoids both and leaves choices such as exported visibility explicit in the setup recipe.

## Counterfactual: keep setup with the package and app

Paparazzi could add no process API. It already provides the two primitives a package needs: a fresh child process and `envvars`. A package can establish its own development-loading convention and put the bootstrap at the start of each test app:

```r
# In the app, before library(mypackage) or app code that uses it.
if (nzchar(Sys.getenv("MYPACKAGE_DEV_ROOT"))) {
  pkgload::load_all(
    Sys.getenv("MYPACKAGE_DEV_ROOT"),
    export_all = FALSE,
    export_imports = TRUE,
    attach_testthat = FALSE
  )
}

# In the test. Under R CMD check, intentionally test the installed package.
dev_root <- if (testthat::is_checking()) {
  ""
} else {
  normalizePath(testthat::test_path("../.."), winslash = "/", mustWork = TRUE)
}
page <- pz_local_page(
  app_path,
  envvars = c(MYPACKAGE_DEV_ROOT = dev_root)
)
```

The absolute development root remains valid when Shiny changes the working directory to source the app. A package can share that bootstrap through a test helper and decide its own R CMD check, package-root, multiple-development-dependency, and Shiny R-file autoloading rules. The same app-owned setup works when the app is run outside paparazzi. No non-standard evaluation, string-to-code conversion, new launch errors, or general child-code API enters paparazzi.

This is a strong alternative when a package owns purpose-built test apps. It also makes the test-only dependency visible in the app itself. The cost is that every app must cooperate before the test call can select development sources. Purpose-built test apps need a shared convention; packaged example apps must acquire test-specific code or be wrapped/copied; and migrations must discover and repeat the pattern. A generic hook moves that setup to the test launch instead.

Neither approach prevents the wrong version by default: omitting the app hook or omitting `r_setup` still runs the installed package. The comparison is ownership and reuse, not an automatic correctness guarantee.

| Consideration | App-owned setup | Proposed `r_setup` |
| --- | --- | --- |
| Paparazzi API | No new launch API or code-capture semantics | One general child-process primitive with two code forms |
| Purpose-built test apps | A shared package helper plus bootstrap in each app | Setup travels with the test launch |
| Packaged example apps | Must add test-only code or use a wrapper/copy | Can run unchanged with test setup supplied externally |
| Package-specific rules | Controlled by app/package code | Controlled explicitly by setup code; no automatic rules |
| Use outside paparazzi | Same bootstrap works with any app runner | The launch argument is paparazzi-specific |
| Default when omitted | Installed package | Installed package |
| Implementation and documentation cost | Minimal in paparazzi; repeated in packages | Central contract, validation, errors, and examples in paparazzi |

### Assessment

The counterfactual is cleaner if the only audience is packages testing purpose-built apps they control. In that case, an app-owned convention is sufficient and avoids a broad API added for one recipe.

The proposal is justified by the wider package-testing case: tests also exercise packaged examples and app entry points that should not carry test-specific bootstrap code. `r_setup` keeps test concerns in the test script, works uniformly across direct and shared Shiny launches, and composes with other child setup without adding package-discovery magic. It is a general process primitive rather than a `dev_package` special case, which fits paparazzi's existing principles. The dual code forms and arbitrary setup capability are real costs, but they remain optional and preserve the independent-process boundary.

On balance, retain `r_setup`. If packaged/example apps and reusable child setup are not considered important, prefer the counterfactual and document the app-owned recipe instead.

## Design agreements before rejection

- **First-class child setup.** Paparazzi-owned Shiny app processes will support an explicit setup hook that runs before the app. The hook addresses development-package loading without limiting the API to that one task.
- **Code runs in the child.** Setup is code to re-run in the app process, not code whose caller-side result or lexical environment is transferred. Caller-session objects and loaded namespaces are not implicitly available.
- **Captured code and strings.** Users can write regular R code that paparazzi captures and deparses without caller-side evaluation, or supply code as a string for programmatic construction. Both forms execute as code in the child; captured code does not retain its lexical environment.
- **Reusable name.** The argument is `r_setup`. It names preparation of the child R process rather than Shiny session initialization, and the same contract could later serve other paparazzi-owned R processes such as Quarto.

## Set aside

- **Package-path-only option.** The operator prefers a general child-setup hook over `dev_package = <path>`.

## Open questions

None for the rejected API. Concrete evidence that could reopen it includes an in-scope app whose accessible source cannot reasonably carry the bootstrap, repeated package-owned conventions causing observable errors, or recurring child-setup needs that `envvars` and app-owned code cannot express. Reconsideration should use this preserved analysis rather than starting from the original recommendation.

## Disposition

No `r_setup` API, production code change, or canon change was selected. The operator separately directed a documentation-only update describing the app-owned development-package pattern. The rejected implementation sketch below remains as history, not selected work.

### Rejected implementation sketch

- Add `r_setup = NULL` to `pz_open()` and `pz_serve_shiny()`, with `pz_local_page()` inheriting the option through `pz_open()`.
- Accept regular R code captured without caller-side evaluation and character strings containing R code. Captured code is deparsed; string code is parsed; both run in the child global environment before `shiny::runApp()`.
- Run setup once per paparazzi-owned Shiny app process. A shared serving handle does not rerun setup for each page or Shiny session.
- Keep the child process boundary: no caller objects, lexical environments, loaded namespaces, or library-path changes are captured. Environment overrides supplied through `envvars` remain available. Relative paths use the child working directory inherited from the caller, not an implicit app-directory base.
- Reject `r_setup` for URLs, existing browser sessions, serving handles, and non-Shiny targets rather than silently ignoring it.
- Treat setup parse errors, evaluation errors, missing packages, and invalid package paths as app-startup failures with useful child-log output and errors attributed to the exported launch call.
- Document development-package loading as a recipe using `pkgload::load_all()`, including CRAN-like visibility and how to prevent double-sourcing when the app directory is the package root. Do not infer a package, override `library()`/`require()`, change R CMD check behavior, enable Shiny test mode, or add a paparazzi dependency on `pkgload`.
- Test captured and string forms, process-once behavior for shared handles, caller-state isolation, path behavior, setup failure diagnostics, unsupported targets, and a real development-package app that would otherwise resolve an installed copy.

Not selected: applying `r_setup` to Quarto or external command servers, automatic package discovery, automatic migration of existing suites, and application-specific persistence or filesystem polling.

### Documentation requested separately

Describe the app-owned `envvars` + `pkgload::load_all()` pattern in `inst/skills/paparazzi/references/shiny.md` and `vignettes/articles/shiny.Rmd`, including when to load before app code and how R CMD check intentionally exercises the installed package. No system-overview change is needed because paparazzi's launch boundary remains unchanged.
