# VehicleAudioConfig — AI authoring guide

This document is the contract for changing one vehicle's profile. Read it together with VehicleAudioConfig.template.lua. It describes the settings accepted by the current shared modules and calls out controls that are not implemented or are not connected to audible output.

## Task instruction for another AI

You may edit only the target vehicle's VehicleAudioConfig ModuleScript unless the user explicitly authorizes a code change. First inspect the current installed Audio Integration folder and use this guide. Find vehicle specifications from trustworthy sources where possible. Do not invent OEM firing order, starter measurements, crank geometry, induction type, or exhaust dimensions. Mark assumptions clearly and use conservative settings where a spec is unknown.

Never edit A-Chassis Tune, Drive.2, Initialize, MiscWeld, or the A-Chassis physics scripts just to change audio. Do not add vehicle-name checks to VehicleAudioRuntime or SoundSynthesis. Each car should have a copied, self-contained Audio Integration folder; the profile is per-car and the processing modules are generic.

Do not add settings not listed in this guide and assume they work. Do not turn on gearbox audio: the current runtime emits only engine and exhaust buses. Do not claim sound was tested in Roblox Studio unless it was actually tested there.

## Quick rule

**Normally edit VehicleAudioConfig only.** Its sections are:
- engine: engine event geometry, RPM limits, torque reference, and acoustic path lengths.
- vehicle: values used only by the procedural model, not physics.
- driveline: ratios and metadata; not an active audio gearbox in the current runtime.
- sound: induction, combustion texture and optional pops.
- starter: procedural starter whir, click, compression-load texture, and timing.
- startup: sound-only catch/flare/settle.
- features: engine/exhaust/afterfire switches; gearbox stays false.
- routing: exact model-part names.
- audio: base mix and environment.
- tuning.defaults and tuning.curves: supported mixer controls and seven supported RPM curves.

## Fields and supported values

### Top level
| Field | Type / allowed values | Meaning |
|---|---|---|
| schemaVersion | number; currently 1 | Profile schema marker. Keep at 1 unless shared code is deliberately upgraded. |
| id | unique string | Used to identify the profile and name audio emitters. Use lowercase letters/numbers/underscores. |
| displayName | string | Human-readable vehicle label in logs/UI. |

### engine
| Field | Type / suggested range | Effect / limits |
|---|---|---|
| cylinders | integer 1..16 | Required. Drives the generated firing-event count. For layout="rotary", it is treated as rotor count by the event generator, not conventional piston-cylinder count. |
| layout | "inline", "v", "flat", "rotary" | Selects firing-event geometry. Values other than "inline"/"rotary" are treated as banked layouts by the generator; use the named values only. |
| bankAngle | degrees | Bank offset for non-even banked firing configurations. It does not change the even-fire schedule. |
| crank | "even", "cross", "shared" | "even" gives evenly spaced events. "cross" selects the alternate cross-plane candidate pattern. "shared" is supported by the generator's inline case. For an unknown pattern, prefer "even" and disclose the assumption. |
| headers | omit or "crossover" | "crossover" assigns alternating collector paths for non-inline layouts. Other values have no special handling. |
| idleRpm | positive number | Idle RPM reference and baseline for the startup flare calculation. Use the actual target engine idle. |
| redline | positive number | Normalized curve endpoint and RPM reference for synthesis. Use the intended redline. |
| peakTorque | positive number | Used by runtime to normalize load from A-Chassis torque. Use a value and units consistent with the car's tune; do not pretend unit conversion occurs automatically. |
| displacementCc | number | Reference/metadata only. It does not automatically give the engine a displacement-specific tone. |
| compressionRatio | number | Passed to the starter compression texture. It does not change main combustion tone. |
| inertia | number | Passed into the parameter table but not currently used as an audible control. Do not tune it expecting a sound change. |
| headerLength, collectorLength, tailLength | positive numbers, approximate metres | Change acoustic delay lengths. These are sound-design approximations; tune by listening. |
| intakeLength | positive number, approximate metres | Changes the intake delay/resonance length. |
| chamber | positive number, approximate metres | Chamber reflection length. |
| muffler | 0..1 | Main muffling amount. Higher values produce a more muffled pipe path. Also exposed in tuning.defaults and wins over this value when that default is present. |
| valve | "open" or "auto" | "open" keeps the exhaust valve open. "auto" switches at valveRpm. |
| valveRpm | positive number | RPM threshold when valve="auto". |

Known profile fields such as launchRpm, limiter, limCut, vtec, twoStep and valveCold may appear in older presets, but the current synthesis path does not implement them as reliable audible controls. Do not add or tune these expecting an effect without a separate code change.

