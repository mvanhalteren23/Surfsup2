# Dawn Patrol 2

Physics-driven surf game for Android (Godot 4.7.2, GDScript). A ground-up rebuild of `surf-game`.

Stages 1 to 3 are in: riding physics, look and sound, and free surf with sets, swell, wind and tide.

## How to surf
1. **Lineup.** You sit out the back facing the horizon. Left thumb paddles you around. The orange ring marks where the next wave peaks. DIVE under anything that breaks in front of you.
2. **GO** spins you round for a wave. Tap **PADDLE** in rhythm to fill the ring; if it isn't full when the wave lifts you, it rolls under.
3. **STAND UP** when it glows. Sitting deeper (closer to the peak) means a steeper, faster drop.
4. **Left thumb** points the board: right = up the face, left = down, up = down the line, down = cut back.
5. **Right thumb** is your legs: up = DRIVE for speed; down = LOAD (tighter turns), let go to POP. Holding LOAD in a straight line stalls you for the tube, and LOAD as you come down from an air soaks up the landing.

**SURF** changes the break, swell, tide, wind and time of day. **TUNE** has live feel sliders.
Keyboard: WASD, up/down arrows.

## Commands
```
godot --headless --script tests/run_tests.gd         # must pass
godot --headless --script tools/sim_rides.gd -- 60   # how rides go for a simulated casual player
godot --headless --script tools/carve_test.gd        # how far you can swing the board
godot --headless --script tools/takeoff_test.gd      # catching waves from good and bad spots
godot --headless --script tools/soak.gd              # full game loop with a bot; also checks limbs and frame cost
xvfb-run godot --rendering-method mobile --script tools/anim_strip.gd -- build/anim   # film every move up close
python3 tools/make_sounds.py                         # rebuild every sound
bash tools/build_apk.sh                              # signed APK (needs tools/debug.keystore, not in git)
```

## Next
4. Career: contests, unlocks, boards that ride differently
5. Replays: cinematic camera and clips
