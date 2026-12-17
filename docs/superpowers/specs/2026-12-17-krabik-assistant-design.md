# Krabik as a full assistant — design

Date: 2026-12-17. Target release: 0.7.0. Builds on `2026-12-17-krabik-design.md`.

## Why

Krabik is a pet next to the drone. Users should be able to choose who they talk to: the drone, Krabik, or keep both on screen. Whoever is chosen must do everything the other can.

## Goals

1. **One brain, two bodies.** `Companion` (voice, screen, tools, memory, confirmations, chart review, proactive speech, updates) stays single. It drives whichever body is the assistant. Feature parity comes from sharing the code, not from copying it.
2. **Choice.** Two settings: `assistant` (`drone` | `crab`, default `drone`) and `showFriend` (default `true`, replaces `showCrab`). The friend is the other character living its ambient life. Four combinations, all supported.
3. **Krabik moves like a climber.** It walks along edges, jumps between them and clings to the screen when it has to show something.
4. **Krabik's own colours**, picked the same way as the drone's.
5. **Krabik's own transformation**, the counterpart of Hornet: Shell.

## Non-goals

- A second conversation, voice or memory. There is never more than one assistant.
- Carrying real pieces of the screen (cropped screenshot text) in a claw.
- New onboarding or demo scripts; they stay drone-based.

## Anti-goals

- Any change for a user who keeps `assistant = drone`: with the friend off the app must behave exactly as 0.6.0, and every existing test must pass unmodified.
- Losing the visible screenshot flash. It is a privacy signal and stays for both bodies.
- Krabik clinging over the thing it points at, or a bubble that goes off screen.
- A jump or a Shell run stealing clicks: panels stay click-through outside the hit shape.
- Extra CPU at rest: display links run only while something moves.

## Architecture

- **`CharacterStage`** (app, `@MainActor` protocol): everything `Companion` uses from `DroneDirector` today — `machine`, `send(_:)`, `model`, `panel`, `pointer`, `center`, `isHidden`, `setHidden`, `setQuiet`, `setTransformed`, `ensureBubbleFits`, `revealForCapture`, `point(at:label:)`, `clearPointer`, `renderImage`, `chattiness`, `idleOverride`, `onGrounded`, `start`/`stop`, and a `role` (`assistant` | `friend`). `DroneDirector` conforms as is; `CrabDirector` gains the assistant role.
- **`Companion`** holds `stage` (the assistant) and `friend` (optional) instead of `director` and `crab`. Changing `assistant` at runtime sends `.interrupted`, hides the bubble, swaps roles and keeps both characters where they are.
- **`BehaviorMachine` and `DroneState` are shared and keep their names.** Krabik in the assistant role is driven by the same machine.
- **Friend role.** Krabik as friend is today's `CrabBrain`, with its `drone…` inputs fed from whoever is the assistant. The drone as friend runs its existing ambient life (hover, wander, perch, sleep, petting, throwing) with no bubble, hotkey or conversation states; it does a happy hop when the assistant celebrates and sleeps when the assistant sleeps.
- **`Transformation`**: the transform tool, menu item, sound setting and abort rules are shared; the stage is `HornetStage` for the drone and `ShellStage` for Krabik.

## Krabik in the assistant role

### States, emotions, gestures (pure: `CrabPose`)

| Input | Krabik |
|---|---|
| `listening` | eye stalks stretch up 1 px, claws half raised, still |
| `thinking` | pupils up, one claw taps (open/closed, 3 fps) |
| `speaking` | mouth opens and closes with speech, claws hold the bubble |
| `confirming` | both claws raised open, pupils on the bubble buttons |
| `celebrating` | three claps and a hop |
| `error` | eyes droop, claws folded |
| `sleeping` | as today (folded claws, closed eyes, Zzz) |
| `flying` | walking or jumping (see Movement) |
| `happy` / `laugh` / `surprised` / `thinking` / `sad` | hop with happy mouth / fast sway / wide eyes and a jump back / tap claw / droop 2 s |
| idle `lookAround`, `tilt`, `hop`, `yawn`, `barrelRoll` | look around, sway, hop, open-mouth yawn, double claw snip |
| `startle`, dodge | wide eyes and a hop, a quick sidestep away from the cursor |

In the assistant role the eyes follow the cursor (same `EyeTracker` rules as the drone); in the friend role they follow the assistant.

### Movement (pure: `CrabPerch`, `CrabJumpPlanner`)

