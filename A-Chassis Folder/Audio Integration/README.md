# A-Chassis LFA Audio Integration

This folder is a separate, LFA-only adapter package. It does not replace or edit the original A-Chassis scripts.

## Install location

Copy the **Audio Integration** folder into:

`Car > A-Chassis Tune > A-Chassis Interface`

The A-Chassis interface is cloned into the driver's PlayerGui, so the LocalScript in this folder runs on the driver's client and reads the interface's existing `Car`, `Values`, and `IsOn` objects.

Keep the following original scripts unchanged:
- `A-Chassis Tune`
- `Drive.2`
- `Initialize`
- `MiscWeld`

## What it connects

- `Body.Engine`: engine/intake/body sound bus
- `Body.Exhaust`: exhaust and afterfire sound bus
- `Body.Transmission`: straight-cut gearbox whine bus

The adapter reads A-Chassis RPM, throttle, gear, clutch, torque, boost and velocity values. It does **not** run `EngineSimulation` or change the chassis physics. The first fixed sound profile is the existing **Lexus LFA (4.8 V10)** profile: naturally aspirated V10, 72-degree bank angle, even crank, 9,000 RPM sound redline and six-speed sequential gearbox. The LFA audio profile is independent from the checked-in generic A-Chassis tune; the vehicle's physics tune may still need a separate LFA-specific setup.

No audio UI is added. Existing `Sound` objects below the three named source parts are muted locally only after all procedural emitters start successfully, and their previous volumes are restored when the interface is removed.

## Important Roblox limitation

The current `AudioOutput` implementation uses `AudioStreamWriter`. Roblox documents this API as Studio-only and unavailable in Team Create. This integration is therefore for **local Roblox Studio testing**; it is not a working published-game/multiplayer audio solution with the current output backend. See the [AudioStreamWriter documentation](https://create.roblox.com/docs/reference/engine/classes/AudioStreamWriter).

The adapter creates three independent synthesis instances so each bus can be spatialized at its own BasePart. This is intentionally simple for the first LFA test; performance should be profiled in Studio before adding more simultaneous cars.
