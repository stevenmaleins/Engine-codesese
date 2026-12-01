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
- `LFATuningUI.lua` → ModuleScript named `LFATuningUI`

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

The **LFA Live Audio Tuner** opens when the adapter starts; press **F7** to hide/show it. It edits the active synthesis parameters immediately, without restarting the audio writers.

### Live tuner controls

- **RPM curves:** draggable vertical points for engine scream/intake pitch, exhaust pipe pitch, engine-to-rear-exhaust blend, V10 scream amount, and exhaust upper detail. RPM positions are fixed; move points up/down to shape the response.
- **Mix / routing:** independent engine and exhaust output levels, engine-to-rear send amount, master level, and engine/exhaust pulse sync.
- **Tone / rawness:** engine bite, exhaust edge, scream strength, intake resonance, exhaust upper detail, engine body, muffler amount, chamber resonance, and limiter.
- **Presets / export:** reset to the LFA baseline, try two starting profiles, or print the current parameter assignments and RPM curves to Studio Output.

Tuner changes are local to the current Studio play session. Use **EXPORT** and copy the printed assignments into your local `LFAAudio.client.lua` after the `BuildWorkletParams()` call to keep them after restarting. Existing legacy `Sound` objects below the engine, exhaust and transmission parts are muted locally only after the procedural emitters start successfully, and their previous volumes are restored when the interface is removed.

## Important Roblox limitation

The current `AudioOutput` implementation uses `AudioStreamWriter`. Roblox documents this API as Studio-only and unavailable in Team Create. This integration is therefore for **local Roblox Studio testing**; it is not a working published-game/multiplayer audio solution with the current output backend. See the [AudioStreamWriter documentation](https://create.roblox.com/docs/reference/engine/classes/AudioStreamWriter).

The adapter uses **one synthesis instance** to calculate the engine and exhaust buses in a single pass, then sends them to two spatial writers. The engine mix keeps the previous intake and body sound, with a slightly stronger but still capped RPM-tracking band focused on the V10's third firing harmonic; that band gains a gentle 8% extra pitch rise in the top 40% of the rev range. A small blend of the same post-header exhaust pulse is also shared into the engine bus, helping both emitters carry a common rhythmic component so they sound more unified. This does not add a synthetic whine or change the master/output gains; the exhaust processor and exhaust bus remain unchanged. The writers use the Large buffer setting to reduce underruns (with a little extra buffering latency). Gearbox whine is disabled entirely for this revision, and the optional `Body.Transmission` part is only used to mute any old local gearbox Sounds.

## First test

1. Start a local Play test in Studio and sit in the LFA's driver seat.
2. Open **View > Output** and look for `[LFA Audio] Procedural LFA V10 engine and exhaust emitters are ready (gearbox audio disabled).`
3. If startup fails, check the first `[LFA Audio]` warning in Output. The adapter checks for the `Body.Engine` and `Body.Exhaust` BaseParts. `Body.Transmission` is optional.
4. Use the RPM CURVES page to tune the engine and exhaust pitch separately. Drag the high-RPM points upward for more pitch rise, or lower them for a flatter sound.
5. Use MIX / ROUTING to set how much of the engine voice is heard from behind the car. The ENGINE TO REAR graph controls when that blend rises with RPM; the slider controls its overall maximum.
6. Test idle, free revving, acceleration and moving away from the car. Gearbox sound is intentionally silent in this revision.

This has not yet been executed in Roblox Studio. Test it locally before using or merging the integration.
