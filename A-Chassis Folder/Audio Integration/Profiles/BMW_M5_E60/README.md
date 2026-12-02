# BMW M5 E60 — S85B50 audio profile

This is a ready-to-copy per-car VehicleAudioConfig.lua profile for a BMW E60 M5 with the naturally aspirated S85B50 V10. It is an initial synthesis tune, not a recording or a claim of exact OEM acoustics.

## Verified engine data

BMW's S85 technical training material lists:
- V10, 90-degree bank angle
- 4,999 cc displacement
- 92.0 mm bore and 75.2 mm stroke
- 12.0:1 compression ratio
- 507 bhp / 373 kW at 7,750 rpm
- 520 Nm at 6,100 rpm
- 8,250 rpm cutoff
- Firing order: 1-6-5-10-2-7-3-8-4-9
- Naturally aspirated, individual throttle assemblies

Sources:
- BMW M, S85 technical data: https://www.bmw-m.com/en/topics/magazine-article-pool/bmw-m-engines.html
- BMW technical training manual, E60 M5 Complete Vehicle: https://bmwtechinfo.bmwgroup.com/tech_training_manual/ST505%20E60%20M5%20Complete%20Vehicle.pdf
- BMW S85 engine reference sheet: https://bmwtechinfo.bmwgroup.com/tech_training_manual/ST1202%20S63TU%20Engine.pdf

The S85 event timing is evenly spaced at 72 crank degrees for a four-stroke ten-cylinder engine. Current EngineFiring.lua generates an even 72-degree V10 cadence and alternates bank assignment. It does not accept a cylinder-number-specific firing-order table; the known BMW firing order is documented here but not injected as an editable array. This limitation does not change the even event spacing, but it means the synthesizer does not model individual cylinder identity.

## Verified transmission data

The common E60 M5 7-speed SMG III ratios used in this profile are:
3.985 / 2.652 / 1.806 / 1.392 / 1.159 / 1.000 / 0.833, final drive 3.615.

BMW's technical information lists the car's SMG 7-speed; the original brochure lists the gear ratios. The current Roblox audio runtime does not output a gearbox bus, so these ratios are profile metadata only and do not produce shift or transmission sounds.

Source:
- 2006 BMW M5 brochure technical data: https://bmwonlinebrochure.com/brochures/2006-bmw-m5/

## Profile assumptions to tune in Studio

These are sound-design starting values because they are not published as calibration values by BMW:
- Idle target: 750 rpm.
- Exhaust header / collector / tail / chamber / intake lengths.
- Valve transition threshold: 3,500 rpm. The profile simplifies the exhaust flap to an RPM switch; it does not reproduce the original ECU's full control strategy.
- Starter cranking RPM, motor speed mapping, click resonance and gain.
- Startup flare target and settle timing.
- Engine/exhaust gains and the seven RPM curves.
- Vehicle mass and path dimensions where not confirmed by the particular model. Most vehicle metadata fields do not affect the current audio DSP.

The profile uses peakTorque = 383 because 520 Nm is approximately 383 lb-ft. Confirm the units used by the target A-Chassis Values.Torque and tune. If the torque telemetry is in Nm, use peakTorque = 520 instead; the runtime does not perform unit conversion.

## Install

1. Copy the full Audio Integration folder into the BMW's Car > A-Chassis Tune > A-Chassis Interface location.
2. Replace that car's VehicleAudioConfig ModuleScript contents with the Lua profile from VehicleAudioConfig.lua in this folder.
3. Check routing.body, routing.driveSeat, routing.enginePart and routing.exhaustPart against the imported BMW model. Body, DriveSeat, Engine and Exhaust are defaults, not verified model names.
4. Keep features.gearbox = false; a separate gearbox audio bus is not implemented.
5. Test cold start, idle, steady revs, redline and overrun in a local Roblox Studio Play session. Adjust only this profile for car-specific tuning.

The current AudioStreamWriter output path is for local Studio tests only, not a published-game/multiplayer backend. No Roblox Studio audio runtime test has been performed for this profile yet.
