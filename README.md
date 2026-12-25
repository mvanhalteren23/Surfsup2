# Dawn Patrol 2

Physics-driven surf game for Android (Godot 4.7.2, GDScript). A ground-up rebuild of `surf-game`.

Stages 1 to 3 are in: riding physics, look and sound, and free surf with sets, swell, wind and tide.

## How to surf
1. **Lineup.** You sit out the back facing the horizon. Left thumb paddles you around. The orange ring marks where the next wave peaks. DIVE under anything that breaks in front of you.
2. **GO** spins you round for a wave. Tap **PADDLE** in rhythm to fill the ring; if it isn't full when the wave lifts you, it rolls under.
3. **STAND UP** when it glows. Sitting deeper (closer to the peak) means a steeper, faster drop.
4. **Left thumb steers**: up = climb, down = drop, left = race ahead, right = slow down (stall for a tube, or cut back if you're far ahead).
5. **Right thumb moves your weight**: left = front foot (speed), right = back foot (tight turns, loads the board), up = lean into the wave, down = lean out. Lean the same way you steer and turns are tighter, faster and steadier; the faint ring shows where the turn wants you. Lean the wrong way and you fall.
6. To pump: back foot as you drop, front foot as you climb. The coloured rim is your balance. Freeze or let go and it runs out. In the air, hold down to land, left/right to spin.
7. In the tube, or perched on the peak, a **balance bar** appears: push your right thumb left and right to keep the marker in the middle. It gets harder the longer you stay. Jumps and tubes play in slow motion.
8. While paddling, slide your thumb left on PADDLE to lean forward and catch the wave sooner. Come back to the middle before a steep drop.

Surfers: **Kai**, **Dot** the hen and **Chomp** the crocodile. They all ride the same.

**DAILY WAVE**: one new wave each day, generated from the date, the same for everyone. Unlimited tries on the identical wave, three goals (stars), best score, and a streak for every day you earn at least one star. Saturdays are big. About one day in five is a storm (bigger, gusts that shove you, lightning, points x1.3); there are rain and fog days too. Copy your result to share it.

**SURF** changes the break, swell, tide, wind and time of day. **TUNE** has live feel sliders.
Keyboard: WASD steers, arrows move your weight.

## Commands
```
godot --headless --script tests/run_tests.gd         # must pass
godot --headless --script tools/sim_rides.gd -- 60   # how rides go for a simulated casual player
godot --headless --script tools/touch_test.gd        # plays the real game with a real thumb; run this for any control change
godot --headless --script tools/takeoff_test.gd      # catching waves from good and bad spots
godot --headless --script tools/soak.gd              # full game loop with a bot; also checks limbs and frame cost
xvfb-run godot --rendering-method mobile --script tools/anim_strip.gd -- build/anim   # film every move up close
xvfb-run godot --rendering-method mobile --script tools/lookbook.gd -- build/look     # menu and turntable of every character
godot --headless --script tools/daily_check.gd -- 90 v    # surfs 90 days of daily waves: catchable? fair?
godot --headless --script tools/tip_check.gd              # how long the balance bar can be held, and how often it storms
xvfb-run godot --rendering-method mobile --script tools/look_shots.gd -- build/wx         # each kind of weather, and what a frame costs
python3 tools/make_textures.py [name ...]             # rebake ocean, foam, clouds, spray, hides
python3 tools/make_characters.py ...                 # resculpt the characters (steps are at the top of the file)
python3 tools/make_sounds.py                         # rebuild every sound
bash tools/build_apk.sh                              # signed APK (needs tools/debug.keystore, not in git)
```

## Next
4. Career: contests, unlocks, boards that ride differently
5. Replays: cinematic camera and clips
