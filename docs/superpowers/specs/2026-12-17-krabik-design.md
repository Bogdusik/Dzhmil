# Krabik, the drone's crab friend — design

Date: 2026-12-17.

## Why

Dzhmil lives in the air. A second character that lives on the ground gives it someone to react to, makes the desktop feel inhabited, and is a cheap, visible feature for the README and demo GIFs.

## Goals

1. **A crab on the Dock.** Krabik walks sideways along the top edge of the Dock (or the bottom of the screen when the Dock is hidden or on the side), stops, looks around and walks again.
2. **Friends with the drone.** Krabik's eyes follow Dzhmil, not the cursor. It reacts to what the drone does: waves when the drone flies low nearby, claps when the drone celebrates, watches the Hornet race, and falls asleep next to the drone when it sleeps on the Dock.
3. **Pet and carry.** Rubbing the cursor over Krabik makes it squint and blow bubbles. Dragging picks it up (legs wiggle); letting go drops it back to the ground.
4. **On/off.** A menu item and a setting "Show Krabik", on by default.

## Non-goals

- Krabik does not talk, listen, call tools or use the AI. Dzhmil stays the only voice.
- No climbing windows, no flying, no second screen in v1: Krabik stays on the screen the drone is on.
- No colour picker in v1 (one fixed palette).

## Anti-goals

- Krabik stealing clicks from the Dock or apps. Its panel ignores mouse events except over its hit shape, like the drone.
- Covering Dock icons for long: it never stops over the same icon for more than 4 s.
- Background CPU. No display link while it stands still; idle motion is Core Animation only. Target under 1% CPU at rest.
- Appearing over fullscreen apps or in screenshots Dzhmil takes (apply `ScreenPrivacy`).

## Look

Original design, drawn with `CAShapeLayer`s in the same style as `DroneLayerView` (no bitmaps, no pixel art), about 84 × 56 pt:

- Wide oval shell, coral red `0xF0544F`, a lighter top highlight `0xFF8A7A`, a thin darker rim `0xB8322E`.
- Two eye stalks with round white eyes and dark pupils in the drone's eye style; pupils move to look at the drone.
- Two big claws on short arms (the right one slightly bigger), each a two-part pincer that can open and close.
- Three thin legs on each side, alternating in a walk cycle.
- Small mouth line; a `happy` variant curves up.

Add Krabik's states to `StateGallery` so every pose can be checked by eye.

## Behaviour

States (pure, in DzhmilKit, `CrabBrain`): `idle`, `walking(to: x)`, `waving`, `clapping`, `watching`, `sleeping`, `petted`, `carried`, `falling`.

- **Ground line.** `CrabGround.line(screen:)` returns the y and x-range Krabik walks on: top of the Dock when it is at the bottom (`visibleFrame.minY`), otherwise `frame.minY` + 2 pt. Recomputed when the screen or Dock changes.
- **Walking.** Every 6–20 s from `idle` pick a target x 80–400 pt away within the range, walk sideways at 70 pt/s with the leg cycle, stop. Pure planner, seeded RNG, unit-tested.
- **Wave.** When the drone is within 220 pt horizontally and less than 260 pt above the ground line, and not more often than every 20 s, raise a claw and wave for 1.2 s.
- **Clap.** When the drone state becomes `celebrating`, clap both claws 3 times.
- **Watch.** While the Hornet is active, stop walking and follow the jet with the eyes; small hop when it lands.
- **Sleep together.** On `userIdle` (drone flies to the Dock), Krabik walks to 70 pt beside the drone's dock spot, folds its claws and closes its eyes with a small Zzz. On `userActive` it wakes with a stretch a moment after the drone.
- **Emotion echo.** When the drone plays `happy` or `laugh`, Krabik does a small hop; on `sad` it lowers its eye stalks for 2 s.
- **Petting.** Reuse `PetDetector` on Krabik's hit shape: squint, gentle sway, 2–3 small bubbles float up.
- **Carry and drop.** Mouse-down + drag on Krabik → `carried` (legs wiggle, claws open). Release → `falling` with gravity to the ground line, a small bounce, back to `idle`.
- **Quiet / fullscreen / drone hidden.** Fullscreen hides Krabik. Quiet Mode keeps it visible but stops walking. If the drone is hidden from the menu, Krabik hides too.

The brain receives events from the app (`droneMoved(center)`, `droneState(DroneState)`, `emotion(Emotion)`, `hornet(active)`, `idle`, `active`, `pet`, `dragStarted`, `dragEnded`, `tick`) and returns effects; the app only animates. Same split as `BehaviorMachine`.

## App side

- `CrabPanel`: borderless, non-activating, clear, `.floating` level just below the drone panel, joins all Spaces, `ScreenPrivacy.apply`.
- `CrabLayerView`: the layers and named animations (`walk`, `wave`, `clap`, `sleep`, `hop`, `squint`, `wiggle`).
- `CrabDirector`: owns the panel, the brain and the ground line; moves the panel while walking or falling with a display link that runs only during motion; listens to `Companion`/`DroneDirector` for drone position and state.
- `MenuBarController`: "Show Krabik" toggle. `AppSettings.showCrab` (default `true`), decoded with a fallback like the other keys.

## Tests

`CrabBrainTests` (wave distance and cooldown, clap on celebrate, sleep and wake with the drone, quiet stops walking, fullscreen hides), `CrabGroundTests` (Dock at bottom, side, hidden), walk planner range and seeded determinism.

## Left to the builder

Exact shape coordinates, timings within the stated ranges, file layout, and how the drone's position is passed to `CrabDirector`.
