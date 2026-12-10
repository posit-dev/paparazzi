# The record side: do the documents describe what got built?

Compare canon, design overviews, user documentation, proposals, plans, and notes with the code, the tests, and each other.
Use `<skills>/seams-quickstart/references/documentation.md` for how documentation should be written and maintained.

## Collect the evidence

`seams reconcile` lists the changed files since a revision, the documents that name them, broken links, index coverage problems, and the proposals and plans to look at.
Without `--since`, it starts from the revision a review last recorded.
It interprets nothing; the judgments below are yours.
Without the CLI, use `git log` and `git diff` since the revision, and search the documentation homes for the changed paths.

Read design overviews, user documentation, other memory, and code only as each check needs.

## Checks

Work through the kinds of drift in order, and stop when the findings are enough to act on.

### Memory and canon

- Documents outside canon that claim independent authority, e.g., by saying they override canon, authorize work on their own, or can only change through their own process.
  Report each one and ask whether it should become canon or be relabeled as memory.
  Normative wording such as "must" or "never", or a present-tense specification, is not drift by itself: a design overview may own a subsystem's current contract.
  Check that such a contract agrees with canon and the code, and that intentional contract changes updated the overview with the work.
  A design overview that explains an accepted rule must link to its owning canon or proposal.
- Draft proposals or old plans that documents or commits treat as accepted.
- Markdown files that agents or tools left outside the documentation homes. `seams reconcile` doesn't look for them, so look in the familiar places: the repository root, `.agents/`, the folders other coding tools keep their memory and instructions in, e.g., `.claude/` or `.cursor/`, and the folders of files added since the recorded revision (`git diff --name-status --diff-filter=AR`).
  Use your judgment instead of listing every Markdown file, and ignore user documentation, installed skills, test fixtures, generated pages, and files another tool owns.
  Look for a file that holds design contracts, decisions, plans, or lasting background, because it can become a second source of truth.
  Such a file belongs in a home, with the design index and links updated in the same change.
  A tool's memory file, e.g., an agent instruction file, should point to canon instead of restating it.
  Skip files the design index names as tool inputs or memory kept outside the homes on purpose.
  When the operator confirms that a file belongs outside the homes, add a line to the design index that names it and says why, so later reviews don't flag it again.
  Ask the operator before moving anything.
- Accepted proposals whose approved canon changes are missing from canon.
  Those changes belong in canon at acceptance, so treat the missing canon as incomplete acceptance rather than pending implementation work.
  Report the missing text and ask the operator to confirm before applying it exactly as accepted.
  A proposal accepted before this rule may have expected the edit to wait for the work.
- `AGENTS.md` lines that restate or contradict canon instead of pointing to it.

### Accepted scope and reality

- Documents that describe what a proposal set aside, or what its acceptance did not select, as if it were built.
- Documents that describe an agreed outcome as built when it hasn't landed.

### Canon and reality

- Invariants that the code breaks.
  Cite the code and the invariant.
- Invariants marked **Planned** that the code now follows, or that a test or lint now enforces.
  Propose removing the marker.
- **Planned** invariants whose selected work was abandoned or whose direction changed.
  Ask the operator whether to reverse or amend the accepted intent.
- Canon that describes behavior the code doesn't have, or no longer has.

### Canon and the operator

- Principles that recent decisions contradict without saying so.
- Principles with no acceptable opposite, meaning no reasonable project could prefer the other side, e.g., "write correct code".
  Propose rewording each as the ranking its cost shows, e.g., "clear over clever", or moving it to the invariants if the operator would not trade it for any gain.

### Memory and reality

- Design overviews or user documentation that contradict the code and tests they name.
  Verify the claim and cite both sides.
- Documentation affected by landed work that wasn't updated, and corrections that exist only in a plan or work item.
- Lasting explanations in finished proposals or plans that belong in an owning design overview.
  In greenfield work, check the flow from proposal to plan to current-state overview.
- Overviews that contain task status, execution checklists, or implementation narratives instead of a current explanation.
- Duplicate, contradictory, or unused documents, and facts with more than one owning document.
- Plans and notes about work that has finished, which a fresh agent might mistake for current plans.
  Mark them historical and keep them outside normal navigation after their lasting explanations reach the owning overview.
- Navigation tooling or frontmatter that costs more to maintain than a simple index would.

### Process and conventions

- Proposals whose status doesn't match what happened, e.g., work landed from a draft, and draft proposals with no activity.
  Ask the operator for each one's status.
- Decisions recorded only in a commit message.
- Work that changed canon without a proposal or the operator's request.
- Documents that copy a status the tracker owns, so the same work has more than one status source.

## Lessons

At the end of an epic or a review of a period, look for what canon could have answered.
Leave one-off answers on their work items.

- Repeated decisions in proposals, work items, or commits that follow the same reasoning.
  Propose the principle that would have made them.
- Decisions the operator made since the last review whose reasons would answer future questions.
  Propose the principle each one implies, and apply the acceptable-opposite test: a reasonable project could prefer the opposite.
  When none could, ask what the decision cost and propose the ranking the cost shows.
- Questions that reached the operator during recent work, where canon could have given the answer.
  Propose the principle, non-goal, or invariant that would have answered each one.

## What became real

Summarize what landed since the last review, at the operator's level, starting with what they can try and how.
