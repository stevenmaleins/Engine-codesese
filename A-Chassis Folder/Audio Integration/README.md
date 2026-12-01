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
| `StarterMotor` | ModuleScript | `StarterMotor.lua` |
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
- `starter`: procedural motor whine, gear-mesh harmonic, brush texture, compression-load pulses, engagement click, cranking RPM fallback and catch/release envelopes. The shared processor reads the configured firing event angles, so the crank rhythm follows each vehicle's firing order. The starter sound is emitted from the engine-bay output only.
- `features`: engine, exhaust, gearbox and afterfire switches. A dedicated spatial gearbox bus is not wired into the current two-bus output yet, so leave `gearbox = false` for now.
- `routing`: body/seat/engine/exhaust/transmission part names for that car.
- `audio`: baseline mic/body/room/cabin/wind/master/clip values.
- `tuning.defaults` and `tuning.curves`: stored mixer values and the seven RPM curves. These settings are applied even with the tuner disabled, so the audio doesn't change when you turn the UI off.

To make another vehicle, copy the folder, change the ID/display name and engine/driveline/sound sections, then adjust the tune defaults and curves. Do not add vehicle-name checks to `VehicleAudioRuntime` or `SoundSynthesis`; the shared code should process whatever profile it receives.

### Saving live tuning

The optional tuner edits the running parameter table for the current Play session. Press **Export** to print a replacement `defaults` table and `curves` table in Studio Output. Copy those into that car's `VehicleAudioConfig` under `tuning` to persist the values. The exported block is not written automatically to the source ModuleScript.

## What stays the same

The first profile preserves the current LFA baseline: 10-cylinder V engine, 72-degree bank angle, even crank, 9,000 RPM redline, engine level 1.45, exhaust level 0.92, rear engine send 0.80, master 0.95, and the existing seven RPM curves. The engine profile also records the LFA's 4,805 cc displacement and 12.0:1 compression ratio. The DSP's existing 64-sample control-rate optimizations remain in place.

### Procedural LFA starter

The starter is fully synthesized; it uses no recorded sample. The sound combines a geared electric-motor whine, pinion/flywheel mesh, an initial engagement transient and compression-load pulses timed from the generated V10 firing-event angles. While A-Chassis reports Starting, combustion remains muted; when A-Chassis clears Starting with the engine on, or RPM rises past the configured catch threshold, the starter fades out and the existing engine synthesis takes over.

The LFA profile starts with a **195 RPM nominal cranking estimate**, a 440 RPM catch threshold, a 24:1 procedural motor-to-crank speed mapping, and a 10-cylinder / 72-degree / even-fire compression cadence. Lexus documents the 1LR-GUE as a 4,805 cc, 12.0:1 V10 and says the starter cranks until the engine starts, up to 20 seconds. Lexus does not publish an exact starter cranking RPM in the owner's manual or engine specification sheet, so 195 RPM and the 440 RPM catch threshold are tunable sound-design estimates, not claimed factory measurements. The 24:1 speed mapping and nine-order mesh harmonic are also synthesis controls, not claimed OEM starter-gear specifications. When A-Chassis provides a valid cranking RPM, that live value takes precedence; the estimate is only a fallback when RPM remains near zero. The runtime follows A-Chassis' Starting value and catch RPM threshold and does not impose its own 20-second timeout. References: [Lexus LFA Owner's Manual](https://manual.lexus.jp/pdf/lfa/LFA_OM_JP_M77001J_1_1012.pdf) and [LFA technical engine specifications](https://dizzyriders.bg/uploads/files/LFA_OM77029U.pdf).

The runtime creates one `SoundSynthesis` instance and writes engine and exhaust buses in a single pass, then fans them to their configured emitters. It mutes old Sounds only after the procedural output is ready and restores original volumes during cleanup.

## Roblox output-backend limitation

The current `AudioOutput` backend uses `AudioStreamWriter`, which is documented as Studio-only and unavailable in Team Create. This integration is for **local Roblox Studio testing**; it is not yet a published-game/multiplayer output backend. The audio lifecycle and output adapter remain separate so the backend can be replaced later.

## First test

1. Copy the folder into `Car > A-Chassis Tune > A-Chassis Interface` and remove the old LFA adapter/preset/UI objects.
2. Start a local Play test in Studio and sit in the driver seat.
3. Check View > Output for `[Lexus LFA Audio] Procedural engine and exhaust emitters are ready.`
4. Test a cold start and an aborted start. You should hear the starter whine and evenly spaced cranking pulses, then a short disengagement as the engine catches. The starter should stop when A-Chassis clears Starting.
5. Test with `TuningUI.Enabled = true`, then set it to `false` and test again. The engine/exhaust and starter audio should use the same profile settings in both cases.
6. If the car uses different part names, change `routing` in `VehicleAudioConfig`; do not edit the runtime script.

This repository change has not been run inside Roblox Studio. Test locally before relying on the integration in a place file. Starter sound levels, cranking pitch and handover timing are initial per-car tuning values and may need a listening pass in Studio.