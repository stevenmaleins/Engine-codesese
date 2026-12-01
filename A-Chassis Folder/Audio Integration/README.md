# Copyable Vehicle Audio System

This is a self-contained, per-car procedural audio system for A-Chassis. There is no shared `ReplicatedStorage` system and no cross-car dependency: copy the entire Audio Integration folder into each vehicle, then customize that vehicle's `VehicleAudioConfig` ModuleScript.

## Install in Roblox Studio

Place a Folder named `Audio Integration` under:

`Car > A-Chassis Tune > A-Chassis Interface`

Create the following objects inside the folder, using the matching file contents from this directory:

| Studio object | Type | Source file |
| --- | --- | --- |
| `VehicleAudio` | LocalScript | `VehicleAudio.client.lua` |
| `VehicleAudioRuntime` | ModuleScript | `VehicleAudioRuntime.lua` |
| `VehicleAudioConfig` | ModuleScript | `VehicleAudioConfig.lua` |
| `VehicleAudioState` | ModuleScript | `VehicleAudioState.lua` |
| `EngineFiring` | ModuleScript | `EngineFiring.lua` |
| `GearboxConfig` | ModuleScript | `GearboxConfig.lua` |
| `EngineConfig` | ModuleScript | `EngineConfig.lua` |
| `SoundSynthesis` | ModuleScript | `SoundSynthesis.lua` |
| `AudioOutput` | ModuleScript | `AudioOutput.lua` |
| `TuningUIController` | ModuleScript | `TuningUIController.lua` |
| `TuningUI` | LocalScript (optional) | `TuningUI.client.lua` |

The suffixes `.client.lua` and `.lua` are repository filename conventions. In Studio, `VehicleAudio` and `TuningUI` must be LocalScripts; the others must be ModuleScripts.

Remove the previous `LFAAudio`, `LFAEnginePreset`, and `LFATuningUI` objects when moving to this layout so only the new `VehicleAudio` entry point starts audio. Keep the original `A-Chassis Tune`, `Drive.2`, `Initialize`, and `MiscWeld` scripts unchanged.

## Disable the tuner without affecting sound

The live tuner is optional and is deliberately separated from audio startup:

- In Explorer, select the `TuningUI` LocalScript and turn **Enabled** off. Engine/exhaust sound continues using the values in `VehicleAudioConfig`.
- Or set `tuning.uiEnabled = false` in `VehicleAudioConfig`.
- You can also omit the `TuningUI` LocalScript entirely. `VehicleAudioRuntime` never requires or calls the tuner, and does not depend on `TuningUIController` being present.

If you turn `TuningUI.Enabled` off during a live session, the runtime also cleans up the tuner's UI and input connections. It does not stop or recreate the audio writers.

## Per-car configuration

`VehicleAudioConfig` is the only file that should normally differ per car. It contains:

- `engine`: cylinder count, layout, bank angle, crank style, idle/redline, torque reference, acoustic lengths and valve settings.
- `vehicle` / `driveline`: procedural-model mass/radius/grip and gear ratios; these do not modify A-Chassis physics.
- `sound`: induction character, intake, scream, chamber and afterfire parameters.
- `features`: engine, exhaust, gearbox and afterfire switches. A dedicated spatial gearbox bus is not wired into the current two-bus output yet, so leave `gearbox = false` for now.
- `routing`: body/seat/engine/exhaust/transmission part names for that car.
- `audio`: baseline mic/body/room/cabin/wind/master/clip values.
- `tuning.defaults` and `tuning.curves`: stored mixer values and the seven RPM curves. These settings are applied even with the tuner disabled, so the audio doesn't change when you turn the UI off.

To make another vehicle, copy the folder, change the ID/display name and engine/driveline/sound sections, then adjust the tune defaults and curves. Do not add vehicle-name checks to `VehicleAudioRuntime` or `SoundSynthesis`; the shared code should process whatever profile it receives.

### Saving live tuning

The optional tuner edits the running parameter table for the current Play session. Press **Export** to print a replacement `defaults` table and `curves` table in Studio Output. Copy those into that car's `VehicleAudioConfig` under `tuning` to persist the values. The exported block is not written automatically to the source ModuleScript.

## What stays the same

The first profile preserves the current LFA baseline: 10-cylinder V engine, 72-degree bank angle, even crank, 9,000 RPM redline, engine level 1.45, exhaust level 0.92, rear engine send 0.80, master 0.95, and the existing seven RPM curves. The DSP implementation and 64-sample control-rate optimizations have not been retuned in this change.

The runtime creates one `SoundSynthesis` instance and writes engine and exhaust buses in a single pass, then fans them to their configured emitters. It mutes old Sounds only after the procedural output is ready and restores original volumes during cleanup.

## Roblox output-backend limitation

The current `AudioOutput` backend uses `AudioStreamWriter`, which is documented as Studio-only and unavailable in Team Create. This integration is for **local Roblox Studio testing**; it is not yet a published-game/multiplayer output backend. The audio lifecycle and output adapter remain separate so the backend can be replaced later.

## First test

1. Copy the folder into `Car > A-Chassis Tune > A-Chassis Interface` and remove the old LFA adapter/preset/UI objects.
2. Start a local Play test in Studio and sit in the driver seat.
3. Check View > Output for `[Lexus LFA Audio] Procedural engine and exhaust emitters are ready.`
4. Test with `TuningUI.Enabled = true`, then set it to `false` and test again. The engine/exhaust audio should use the same profile settings in both cases.
5. If the car uses different part names, change `routing` in `VehicleAudioConfig`; do not edit the runtime script.

This repository change has not been run inside Roblox Studio. Test locally before relying on the integration in a place file.