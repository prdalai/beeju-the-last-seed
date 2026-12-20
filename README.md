# BEEJU — The Last Seed

A cosy action game that puts climate action in your hands: your phone is the controller. You clean, sort waste, plant and protect trees, and turn a smog-choked Mumbai neighbourhood green on the big screen.

> "Mumbai has forgotten how to breathe. One seed remembers."

Built at the Claude Community India × GE Studios hackathon, Mumbai.

## Story
Hold your phone to wake **Beeju**, a small seed guardian. Together you clean the city, plant and water trees, protect them from pollution, and defeat **Dhuaan**, a smoke-and-junk monster, with one charged burst of life. As the valley turns green, Beeju hands you a seed: *"You saved my world."* Your phone then asks: *"Will you save yours?"*

## Gameplay: four 30-second phases
1. **Clean the City:** sort waste into Wet / Dry / Special / Sanitary bins; streaks build combos.
2. **Give Life:** plant seeds (shake or tap), fill water at the hand pump, pour it on saplings (tilt or hold).
3. **Protect:** clear plastic, repair tree guards, keep trees watered.
4. **Boss Dhuaan:** shield against garbage rain, tornados and smoke waves, then hold the heart and **Release!**

The Guardian Report shows score, sorting accuracy, trees saved and your rank. It is a game score, not a claim of real-world environmental impact.

## Structure
- `apps/beeju_game`: macOS host (Flutter + Flame). Authoritative game state, WebSocket server, procedural rendering, adaptive audio, NatureNarrator.
- `apps/beeju_controller`: phone controller (iOS / Android / Web). Joystick, sort, shake, tilt-to-pour, hold, and Core Haptics / Android vibration.
- `packages/beeju_shared`: protocol, models, palette and shared procedural art.
- `scripts/gen_audio.py`: generates every sound effect and music loop procedurally.

## Run
```bash
python3 scripts/gen_audio.py                      # generate audio
cd apps/beeju_controller && flutter build web --no-web-resources-cdn
cd ../beeju_game && flutter run -d macos          # add --dart-define=DEMO=true for the stage demo
```
Scan the QR code on the title screen with your phone (same Wi-Fi), or open `http://<mac-ip>:47800/` and enter the 4-digit code.
Keyboard fallback: WASD / arrow keys to move, Space / E for the action, Enter to skip, R to replay, F for fullscreen.

Optional live narration: set `ANTHROPIC_API_KEY` on the Mac (or put it in a git-ignored `secrets.json`). Without a key the game uses built-in local lines.

## How Claude was used
Claude Opus 5.5 in Claude Code built the game. It worked as lead and ran parallel subagents for city art, nature art, the phone controller, and protocol/tests. In the game, the NatureNarrator calls Opus 5.5 from the Mac host to write short lines in English, Hindi and Marathi, with a timeout and local fallback. The phone never sees the key.

## Status
Hackathon build. Tests: shared 26, game 34, controller 41, all passing; `flutter analyze` is clean.

- **Verified:** the full round runs end to end (an autopilot bot plays it); the live Claude narrator works (one real call, about 3.8 s); the iOS controller builds and installs on an iPhone; the web controller works in a browser.
- **Performance:** intro and title run at about 60 FPS. Play runs at about 50 FPS in phase 1 and dips lower in later phases on an 8 GB MacBook Air. Ground tiles and grass/flower sprites are cached as images.
- **Not yet verified on a device:** the feel of tilt, shake and haptics. The Android APK hasn't been built (Gradle needs network access and disk space).
- **Web controller over http:** browsers don't give motion sensors or haptics, so it uses touch fallbacks.

All art and audio are original and generated in code.
