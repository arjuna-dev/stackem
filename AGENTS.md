# Development

For behavior changes, write a focused failing test first. Verify that it
fails for the intended reason, make the smallest fix, then run
`python3 scripts/dev_console.py`. Report any skips and untested behavior.
Prefer tests that execute real game code. Use source checks for wiring.
Add fast offline Godot validators to tests/test_godot.py so they run by default.

Keep Godot, Nakama, Lua and PostgreSQL in their current roles. Discuss
changes to those boundaries with the user before implementing them.
Do not weaken the architecture test to accommodate an unapproved change.
