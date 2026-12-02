---
name: Smoke review
description: Quick architect-level PR review for workarounds and corner cuts
placement: append
order: 50
---
Do a quick review of this change as an architect seeing it for the first time. It is already reviewed, so skip style, naming, UI markup, layout, and nits. Read the diff and enough surrounding code to judge the design. Detect the stack and judge against its documented best practices. Report only major issues:
- Workarounds and plumbing that "make it work" instead of fixing the cause or doing the correct, larger implementation.
- Corner cuts: swallowed errors, silent fallbacks, casts and `any`, hardcoded values, disabled checks, timing hacks, copy-pasted logic.
- Wrong layer or owner, leaked abstractions, state in the wrong place, new abstractions with one caller.
- Fast, shallow decisions and slop: dead code, speculative options, defensive noise, comments that narrate code.
For each finding give `file:line`, what is wrong, and the correct approach, ordered by severity. If nothing major, say so in one line. Do not change code.
