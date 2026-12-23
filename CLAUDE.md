# Rules for working on Dawn Patrol 2

- **One wave model.** `scripts/sim/wave.gd` bakes the tables; physics samples them and the shader samples the same tables as textures. Never re-derive the wave shape anywhere else.
- **Forces, not targets.** `board_sim.gd` never sets or eases speed toward a number. Change drag, lift, grip or drive instead. Help for the player goes through `assist` so it can be turned down.
- **Wave frame.** x = toward the beach from the crest, z = down the line, y = up from the trough. The land moves, not the wave.
- **Deterministic.** Fixed 1/60 s ticks, no `rand` in `scripts/sim`. Same wave + same inputs = same ride.
- **Sim knows nothing about the view.** `scripts/sim` is plain RefCounted code that runs headless.
- **One joystick, and it means what it looks like.** The camera stays on the beach side of the wave: up = climb, down = drop, left = race ahead, right = slow down. `RideControl` turns it into rail and weight. Matt asked for this; don't add a second stick.
- Thumb buttons go through `TouchInput.zones`; Godot GUI buttons ignore the second finger.
- Phone renderer is Forward Mobile. Render checks with `--rendering-method mobile`.
- Run tests and `sim_rides` before and after any physics change and report both.
- `Lineup` owns the session: sets, tide, wind. Only one `Wave` is live at a time; later ones are drawn as swells behind it and take over as the frame of reference when the last one has gone by.
- Surfing needs constant input: `balance` in `board_sim.gd` runs out in about 2.5 s hands-off. Keep it that way.
- **Test through real touches.** `tests/run_tests.gd` and `tools/touch_test.gd` push touch events into the real game. The joystick was dead for three releases (touch layer had zero size) while every physics-only test passed. Never judge controls from tests that set `sim.stick` directly.
- `tools/debug.keystore` signs every build and is git-ignored because this repo is public. Losing it means players must uninstall to update.
- Animation: `rider_view.gd` builds a target pose every frame and springs follow it (`_follow`, implicit so it can't explode). Add moves as targets in `_stand_pose`, never by snapping bones. Film changes with `tools/anim_strip.gd` and look at every strip.
- The mobile renderer ignores `GeometryInstance3D.transparency`, and a second DirectionalLight3D breaks the sun.
