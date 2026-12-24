# Rules for working on Dawn Patrol 2

- **One wave model.** `scripts/sim/wave.gd` bakes the tables; physics samples them and the shader samples the same tables as textures. Never re-derive the wave shape anywhere else.
- **Forces, not targets.** `board_sim.gd` never sets or eases speed toward a number. Change drag, lift, grip or drive instead. Help for the player goes through `assist` so it can be turned down.
- **Wave frame.** x = toward the beach from the crest, z = down the line, y = up from the trough. The land moves, not the wave.
- **Deterministic.** Fixed 1/60 s ticks, no `rand` in `scripts/sim`. Same wave + same inputs = same ride.
- **Sim knows nothing about the view.** `scripts/sim` is plain RefCounted code that runs headless.
- **Two joysticks that work together, and both mean what they look like.** The camera stays on the beach side of the wave. Left half of the screen steers: up = climb, down = drop, left = race ahead, right = slow down. Right half is weight: left = front foot, right = back foot, up = lean into the wave, down = lean out. Leaning with a turn makes it tighter, faster and steadier; leaning against it throws you off. Steering alone must still carve the whole face. Matt asked for this (it replaced the one-stick rule). `RideControl` does the mapping.
- Thumb buttons go through `TouchInput.zones`; Godot GUI buttons ignore the second finger.
- Phone renderer is Forward Mobile. Render checks with `--rendering-method mobile`.
- Run tests and `sim_rides` before and after any physics change and report both.
- `Lineup` owns the session: sets, tide, wind. Only one `Wave` is live at a time; later ones are drawn as swells behind it and take over as the frame of reference when the last one has gone by.
- Surfing needs constant input: `balance` in `board_sim.gd` runs out in about 2.5 s hands-off. Keep it that way.
- **Test through real touches.** `tests/run_tests.gd` and `tools/touch_test.gd` push touch events into the real game. The joystick was dead for three releases (touch layer had zero size) while every physics-only test passed. Never judge controls from tests that set `sim.stick` directly.
- `tools/debug.keystore` signs every build and is git-ignored because this repo is public. Losing it means players must uninstall to update.
- Animation: `rider_view.gd` builds a target pose every frame and springs follow it (`_follow`, implicit so it can't explode). Add moves as targets in `_stand_pose`, never by snapping bones. Film changes with `tools/anim_strip.gd` and look at every strip.
- The mobile renderer ignores `GeometryInstance3D.transparency`, and a second DirectionalLight3D breaks the sun.
- Characters live in `RiderView.CAST` and share one skeleton. They are sculpted in `tools/make_characters.py`; never edit `assets/*.res` by hand. Keep them our own designs, not film or game characters. Check changes with `tools/lookbook.gd` and `tools/anim_strip.gd -- <dir> <move> <id>`.
- Particle materials need `billboard_keep_scale = true`, or unborn particles draw as a black blob.
