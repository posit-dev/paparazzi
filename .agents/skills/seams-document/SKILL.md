---
name: seams-document
description: "The shared procedure for user documentation and design overviews: find the project's documentation homes, read only what the task needs, maintain affected documents with the work, verify claims against code and tests, and reconcile drift. Load it when discovering, maintaining, reviewing, or reconciling user documentation or design overviews."
metadata:
  author: Garrick Aden-Buie (@gadenbuie)
  version: "1.0"
  invocation: agent
  group: foundation
---

# Maintain documentation

User documentation and design overviews are maintained memory, whatever session touches them: an implementation unit, a review, a reconciliation, or a standalone overview.
The procedure for maintaining them lives in `<skills>/seams-document/references/documentation.md`.
Load this skill and follow that reference instead of restating its rules here.

`seams-overview` owns the standalone overview session and hands the writing to this procedure.
Implementation units apply it to the documentation their change affects.
