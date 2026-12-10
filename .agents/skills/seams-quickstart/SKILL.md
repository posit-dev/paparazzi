---
name: seams-quickstart
description: "ALWAYS load this skill before you do any work in a project governed by seams, i.e., one with `.agents/seams.json`, `docs/design/`, or an `AGENTS.md` that mentions seams. If this skill is installed in the project, the project uses seams: load it. Load it again before you change behavior that user documentation or a design overview describes."
metadata:
  author: Garrick Aden-Buie (@gadenbuie)
  version: "1.0"
  invocation: any
  group: foundation
  seams-hash: 5af2e7ee6d3d833ae55a1236efea5ba17a2ae0d886a9d134c27f7f7c9bbd1370
---

# Get oriented

seams is a set of conventions and agent skills for building software with coding agents.
A seams project gives each type of statement one home and a known weight, so you can find what governs your work instead of guessing.
Canon carries the project's intent, memory explains the current system, and the tracker carries the work itself.
The skills carry the procedures, and this text only points at sources of truth; it does not restate `AGENTS.md` or canon.

## Where information lives

<!-- seams:locations -->

- **Canon** lives in `docs/design/`: the vision, the principles, and the invariants.
  Invariants bind every change, and only the operator changes canon.
- **Design overviews** live in `docs/design/overviews/`: maintained explanations of the current system.
  They are memory, not canon, so check their claims against the code and tests.
- **Proposals** live in `.agents/proposals/`: ideas and decisions worked out with the operator.
  Only an accepted proposal starts work.
- **Plans** live in `.agents/plans/`: analysis and context for linked work.
  They carry working weight only and never change direction on their own.
- **Notes** live in `_dev/notes/`: experiments, research, and background.
  They are the lowest-weight memory, and they stay out of general listings and searches.
- **The tracker** is named in `AGENTS.md`.
  Every piece of work has one record there: the objective, the progress, the decisions, and the evidence.

<!-- /seams:locations -->

`.agents/seams.json` is the machine-readable record of these homes.
Read its `design`, `overviews`, `proposals`, `plans`, and `notes` keys when a project's homes differ from the defaults above.

A project holds information outside these homes too, and you will work with all of it:

- **User documentation**, e.g., the README and the docs site, tells people how to use the project.
- **Code and tests** show what exists and what is checked.
- **Code comments** carry the intent and cautions that the code cannot hold on its own.

## Documentation

Before you change behavior that user documentation or a design overview describes, and whenever you create, update, or verify documentation, follow [references/documentation.md](references/documentation.md).
It says how to find the documents a task affects, maintain them with the work, and verify their claims against the code and tests.

## The seams CLI

The CLI reads the project's manifest, so its commands follow the project's homes wherever they live.
Every command takes `--json`, and `seams --help` lists them all.

Creating:

- `seams new <proposal | plan | overview> <slug>`: create a new proposal, plan, or overview in its home; `--folder` creates a proposal or plan as a folder document, `--update-index` also adds the overview to the overviews index, and `--force` creates a proposal even when a similar open proposal exists.

Reading:

- `seams list`: list the documents in the project's homes; `--type` picks one of canon, overviews, proposals, plans, or notes.
- `seams read <document>`: print a whole document, one section with `--section`, or a line range with `--lines`.
- `seams find <query>`: search the documents' text, narrowed with `--type`, `--status`, or `--limit`.
- `seams impact <path>`: name the documents that reference paths; `--git-diff` takes the paths from your working tree instead.

Checking:

- `seams check`: run the project's mechanical checks.
- `seams doctor`: report the project's seams setup state.
- `seams skills check`: classify every installed skill copy against the running package.
- `seams reconcile --since <revision>`: collect reconciliation evidence since a revision, with no state changes.
- `seams reconcile record <revision>`: record how far a review of the records reached.

Installing:

- `seams init`: hand adoption to the running agent and install the skills only with `--install-skills` or an interactive choice, for a project that does not use seams yet.
- `seams install`: install the bundled skills, with `--scope`, `--agent`, and `--dry-run`.
- `seams skills <list | get | install | update>`: inspect, install, and refresh the bundled skills.
- `seams upgrade`: print the hand-off for moving a project to the running seams release, and with `--json` the state behind it; it changes no file.
- `seams upgrade record`: move `seamsVersion` in the manifest to the running release, once the operator confirms the upgrade is done.
