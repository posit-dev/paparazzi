---
name: seams-review
description: "Load when you review a commit range, a branch, or a pull request in a project that has `docs/design/` or an `AGENTS.md` that mentions seams, or when the operator asks you to review an epic or the project's documents, as `/seams-review [proposal | tracker reference | range]`."
metadata:
  author: Garrick Aden-Buie (@gadenbuie)
  version: "1.0"
  invocation: any
  group: foundation
  seams-hash: 47ccc12fd53a6be5aa0740cc7a00507fd742ef263d1e902949e60433321e363d
---

# Review work and records

A review looks for drift from two sides.
The **intent side** asks whether what got built is what was wanted.
It compares the work with the documents that say what to build: canon, accepted proposals, plans, and the read-back.
The **record side** asks whether the documents describe what got built.
It compares user documentation, design overviews, and other memory with the code, the tests, and canon.

You find drift and propose how to fix it.
The operator accepts every change to canon.

## Drift

Drift is a gap between two things that should agree, which nobody decided to accept.
Canon, memory, reality, and the operator's current intent should agree with each other, and drift can open between any two of them.
A gap someone accepted carries a marker, e.g., a **Planned** invariant, or a draft or deferred proposal, so drift is a gap with no marker.
The most serious kind is memory guiding work as if it were canon, because it changes the project's direction without the operator's acceptance.

Check the kinds in this order, from the most to the least influence on future work:

1. **Memory and canon:** an overview, a draft, a stray Markdown file, or an `AGENTS.md` line steers work as if it were canon.
1. **Accepted scope and reality:** landed work does more, less, or something different from what the proposal and its read-back selected.
   The intent side catches it in the code.
   The record side catches it in the documents, e.g., a proposal's set-aside option now described in an overview.
1. **Canon and reality:** an invariant the code breaks, a **Planned** invariant that is now true, or canon that describes behavior the code doesn't have.
1. **Canon and the operator:** recent decisions contradict a principle without saying so, or a vision outcome no longer guides decisions.
1. **Memory and reality:** stale user documentation or overviews, and plans or notes about finished work.
1. **Process and conventions:** gaps visible in the repository, e.g., a decision recorded only in a commit message, a proposal whose status doesn't match what landed, or work that changed canon without a proposal.

## Choose the scope

Anything after the argument is an instruction from the operator, and it overrides this skill.

- **A change,** i.e., a commit range, a branch, or a pull request: run the intent side against the change's work item and canon, and the record side for the documents the change affects.
- **An epic,** named by an accepted proposal or a tracker reference: run the intent side against the accepted proposal, its read-back, and canon, and the record side for the documents the epic touched.
  Then collect lessons and report what became real.
- **No argument:** review the records since the last recorded revision. `seams reconcile` collects the evidence from that revision when one is recorded.
  When none is recorded, ask the operator where to start, or review the whole project.
  Then collect lessons and report what became real.

Record the revision you reviewed.

## Read

Read `AGENTS.md` and the canon files named by the design index in full.
Read everything else only as a check needs it.

- For the intent side, follow [references/intent.md](references/intent.md).
- For the record side, follow [references/records.md](references/records.md).

Don't read the implementer's notes or hand-offs before you form your own view of a change, so the review stays independent.
Don't inspect or tidy the work tracker's contents: the tracker usually lives outside the repository, and a review should not step on another system.
Read the work item and the proposal or read-back the work came from, because those say what was wanted.

## Report

A short report, or no findings, is a good result.
Don't report findings because the task was to review, and don't sweep every corner looking for more.
The largest problems are often easier to see from a higher level, so start with the kinds of drift that steer future work, and stop when the findings are enough to act on.
Say what you didn't check.

For each finding give:

- **What:** the drift, in one or two sentences.
- **Where:** the file and line, the section, or the commit.
- **Evidence:** what you read or ran that shows it.
- **Severity,** for a finding in code: critical, high, medium, or low.
- **Proposed fix:** the change to the code, or the exact text to add, change, or remove in canon or documentation, or the status or label to change in working memory.

Group the proposed canon changes so the operator can accept or reject each one.
If there are many, put them in a proposal (`seams-propose`).
Write the report for the operator (`seams-orient`).

## Fix only what the operator accepts

Fix only what the operator accepts, and only within the scope they gave.

- Apply accepted canon changes exactly as proposed.
- Correct accepted documentation changes in the owning user document or design overview, and verify the new claims against code and tests.
- Relabel or archive working memory instead of deleting it, unless the operator asks for deletion.
- Update links in the same change.
- Run the project's documentation checks and report what passed and what you could not run.

When nobody is present to accept changes, e.g., a run the operator scheduled, only report.
Write the report, draft proposals for canon changes, and record findings that need work somewhere durable, e.g., a backlog item or a file the operator will read.
Change no documents.

## Record how far the record side reached

After a review of the records, once the report is delivered and its findings are recorded somewhere durable, record the revision you reviewed:

```sh
seams reconcile record <revision>
```

The revision marks what was reviewed, not what was fixed.
The command refuses a revision that isn't on the default branch, or one that comes before the revision already recorded.
Don't record a revision after reviewing only a change that hasn't landed on the default branch.
