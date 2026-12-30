# Development

For behavior changes, write a focused failing test first. Verify that it
fails for the intended reason, make the smallest fix, then run
`python3 scripts/dev_console.py`. Report any skips and untested behavior.
Prefer tests that execute real game code. Use source checks for wiring.
Add fast offline Godot validators to tests/test_godot.py so they run by default.

Keep Godot, Nakama, Lua and PostgreSQL in their current roles. Discuss
changes to those boundaries with the user before implementing them.
Do not weaken the architecture test to accommodate an unapproved change.

## Before pushing

Run the quick suite on the exact commit before pushing. Fix failed or skipped
checks. In configured interactive zsh sessions, bare `git push` runs the quick
suite before connecting, verifies the remote afterward, and starts the full
gameplay suite locally in the background on that commit. Check its result and
fix failures before merging or releasing. Other push commands do not receive
that verification or background run; follow the README for those cases. A
passing quick result can be reused for the same commit. Never bypass the hook.
Install the workflow once per clone using the README instructions.