- **Perches.** `ground(x)` (today's ground line), `windowTop(rect, x)` (top edges from `ScreenEnvironment.windowTops`, the same source the drone perches on), `ceiling(x)` (hanging under the menu bar at `visibleFrame.maxY`, sprite flipped vertically), `glass(point)` (clinging anywhere, legs spread).
- **Walking** along the current edge works as today, within that edge's x-range.
- **Jumping** between perches follows a ballistic arc: duration 0.35–0.9 s by distance, positions snapped to whole sprite pixels, claws open in the air, a 1-pixel squash on landing.
- **Wandering.** Mostly walks; every 30–90 s it may jump to another perch. Never in Quiet Mode.
- **Losing a perch.** Perches are re-checked once a second. If the window moved or closed, Krabik falls to the ground with the existing fall.
- **Sleep.** The `flyToDock` effect sends Krabik to the ground at the x of the dock spot.
- **Thrown.** A drag released with speed keeps its horizontal velocity while falling, then bounces once.

### Showing things

- **Pointing.** `point(at:label:)` reuses `PointerLayout.droneSpot` with Krabik's size, jumps there, clings in `glass` and raises the claw nearer the target. `PointerOverlay` draws the same ring, label and arrow, starting from the claw. When the pointer clears, Krabik jumps back to its previous perch.
- **Bubble.** The same `BubbleView`, above Krabik (below it when on the ceiling). While a text bubble is shown both claws are raised and open under it, as if holding a sign. `ensureBubbleFits`: if there is no room, Krabik first jumps to the ground.
- **Screenshot.** The flash stays; Krabik adds two claw snips.
- **Clipboard.** While the clipboard tool's reply is spoken, the right claw holds a small paper sprite.

### Sounds

- "Step sound" setting (`crabStepSound`, default off) is Krabik's counterpart of the propeller sound: a soft click per step, off in Quiet Mode.
- Petting uses the existing purr.

## Colours

- `CrabLook(shell, claws, legs)` with defaults `turquoise`, `turquoise`, `frame`, stored as `crabShellColor`, `crabClawColor`, `crabLegColor`.
- `CrabPaint` derives the rest like `DronePaint` does: highlight (lighter shell), underside and stalks (darker shell), arms (darker claws). `CrabSprite` takes its palette from a `CrabLook` instead of a constant.
- Settings "Look" has two groups, Dzhmil and Krabik, each with the same presets and custom picker.
- The pointer, the bubble buttons and the eyes' accent follow the assistant's body colour.

## Shell (Krabik's Hornet)

- Krabik tucks claws, legs and eyes into the shell (three frames), then ricochets around the screen for 30 s: straight lines at about 900 pt/s, reflecting off the screen edges, four spin frames, a short trail. It then rolls back to where it started and unfolds.
- `ShellBounce` (pure): position and velocity stepped with reflection off a rect, deterministic, with a clamped `dt`.
- Same rules as Hornet: never takes clicks, starts only when not busy, hidden, quiet or fullscreen, and talking to Krabik, a bubble or a drag brings it straight back.
- The tool offered to the model depends on the assistant: `transform_into_hornet` for the drone, `transform_into_shell` for Krabik. The menu item reads "Transform into Hornet" or "Tuck into Shell". `hornetSound` becomes the shared "Transformation sound" (key unchanged).

## Prompt

`PromptBuilder` takes the assistant character. For Krabik the name and the body lines change: it is Krabik, a small pixel crab that walks, jumps and clings instead of flying, and its transformation is Shell. Everything else in the prompt is shared. Memory and profile are shared.

## Settings, menu, gallery, docs

- `AppSettings`: `assistant`, `showFriend`, `crabShellColor`, `crabClawColor`, `crabLegColor`, `crabStepSound`, each decoded with a fallback. Migration: a stored `showCrab` becomes `showFriend`.
- Settings: "Assistant" picker (Dzhmil / Krabik) and "Show friend" toggle in Personality; "Step sound" next to "Propeller sound".
- Menu: "Assistant ▸ Dzhmil / Krabik", "Show Friend", the transform item.
- `StateGallery`, Krabik tab: every `DroneState`, every emotion and idle gesture, the four perches, the bubble-holding pose, the paper, Shell frames. `--render-states` writes them all.
- README: a "Krabik" feature row and the colours row updated.
- Version: `CFBundleShortVersionString` `0.7.0`, `CFBundleVersion` `10` in `app/project.yml`, as the last commit.

## Tests

- `AppSettings`: defaults, round-trip, missing keys, `showCrab` migration.
- `CrabPose`: a pose for every `DroneState`, emotion and idle gesture.
- `CrabPerch` / `CrabJumpPlanner`: arc starts and ends on the perches, duration range, pixel snapping, ceiling flip, window-top x-range, perch loss leads to a fall.
- Pointing spot stays on screen and off the target.
- `CrabPaint`: derived colours, palette covers every sprite key for any look.
- `ShellBounce`: stays inside the rect, reflects, deterministic, returns home.
- `PromptBuilder`: name, body lines and transform tool per character.
- Friend role: Krabik reacts to a drone assistant as before; the drone as friend never enters conversation states.
- All existing suites pass unmodified.

## Order of work

One branch `feature/krabik-assistant`, one commit per step, tests and build green after each, no push:

1. This spec.
2. `CharacterStage` refactor with no behaviour change.
3. DzhmilCore, tests first: settings, `CrabLook`/`CrabPaint`, poses, perches, jump planner, `ShellBounce`, prompt.
4. Krabik in the assistant role: states, bubble, hotkey, pointing, perches, jumps, sounds.
5. Friend role for the drone, role switching, menu and settings.
6. Shell.
7. Gallery, README, version bump.

Then render every pose, and run a Debug build in both modes (`assistant = drone` with friend, `assistant = crab` with friend), reporting what was and was not seen live.

## Left to the builder

All new sprite frames, exact timings inside the stated ranges, the step and Shell sounds, file layout, and how `PointerOverlay` anchors the arrow to a claw.
