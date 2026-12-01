# A-Chassis LFA Audio Integration

This folder is a separate, LFA-only adapter package. It does not replace or edit the original A-Chassis scripts.

## Install into Roblox Studio

Open the uploaded `lfa.rbxm` model in Studio. In Explorer, find:

`Car > A-Chassis Tune > A-Chassis Interface`

Create a Folder there named **Audio Integration**. Then create these six **ModuleScripts** inside it, and paste in the matching file contents from this GitHub folder:

- `LFAEnginePreset.lua` → ModuleScript named `LFAEnginePreset`
- `EngineFiring.lua` → ModuleScript named `EngineFiring`
- `GearboxConfig.lua` → ModuleScript named `GearboxConfig`
- `EngineConfig.lua` → ModuleScript named `EngineConfig`
- `SoundSynthesis.lua` → ModuleScript named `SoundSynthesis`
- `AudioOutput.lua` → ModuleScript named `AudioOutput`

Also create one **LocalScript** in that same folder named `LFAAudio`, and paste in the contents of `LFAAudio.client.lua`. The `.client.lua` suffix is just the repository's filename convention; in Studio it must be a LocalScript.

Do not put the folder inside the car's Body or inside the A-Chassis Tune ModuleScript itself. It belongs under the **A-Chassis Interface** object, as shown above.

Keep the following original chassis scripts unchanged:
- `A-Chassis Tune`
- `Drive.2`
- `Initialize`
- `MiscWeld`

## What it connects

- `Body.Engine`: engine-bay firing texture, intake resonance and mechanical body sound
- `Body.Exhaust`: exhaust and afterfire sound bus
- Gearbox sound: deliberately disabled for this LFA revision; A-Chassis shifting and transmission physics remain unchanged

The adapter reads A-Chassis RPM, throttle, gear, clutch, torque, boost and velocity values. It does **not** run `EngineSimulation` or change the chassis physics. The first fixed sound profile is the existing **Lexus LFA (4.8 V10)** profile: naturally aspirated V10, 72-degree bank angle, even crank, 9,000 RPM sound redline and six-speed sequential gearbox. The LFA audio profile is independent from the checked-in generic A-Chassis tune; the vehicle's physics tune may still need a separate LFA-specific setup.

No audio UI is added. Existing `Sound` objects below the three named source parts are muted locally only after all procedural emitters start successfully, and their previous volumes are restored when the interface is removed.

## Important Roblox limitation

The current `AudioOutput` implementation uses `AudioStreamWriter`. Roblox documents this API as Studio-only and unavailable in Team Create. This integration is therefore for **local Roblox Studio testing**; it is not a working published-game/multiplayer audio solution with the current output backend. See the [AudioStreamWriter documentation](https://create.roblox.com/docs/reference/engine/classes/AudioStreamWriter).

The adapter uses **one synthesis instance** to calculate the engine and exhaust buses in a single pass, then sends them to two spatial writers. The engine mix keeps the previous intake and body sound, with a slightly stronger but still capped RPM-tracking band focused on the V10's third firing harmonic; that band gains a gentle 8% extra pitch rise in the top 40% of the rev range. A small blend of the same post-header exhaust pulse is also shared into the engine bus, helping both emitters carry a common rhythmic component so they sound more unified. This does not add a synthetic whine or change the master/output gains; the exhaust processor and exhaust bus remain unchanged. The writers use the Large buffer setting to reduce underruns (with a little extra buffering latency). Gearbox whine is disabled entirely for this revision, and the optional `Body.Transmission` part is only used to mute any old local gearbox Sounds.

## First test

1. Start a local Play test in Studio and sit in the LFA's driver seat.
2. Open **View > Output** and look for `[LFA Audio] Procedural LFA V10 engine and exhaust emitters are ready (gearbox audio disabled).`
3. If startup fails, check the first `[LFA Audio]` warning in Output. The adapter checks for the `Body.Engine` and `Body.Exhaust` BaseParts. `Body.Transmission` is optional.
4. Test idle, free revving, acceleration and moving away from the car to check the engine and exhaust source positions. Gearbox sound is intentionally silent in this revision.

This has not yet been executed in Roblox Studio. Test it locally before using or merging the integration.


## Live audio tuning panel

Two additional ModuleScripts are required in the same **Audio Integration** folder:

- `AudioTuningConfig`
- `AudioTuningUI`

Keep the updated `LFAAudio` LocalScript and `SoundSynthesis` ModuleScript in that folder too. The tuner is opened with **F7** or the **AUDIO TUNING** button in the top-right corner while the car's audio adapter is running.

### What can be tuned

- **Engine:** engine-bus volume, V10 scream amount, intake resonance, engine rawness, and RPM graphs for the engine scream/formant pitch and rawness.
- **Exhaust:** exhaust-bus volume, muffler amount, exhaust body, upper harmonics, and RPM graphs for exhaust pipe-resonance pitch, rawness and upper-band detail.
- **Routing:** the RPM curve for how much engine sound is sent to the rear exhaust emitter, its maximum feed level, engine/exhaust balance, and the shared exhaust-pulse blend.
- **General:** master level, output limiting and wind/road noise.

The graph's X-axis is actual RPM from 0 to the configured redline (9,000 RPM for the LFA preset). Drag each point vertically to change its value. Curve interpolation is smoothed between points. Slider and graph changes are applied to the live parameter table, so they take effect while the engine is running; restarting the audio processor is not required.

### Keeping your tuned values

The panel changes are local to the current Play session and are not automatically saved between Studio runs or replicated as a shared multiplayer setting. Click **PRINT CONFIG** to print the current Lua table in Studio's Output window. Replace the existing `AudioTuningConfig.Defaults = { ... }` block in `AudioTuningConfig.lua` with the printed block to use the same tuning on the next run.

The panel only changes procedural sound parameters. It does not modify A-Chassis physics, gear ratios, torque, handling or the car's tune module.


The engine's underlying firing rate always follows live A-Chassis RPM so it stays synchronized with the drivetrain. The engine pitch graph adjusts the RPM-tracked scream and intake formants; the exhaust pitch graph retunes the pipe resonances.