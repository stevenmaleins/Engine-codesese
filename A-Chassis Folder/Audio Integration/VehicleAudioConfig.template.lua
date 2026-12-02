-- VehicleAudioConfig.template.lua
-- REFERENCE TEMPLATE ONLY. Do not install this file alongside VehicleAudioConfig
-- as a second active config. Copy its contents into that car's VehicleAudioConfig.
--
-- This profile changes generated AUDIO only. It never writes A-Chassis physics values.
-- The definitive field/range/capability notes are in VEHICLE_AUDIO_CONFIG_AI_GUIDE.md.
--
-- Example starter profile below is a generic inline 4-cylinder starting point.
-- Replace the engine/vehicle/driveline values with researched values for the target car.

return {
	schemaVersion = 1,
	id = "replace_with_unique_lowercase_id",
	displayName = "Replace With Vehicle Name",

	-- ENGINE MODEL / ACOUSTIC GEOMETRY
	engine = {
		-- Required: 1..16. For layout="rotary", this is interpreted as rotor count.
		cylinders = 4,

		-- Supported: "inline", "v", "flat", "rotary".
		layout = "inline",

		-- Degrees between banks; most relevant to non-even V-style firing layouts.
		bankAngle = 0,

		-- Use "even" if exact crank/firing details are unknown.
		-- "cross" enables the alternate cross-plane candidate pattern.
		-- "shared" is supported by the generator for inline layouts.
		crank = "even",

		-- Optional. "crossover" changes collector assignment for non-inline layouts.
		-- headers = "crossover",

		idleRpm = 750,
		redline = 6500,
		peakTorque = 250, -- torque reference in the same unit used by the vehicle's tune

		-- Informational/model inputs:
		displacementCc = 2000, -- metadata; it does not automatically synthesize a cc-specific tone
		compressionRatio = 10.0, -- affects starter compression texture, not the main engine tone
		inertia = 0.10, -- passed through but not currently an audible DSP control

		-- Sound path lengths in metres. Tune by listening; these are acoustic approximations.
		headerLength = 0.45,
		collectorLength = 1.30,
		tailLength = 0.45,
		intakeLength = 0.30,
		chamber = 0.40,

		-- 0 = less muffling, 1 = more muffling. Also tuneable in tuning.defaults.
		muffler = 0.30,
		-- "open" = always open, "auto" = open at valveRpm and above.
		valve = "auto",
		valveRpm = 3500,
	},

	-- VEHICLE/MODEL METADATA.
	-- Only openAir has confirmed behaviour in the current sound path; the other values
	-- are carried through for compatibility and are not guaranteed audible controls.
	-- None of these changes the physical vehicle or A-Chassis physics.
	vehicle = {
		mass = 1400, -- currently metadata/pass-through, not an audible control
		wheelRadius = 0.32, -- currently metadata/pass-through, not an audible control
		grip = 1.0, -- currently metadata/pass-through, not an audible control
		drag = 0.32, -- currently metadata/pass-through, not an audible control
		downforce = 0.0, -- currently metadata/pass-through, not an audible control
		brakeG = 1.0, -- currently metadata/pass-through, not an audible control
		openAir = false, -- true reduces cabin treatment and selects open-air wind behaviour
	},

	-- DRIVELINE METADATA.
	-- The gear list must be a non-empty numeric array. Current audio runtime does not
	-- play a separate gearbox bus or drive real gear/shift audio from this section.
	driveline = {
		gears = { 3.60, 2.10, 1.40, 1.00, 0.80 },
		finalDrive = 3.90,

		-- Supported: "manual", "dct", "auto", "seq", "cvt", "direct".
		gearbox = "manual",
		shiftTime = 0.22,
		engageTime = 0.60,

		-- Procedural driveline parameters; no separate gearbox audio is currently output.
		driveline = {
			stiffness = 13,
			lash = 2.5,
			damping = 0.14,
		},
	},

	-- ENGINE/INDUCTION CHARACTER.
	-- Fields omitted from this section use shared defaults. Advanced sound options are
	-- documented in VEHICLE_AUDIO_CONFIG_AI_GUIDE.md. Do not invent new parameter names.
	sound = {
		-- "na", "turbo", or "supercharger".
		induction = "na",

		-- Turbo controls. Only have an audible effect when induction="turbo" and the
		-- car's A-Chassis tune supplies usable boost telemetry.
		boost = 0.8,
		whine = 0.0,
		whinePitch = 1.0,
		-- "none", "vent", or "flutter"; only used for turbo induction.
		bov = "vent",
		flRate = 14,
		flPitch = 650,
		flPitchEnd = 130,
		flDur = 1.2,
		flHiss = 0.6,
		flLevel = 0.5,

		-- Lift-off afterfire. Must also set features.afterfire = true.
		-- Start with zero and only increase if the target engine really has overrun pops.
		pops = 0,
		popBang = 0,
		popThump = 0,
		popWhump = 0.1,
		popSub = 4,
		popSpread = 10,
		popCrack = 1,
		popPitch = 1,
		popBright = 1,

		-- Combustion texture. These shape synthesis; they do not reproduce an OEM sound file.
		camOverlap = 0.0, -- 0..1
		idleRough = 0.45, -- synthesis clamps this to 0..3
		blowdownSharp = 0.10, -- 0..1 increases pulse attack under load
		engineExhaustMix = 0.30, -- 0..1 base engine/exhaust balance; mic is used if omitted
		wind = 1.0, -- multiplier applied to audio.wind
		mguk = 0, -- optional subtle ERS-style tone; leave 0 unless desired

		-- Optional supercharger controls. Only active in supercharger mode.
		-- Values are starting points, not universal physical measurements.
		superchargerAttack = 0.025,
		superchargerBumpGain = 0.0,
		superchargerDriveRatio = 2.8,
		superchargerGain = 0.16,
		superchargerGulp = 0.0,
		superchargerGulpRelease = 0.055,
		superchargerHarmonicGain = 0.0,
		superchargerLinearPitch = false,
		superchargerLoadExponent = 0.72,
		superchargerLoadFloor = 0.06,
		superchargerLobeOrder = 4,
		superchargerRelease = 0.085,
		superchargerRpmExponent = 1.8,
		superchargerThrottleDriven = false,
		superchargerTipInScale = 3.0,
		superchargerTipInThreshold = 0.025,
	},

	-- PROCEDURAL STARTER AND CRANK TEXTURE.
	-- Set enabled=false if the vehicle should not synthesize starter audio.
	-- A-Chassis Starting state stays authoritative while cranking. Timing/speed values
	-- here are sound-design controls, not guaranteed factory starter specifications.
	-- cylinders and compressionRatio are inherited from engine unless deliberately overridden.
	starter = {
		enabled = true,
		nominalCrankRpm = 180, -- fallback only when live RPM telemetry is too low
		minimumTelemetryRpm = 60,
		catchRpmThreshold = 450, -- runtime catch threshold after A-Chassis Starting clears
		minimumCrankRpm = 120,
		maximumCrankRpm = 280,
		engagementDelaySeconds = 0.25, -- silent delay before click/motor; 0 = immediate
		initialMotorRpm = 0,
		motorGearReduction = 12.0, -- audio pitch mapping; not a measured physical ratio
		minimumMotorRpm = 1500,
		maximumMotorRpm = 3500,
		gearMeshTeeth = 7,
		motorWhineGain = 0.16,
		gearMeshGain = 0.05,
		brushNoiseGain = 0.030,
		crankPulseGain = 0.18,
		compressionLoadDepth = 0.18,
		compressionPulseDecaySeconds = 0.030,
		engagementClickGain = 0.24,
		engagementImpactGain = 0.36,
		engagementClickDuration = 0.026,
		compressionSpeedDip = 0.08,
		engagementClickLowHz = 520,
		engagementClickHzA = 1050,
		engagementClickHzB = 1850,
		attackSeconds = 0.080,
		spinUpSeconds = 0.160,
		spinDownSeconds = 0.080,
		releaseSeconds = 0.100,
		catchReleaseSeconds = 0.015,
		outputGain = 0.90,
	},

	-- SOUND-ONLY CATCH / FLARE / RETURN TO IDLE. No physics RPM is changed.
	startup = {
		enabled = true,
		-- Prefer a specific flareTargetRpm; if omitted, idleRpm * flareRpmMultiplier is used.
		flareTargetRpm = 1350,
		flareRpmMultiplier = 1.7,
		flareAttackSeconds = 0.55,
		flareHoldSeconds = 0.45,
		flareDecaySeconds = 2.5,
		flareBodyBoost = 1.30,
		flareIntakeGain = 1.15,
		flareEngineGain = 1.05,
		flareExhaustGain = 1.00,
		flarePresenceScale = 0.75,
		flareScreamScale = 0.15,
		flareTickScale = 0.25,
		flareExhaustDetailScale = 0.45,
		flareExhaustRawnessScale = 0.60,
	},

	-- FEATURE SWITCHES.
	features = {
		engine = true,
		exhaust = true,
		gearbox = false, -- MUST remain false: a separate gearbox output bus is not wired
		afterfire = false, -- true is required for pops to be audible
	},

	-- NAMES IN THE TARGET CAR MODEL.
	-- enginePart and exhaustPart are searched recursively under the configured body.
	-- transmissionPart is only used when muting legacy Sounds; no new gearbox bus exists.
	routing = {
		body = "Body",
		driveSeat = "DriveSeat",
		enginePart = "Engine",
		exhaustPart = "Exhaust",
		transmissionPart = "Transmission",
		muteLegacySounds = true,
	},

	-- BASE MIX / ENVIRONMENT.
	audio = {
		mic = 0.30,
		body = 2.50,
		room = 0.20,
		cabin = 0.0,
		wind = 0.50,
		master = 1.0,
		clip = 0.15,
		-- tractionControl = true, -- accepted/pass-through but not read by current synthesis
		tunnel = false,
	},

	-- STORED MIXER DEFAULTS AND NORMALIZED-RPM CURVES.
	-- tuning.defaults overrides same-named values in sound/audio after profile building.
	-- Only use the named defaults and curves below; arbitrary keys are not guaranteed.
	tuning = {
		uiEnabled = true, -- false disables only the optional tuner, not audio
		defaults = {
			engineBusOutputGain = 1.00,
			exhaustBusOutputGain = 1.00,
			rearEngineFeedGain = 0.50,
			master = 1.00,
			engineExhaustSync = 0.08,
			engineRawness = 1.00,
			exhaustRaw = 0.00,
			exhaustDetail = 1.00,
			engineScream = 0.10,
			intakeResonance = 0.50,
			body = 2.50,
			muffler = 0.30,
			chamberGain = 1.00,
			clip = 0.15,
		},
		curves = {
			-- x = normalized RPM fraction from 0.0 (idle/low RPM) to 1.0 (redline).
			-- Keep points sorted by ascending x. y is a multiplier; use several
			-- intermediate points for smooth changes, not sudden single-point jumps.
			enginePitchCurve = {
				{x = 0.00, y = 1.00},
				{x = 0.30, y = 1.00},
				{x = 0.60, y = 1.00},
				{x = 0.80, y = 1.08},
				{x = 1.00, y = 1.20},
			},
			exhaustPitchCurve = {
				{x = 0.00, y = 1.00},
				{x = 0.30, y = 1.00},
				{x = 0.60, y = 1.00},
				{x = 0.80, y = 1.08},
				{x = 1.00, y = 1.20},
			},
			engineLevelCurve = {
				{x = 0.00, y = 1.00},
				{x = 0.30, y = 1.00},
				{x = 0.60, y = 1.00},
				{x = 0.80, y = 1.00},
				{x = 1.00, y = 1.00},
			},
			exhaustLevelCurve = {
				{x = 0.00, y = 1.00},
				{x = 0.30, y = 1.00},
				{x = 0.60, y = 1.00},
				{x = 0.80, y = 1.00},
				{x = 1.00, y = 1.00},
			},
			rearEngineFeedCurve = {
				{x = 0.00, y = 0.00},
				{x = 0.30, y = 0.05},
				{x = 0.50, y = 0.25},
				{x = 0.70, y = 0.60},
				{x = 0.85, y = 0.85},
				{x = 1.00, y = 1.00},
			},
			engineScreamCurve = {
				{x = 0.00, y = 1.00},
				{x = 0.25, y = 1.00},
				{x = 0.50, y = 1.00},
				{x = 0.75, y = 1.00},
				{x = 1.00, y = 1.00},
			},
			exhaustDetailCurve = {
				{x = 0.00, y = 1.00},
				{x = 0.30, y = 1.00},
				{x = 0.60, y = 1.00},
				{x = 0.80, y = 1.00},
				{x = 1.00, y = 1.00},
			},
		},
	},
}