### vehicle
| Field | Type | Effect / limits |
|---|---|---|
| mass | number | Copied into the parameter table but not currently an audible DSP control; does not change physical mass. |
| wheelRadius | positive number | Carried through for compatibility; no guaranteed audible effect in the current synthesizer and no wheel-physics change. |
| grip | number | Carried through but not currently an audible DSP control; does not change A-Chassis grip. |
| drag | number | Carried through but not currently an audible DSP control; does not change physical drag. |
| downforce | number | Carried through but not currently an audible DSP control. |
| brakeG | number | Carried through but not currently an audible DSP control. |
| openAir | boolean | Active in the current sound model: selects open-air behavior and suppresses cabin mix. |

### driveline
- gears: required non-empty array of numeric gear ratios, usually listed from 1st gear to top gear.
- finalDrive: number.
- gearbox: one of "manual", "dct", "auto", "seq", "cvt", "direct".
- shiftTime and engageTime: seconds; used to form shift metadata.
- driveline.stiffness, driveline.lash, driveline.damping: numeric parameters passed through the gearbox config.

Important: the current runtime fixes gear=0, shifting=false and transmissionSoundEnabled=false, and only creates engine/exhaust emitters. These driveline fields do not make real A-Chassis transmission audio appear and do not alter the A-Chassis transmission physics. A separate gearbox spatial bus is not implemented. Keep features.gearbox=false.

### sound
Only use the listed names. Many settings affect only their matching induction mode.

**General/combustion**
- induction: "na", "turbo" or "supercharger". Use the real induction type.
- engineExhaustMix: optional 0..1 base engine/exhaust balance. If omitted, the synthesizer uses mic as the fallback. The output levels and rear send are separately controlled by tuning.defaults.
- wind: multiplier applied to audio.wind.
- idleRough: 0..3 synthesis range. Higher values add idle instability/roughness; use low values for a smooth idle.
- camOverlap: 0..1; increases overlap-related pulse character. It is not a literal measured cam-angle input.
- blowdownSharp: 0..1; increases loaded pulse attack/edge.
- mguk: optional small ERS-style tonal contribution. It does not automatically create a hybrid powertrain or reconstruct its complete energy-recovery sound.

**Turbo induction** (active only when induction="turbo")
- boost: reference scale for compressor/BOV response; actual boost activity depends on normalized live A-Chassis boost telemetry and its tune settings.
- whine: turbo whistle amount.
- whinePitch: multiplier for whine pitch.
- bov: "none", "vent", or "flutter".
- flRate: flow-model rate for flutter/BOV dynamics; not the literal pitch of each flutter pulse.
- flPitch, flPitchEnd: BOV pitch endpoints used by the oscillator.
- flDur: BOV event duration.
- flHiss: hiss amount.
- flLevel: BOV voice level.

For usable turbo output, the vehicle's A-Chassis Tune must provide meaningful turbocharger count/boost settings and telemetry. This profile does not modify that tune or invent live boost. If the vehicle has no turbo, use induction="na" and keep whine at 0.

**Supercharger induction** (active only when induction="supercharger")
- superchargerAttack, superchargerRelease: load-envelope time constants in seconds.
- superchargerDriveRatio: sound-model ratio between crank RPM and rotor speed.
- superchargerLobeOrder: modeled lobe/rotor tonal order.
- superchargerGain: overall modeled supercharger tone multiplier.
- superchargerBumpGain: extra low rotor/belt bump.
- superchargerGulp: intake-gulp/noise amount.
- superchargerGulpRelease: gulp decay time in seconds.
- superchargerHarmonicGain: extra upper harmonics.
- superchargerLinearPitch: boolean; true selects a more direct RPM-to-pitch contour.
- superchargerLoadExponent, superchargerLoadFloor: load response curve parameters.
- superchargerRpmExponent: RPM response exponent.
- superchargerThrottleDriven: boolean; if true, drive load from throttle rather than general load.
- superchargerTipInScale, superchargerTipInThreshold: throttle-tip-in gulp/bump sensitivity.

These are synthesis controls, not guaranteed physical rotor or belt specifications. Defaults are appropriate for some generic sound shapes but should be tuned for the specific induction hardware.

**Optional lift-off pops**
- pops, popBang: 0..1; combine to determine the chance/strength of a pop event.
- popThump: low-frequency thump multiplier.
- popWhump: low thump-envelope contribution.
- popSub: sub-event count/complexity input (internally limited).
- popSpread: spread between pop sub-events, in milliseconds.
- popCrack: sharpness of the transient.
- popPitch: transient time/pitch scaling input.
- popBright: hiss/brightness multiplier.

