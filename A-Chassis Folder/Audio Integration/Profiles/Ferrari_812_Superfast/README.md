# Ferrari 812 Superfast — F140 GA audio profile

This is a copyable, per-car VehicleAudioConfig.lua profile for a Ferrari 812 Superfast. It is an initial procedural sound tune, not an OEM recording or a claim that the generated sound exactly matches a real car.

## Verified specifications

Ferrari's own 812 Superfast technical release identifies a 65-degree V12, 6,496 cc displacement, 800 cv / 588 kW at 8,500 rpm, and 718 Nm at 7,000 rpm. The owner's manual lists engine type F140 GA, 12 cylinders, 13.64:1 ±0.8 compression as extracted in the online text, and an 8,900 rpm limiter. Ferrari's 812 GTS official technical sheet lists the same 6,496 cc / 65-degree engine family with 13.6:1 compression and 8,900 rpm engine speed; the profile uses 13.6:1.

- Ferrari 812 Superfast official media release and technical data: https://www.ferrari.com/content/dam/ferrari-fcom/old/pdf/cs_ferrari_812_superfast_gbr.pdf
- Ferrari 812 GTS official technical data (compression ratio reference for the same engine family): https://www.ferrari.com/content/dam/ferrari-fcom/old/pdf/pr_ferrari_812_gts_gbr.pdf
- 812 Superfast owner's manual transcription (engine and ratios, pp. 28-29): https://www.scribd.com/document/654697164/812-Superfast-1

The manual gives the following 7-speed dual-clutch gearbox ratios:
3.334 / 2.285 / 1.728 / 1.369 / 1.115 / 0.904 / 0.703, differential ratio 4.375.

## Important implementation limits

- EngineFiring.lua creates an evenly spaced 12-cylinder four-stroke cadence (60 crank degrees between events) and alternates bank assignment. It does not accept a cylinder-number-specific Ferrari firing order, so this profile uses crank = even instead of pretending to model an exact cylinder sequence.
- The current audio runtime has only engine and exhaust output buses. The DCT ratios are profile metadata, but they will not create shift or gearbox sounds. Keep features.gearbox = false.
- peakTorque = 529 converts 718 Nm to approximately 529 lb-ft, assuming the target A-Chassis torque telemetry is in lb-ft. If the car's Values.Torque is in Nm, change this to 718; the adapter does not automatically convert units.
- routing uses default names and must be checked against the actual Roblox Ferrari model. Body, DriveSeat, Engine and Exhaust are not guaranteed names in a third-party model.
- The startup RPM flare, cranking estimate, starter pitch, acoustic path lengths, valve switch threshold, gains and RPM curves are sound-design starting values, not factory calibrations.
- vehicle.mass is set to the stated kerb weight of approximately 1,630 kg; the vehicle section does not alter Roblox/A-Chassis physics.

## Install

1. Copy the full Audio Integration folder into the Ferrari car's Car > A-Chassis Tune > A-Chassis Interface location.
2. Replace that car's VehicleAudioConfig ModuleScript with the contents of Profiles/Ferrari_812_Superfast/VehicleAudioConfig.lua.
3. Check routing.body, routing.driveSeat, routing.enginePart, and routing.exhaustPart against the imported model.
4. Test cold start, idle, rev sweep to 8,900 RPM, lift-off, and exterior/engine-bay balance in local Roblox Studio. Use the profile's tuning.defaults and tuning.curves for sound changes rather than editing shared DSP modules.
5. The current AudioStreamWriter backend is for local Studio testing only, not a published-game/multiplayer output backend.

No Roblox Studio runtime audio test has been performed for this profile.
