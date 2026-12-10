# The intent side: was what got built what was wanted?

Compare the work with the documents that say what to build.
Weigh each finding against canon and the work's own scope, not only against the diff.

## One change

Read the work item and anything it links, the canon that governs it, and the change (`git log -p <range>`).
Read the repository's own review instructions when it has them.

- **Scope and acceptance:** the change does what the work item asks and proves what it says it proves.
  Behavior another work item owns is not a finding against this one.
- **Correctness:** wrong results, missing or weak tests, unsafe handling, and edge cases the change creates.
- **Invariants:** a change that breaks an invariant, including one marked **Planned**, which binds new work.
  Cite the invariant and the code.
- **Silent consequential decisions:** a choice about product behavior, persistent data, public or shared interfaces, safety, or acceptance that the work item left open and the implementer made without asking.
  It is a finding even when the choice looks reasonable, because the operator never made it.
- **Contracts:** a change to a contract a design overview owns, without canon, an accepted proposal, or the operator's request authorizing it.
- **Claims of done:** a claim that work is done without the commands, tests, or checks that show it.
- **Documentation:** the user documentation and design overviews the change affects are updated with it.
  Verify their claims against the code and tests.
  Flag stale or missing documentation, and task status or implementation history added to a current-state overview.
  Call out new cautions, unexpected complexity, and places where the implementation departed from the previous description.

## A whole epic

A reviewer of one unit checks a change against its predecessor, not against the whole feature.
Every unit can pass that review while the whole moves away from what the operator accepted through many small, reasonable steps.
At the end of an epic, review the whole change against what was accepted.

Read the accepted proposal in full: what was agreed, what was set aside and why, and what acceptance selects and does not select.
Read the read-back recorded on the root item: what would be built, what the implementers may not do, and when they would stop and ask.

- **More than was selected:** work outside what acceptance selects, or a set-aside option that came back.
- **Less than was selected:** an agreed outcome that didn't land, without a recorded decision to defer it.
- **Something different:** an outcome that landed in a form the proposal didn't describe.
- **The read-back's limits:** something the read-back said implementers may not do, done whole or in pieces.
- **Questions that should have reached the operator:** decisions recorded on work items or in commits that changed what gets built, but were never put to the operator.

## After the review

Show the operator what to try and what to read, at their level of detail (`seams-orient`).
Ask them to read the relevant documentation and try the software.
Their corrections can lead to a documentation fix, an implementation change, or a proposed canon change.