Pops require BOTH features.afterfire=true and nonzero pops or popBang. Do not enable pops for an engine/reference that should not have overrun bangs.

### starter
All starter values are sound-design controls; they are not published or guaranteed OEM measurements.
- enabled: boolean.
- nominalCrankRpm: fallback when telemetry stays below minimumTelemetryRpm.
- minimumTelemetryRpm: below this reported RPM the nominal fallback is used.
- catchRpmThreshold: runtime threshold for confirming catch after the explicit Starting flag clears.
- minimumCrankRpm, maximumCrankRpm: clamp for reported/fallback cranking RPM.
- engagementDelaySeconds: silence before the one-shot click and motor; 0 is immediate.
- initialMotorRpm: initial sound-model rotor speed.
- motorGearReduction: sound-model rotor-speed mapping, not a physical starter ratio.
- minimumMotorRpm, maximumMotorRpm: clamp for modeled motor speed.
- gearMeshTeeth: harmonic order used for the gear-mesh tone.
- motorWhineGain, gearMeshGain, brushNoiseGain, crankPulseGain: separate texture gains.
- compressionLoadDepth: amount the motor dips under compression load.
- compressionPulseDecaySeconds: compression-load envelope decay in seconds.
- engagementClickGain: tonal click gain.
- engagementImpactGain: broadband impact/noise gain.
- engagementClickDuration: click decay duration in seconds.
- compressionSpeedDip: amount the motor speed dips under compression pulses.
- engagementClickLowHz, engagementClickHzA, engagementClickHzB: click resonance frequencies.
- attackSeconds, spinUpSeconds, spinDownSeconds, releaseSeconds, catchReleaseSeconds: envelope/ramp times in seconds.
- outputGain: final starter layer gain.
- starter.cylinders and starter.compressionRatio are normally inherited from engine.cylinders and engine.compressionRatio. Only override if intentionally necessary.

The starter click and motor are generated only while A-Chassis signals Starting/starter state. An excessive delay may mean the user hears silence before the clack by design. If cranking ends prematurely, inspect the A-Chassis Starting signal and catchRpmThreshold before changing DSP code.

### startup
This section is an audio-only sequence and never writes to real A-Chassis RPM.
- enabled: boolean.
- flareTargetRpm: absolute synthesized sound RPM at the flare peak. Keep it at or above the target idle.
- flareRpmMultiplier: fallback multiplier against idleRpm if flareTargetRpm is omitted.
- flareAttackSeconds: time from catch to flare peak.
- flareHoldSeconds: time at peak.
- flareDecaySeconds: settling interval after the hold; the blend reaches zero at the end of this interval.
- flareBodyBoost: low/mid body lift; internally limited to 1..1.8.
- flareIntakeGain: intake gain during the flare; internally limited to 0..2.
- flareEngineGain, flareExhaustGain: flare bus gain multipliers; internally limited to 0.5..1.5.
- flarePresenceScale, flareScreamScale, flareTickScale, flareExhaustDetailScale, flareExhaustRawnessScale: reduce or preserve sharper high-frequency layers during startup. Values are scale factors; 0 suppresses that component during flare, 1 preserves it.
The real RPM wins if it is already above the sound target. The sequence triggers only after a start/crank edge is observed; it does not replay when the adapter attaches to an already-running vehicle.

### features
- engine: boolean; false silences the engine bus.
- exhaust: boolean; false silences the exhaust bus.
- afterfire: boolean; must be true for configured pops to remain enabled.
- gearbox: leave false. Setting true only warns that no gearbox bus is wired; it does not create one.

### routing
- body: exact name of the car's body container.
- driveSeat: exact name of the drive seat part.
- enginePart: part/descendant name searched under body; required as an emitter location.
- exhaustPart: part/descendant name searched under body; required as an emitter location.
- transmissionPart: optional part/descendant name used only when muting legacy sounds on that part.
- muteLegacySounds: boolean; when true the runtime mutes legacy Sound instances under the engine/exhaust/transmission parts after procedural outputs start, then restores their original volumes during cleanup.
Names must match the installed model. These strings do not create parts or move emitters.

### audio
- mic: base engine/exhaust balance fallback and environment input.
- body: engine-body resonance control. If tuning.defaults.body is present, that value overrides audio.body.
- room: room/early reflection amount.
- cabin: cabin filtering amount; vehicle.openAir=true forces cabin behavior toward open-air.
- wind: base wind level, multiplied by sound.wind.
- master: overall master gain; tuning.defaults.master overrides this if supplied.
- clip: limiter/soft-clipping amount; tuning.defaults.clip overrides this if supplied.
- tractionControl: passed through into the parameter table but not currently read by SoundSynthesis; do not expect an audible change. It never alters A-Chassis traction-control physics.
- tunnel: boolean for additional tunnel reflections.
These audio settings affect generated sound only.

