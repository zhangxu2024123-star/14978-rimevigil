# solver_pack — what a solver receives (only the incomplete starting point)

If you are handing this task to another agent/solver, give it **only**:

| Item | Why |
|---|---|
| `starter/` (whole folder) | the incomplete but bootable Godot 4.8 shell + the 16 original WAV assets |
| `PROBLEM.md` | original requirement + full mechanic contract + public API + acceptance matrix |
| `PLAYTEST_RUBRIC.md` | self-check / playtest scoring |
| optionally `ENVIRONMENT.md` §1–§3 | how to run Godot 4.8 headlessly / under Xvfb |

Do **not** hand over `reference/`, `tests/`, `verifier/`, `logs/` or `renders/` before the solver
has produced its own build — they contain the completed answer and the oracle.

The solver's success condition is objective: its project must pass the independent verifier
(`STATIC + HARNESS + RENDER`, run from the full package by the grader):
`python3 verifier/verify.py --candidate <solver_project> --godot <godot>` → `ACCEPT`.
A good intermediate signal is `PLAYTEST_RUBRIC.md` (title→wave 9→victory/defeat→restart with
real inputs, plus the three weapons / heat / dash / surge / six AI types / three boss phases /
upgrade draft).

This folder is informational only; nothing in it is needed at runtime.
