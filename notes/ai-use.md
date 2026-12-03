<!-- AI may be used for setup, debugging, code assistance, search terms, explanation, and editing. You remain responsible for every submitted claim, command, result, citation, and line of code.

In notes/ai-use.md, identify each material use by tool and purpose. Include one suggestion you verified and one you rejected or corrected, when applicable. If no AI was materially used, state that. -->

# AI-USE

Tool: Claude (Anthropic). Sessions configured as claude-sonnet-5-5 through the
Assignment 3 work, and as claude-opus-5 for the final phase from 18 November onward.

Purposes and interaction summary:

* Environment: guidance on bind-mounting a local SMARTIAN clone into the Docker
  container, rebuilding with make, and diagnosing build and Docker errors (indentation
  errors in F#, Docker exit status 125). It also reviewed my experiment script and
  dry-run checklist.
* Code reading: Claude cloned SMARTIAN at badd4ff in its own environment and read the
  source to point me to relevant locations (array-size decision, seed construction,
  option parsing, CFG back edges, OnlyOwner pattern). In the final phase it also
  confirmed from the source that nothing other than UNFIXED_ARRAY_INIT_LEN sets the
  length of a 1-D argument array, and that only multi-dimensional arrays are resized
  by relocArray.
* Feasibility analysis: before any code was written for the dynamic sizing, I asked
  whether the initial balance of an account can be recovered statically. Claude
  explained what SMARTIAN's abstract domain can and cannot provide — that constructor
  constants assigned to a mapping are recoverable, that map keys are dropped at the
  keccak256 step so per-account attribution is not, and that a value copied from
  another state variable returns Top — and identified the fallback cases this forces.
* Design discussion: feedback on weaknesses in my plan and on the choice of
  loop-with-state-update as the identification signal.

Output incorporated:

* Written by Claude: Loop detection (CFG.isInLoop, FuncInfo, FuncSpec.HasLoopStore,
  AbstractInterpret.markLoopStore, and a log line in Fuzz.fs), a toy test for the loop
  logic, and pc2src.py, which maps a PC to a source line. For the final phase: the
  dynamic depth-estimation patch, covering arithmetic-constant recording in Evaluate.fs
  and Execute.fs, constant tracking and the iteration estimate in FuncInfo.fs, the new
  bounds in Config.fs, the LoopIterations field and decideLoopPlan in FuncSpec.fs, the
  estimate pass in TopLevel.fs, 1-D array sizing in Arg.fs, Transaction.fs and
  TestCase.fs, and the repetition count plus option gate in Fuzz.fs; loop-plan-test.fsx,
  a standalone test of the estimate and sizing logic; nine of the ten depth-trigger test
  contracts and the BUGS.md index that documents them.
* Written by me with guidance: test.sh, the UseExtendedFuzzing flag and the loop flag
  response: repetition of flagged functions. Claude explained F# syntax and structure and
  gave a skeleton for the helper function. The final patch was rebuilt onto my own
  version of Fuzz.fs rather than replacing it, so the extendSpecs structure and the
  option plumbing remain mine.
* Written solely by me: Report text, the presentation slides, getrunsresults.py,
  resultstotable.py, and casetriggers.py

Verification: I built and ran everything myself and fixed the build errors. I confirmed
the flag controls the new behavior, and that detection flags distributeBTR and no other
function on BitcoinRed. For the final phase I applied and
built the depth-estimation patch myself and confirmed on BitcoinRed that the extended
build reaches and reports the underflow the baseline does not. All experimental results,
on both the generated contracts (benchmark B8) and the B1 benchmark, come from my own runs and raw
outputs. Claude compiled the nine generated contracts with solc 0.4.25 in its own
environment to confirm they build and are deployable, but I deployed and fuzzed them
myself. Claude still could not compile the F# project in its environment (package access
was blocked), so it only checked syntax and tested the estimation logic separately.