### tuning.defaults — the only supported persistent mixer keys
All gains are multiplicative or additive model parameters as described by their names. Values below are the same ranges offered by the live tuner; staying within them is recommended.
| Key | Tuner range | What it controls |
|---|---:|---|
| engineBusOutputGain | 0..2 | Engine-bay emitter level |
| exhaustBusOutputGain | 0..2 | Original exhaust emitter level |
| rearEngineFeedGain | 0..1.25 | Engine sound sent to rear exhaust emitter |
| master | 0..1.5 | Overall output level |
| engineExhaustSync | 0..0.25 | Synchronized exhaust-pulse content in engine bay |
| engineRawness | 0..2 | Header texture/presence/edge |
| exhaustRaw | 0..2 | Exhaust pulse attack and edge |
| exhaustDetail | 0..2 | Upper harmonics from the actual exhaust pulse |
| engineScream | 0..0.35 | RPM-following engine firing harmonic |
| intakeResonance | 0..1.5 | Moving intake resonance amount |
| body | 0..5 | Low/mid engine-bay resonance |
| muffler | 0..1 | Exhaust muffling |
| chamberGain | 0..2 | Exhaust chamber reflection |
| clip | 0..1 | Output envelope limiting/soft clipping |

Do not add arbitrary keys to tuning.defaults. Current code copies any keys, but only known synthesis/tuner parameters are guaranteed to do something. If a key appears both in sound/audio and tuning.defaults, tuning.defaults is applied later and wins.

### tuning.curves — exactly seven supported keys
Each curve is an array of points: {x = normalizedRPM, y = multiplier}. Keep x values sorted ascending, normally between 0.0 and 1.0; include a point at or near both 0 and 1. Each curve is evaluated at the RPM fraction relative to redline. Use several gentle points for a natural change instead of a sharp jump.

| Key | Effect | Suggested/ UI y range |
|---|---|---:|
| enginePitchCurve | Pitch multiplier for engine scream/intake formant | 0.70..1.60 |
| exhaustPitchCurve | Retunes exhaust collector/chamber/tail delays | 0.70..1.60 |
| engineLevelCurve | Engine-bay level vs RPM, before rear send | 0..2 |
| exhaustLevelCurve | Original exhaust-bus level vs RPM | 0..2 |
| rearEngineFeedCurve | How much engine voice is heard at rear exhaust emitter vs RPM | 0..1.25 |
| engineScreamCurve | Shapes engine scream level vs RPM | 0..2 |
| exhaustDetailCurve | Shapes upper exhaust harmonic level vs RPM | 0..2 |

The x-axis is normalized RPM, not absolute RPM: x=0.5 is about halfway to redline. The live tuner edits the Play-session parameter table only. Use its Export output and paste values back into this profile to persist them.

## Not supported / do not promise
- No dedicated gearbox/transmission audio bus. features.gearbox cannot enable it; gear whine values in older/default sound vocabularies will not become audible with the current runtime.
- No automatic physics tune updates. None of these fields modify A-Chassis Tune, gears, torque curves, mass, grip, or vehicle physics.
- No OEM recording playback and no guaranteed physically exact sound. This synthesizer models a procedural engine family; displacementCc, compressionRatio, bankAngle and crank style are not enough to reconstruct exact factory timbre.
- No guarantee that old/legacy fields work. Do not expect launchRpm, limiter, limCut, vtec, twoStep, valveCold, popRate, popTone or lag to change the current sound. Several were kept for compatibility with the earlier parameter vocabulary but are not consumed as reliable controls.
- No automatic write-back from the live tuner to the config. Export is manual.
- Current AudioOutput uses AudioStreamWriter, documented by this project as local-Studio testing only; it is not a published-game/multiplayer output backend.

## Checklist before returning a config
1. Keep schemaVersion=1 and a unique id/displayName.
2. Keep engine.cylinders between 1 and 16 and give driveline.gears a non-empty numeric array.
3. Use supported enum values only (layout, crank, gearbox, induction, bov, valve).
4. Set starter.cylinders/compressionRatio only when intentionally overriding the engine values.
5. Match routing names to actual parts in the target car.
6. Do not set features.gearbox=true.
7. For pops, require features.afterfire=true and intentional nonzero pop values.
8. Keep tuning.defaults to the 14 listed keys and tuning.curves to the seven listed curves.
9. Preserve every shared module and A-Chassis core script unless code changes were explicitly requested.
10. State clearly which specs are verified vs assumed and test the result in local Roblox Studio before claiming the sound is correct.
