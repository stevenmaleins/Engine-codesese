-- VehicleAudioConfig.lua
-- Per-vehicle profile. Copy the full Audio Integration folder into another car,
-- then customize this file only. The shared runtime/synthesizer reads this profile.
--
-- Current baseline: Lexus LFA 4.8L naturally aspirated V10.
-- Keep tuning defaults and curves here so disabling the optional tuner does not
-- change the sound produced by the synthesizer.

return {
	schemaVersion = 1,
	id = "lexus_lfa",
	displayName = "Lexus LFA",

	-- Engine geometry / acoustic lengths.
	engine = {
		cylinders = 10,
		layout = "v",
		bankAngle = 72,
		crank = "even",
		idleRpm = 800,
		redline = 9000,
		peakTorque = 480,
		inertia = 0.1,
		displacementCc = 4805,
		compressionRatio = 12.0,
		headerLength = 0.65,
		collectorLength = 1.8,
		tailLength = 0.35,
		muffler = 0.3,
		chamber = 0.4,
		intakeLength = 0.25,
		limiter = "hold",
		valve = "auto",
		valveRpm = 3000,
		valveCold = 0,
		launchRpm = 4000,
	},

	-- Vehicle values used only by the procedural model, not A-Chassis physics.
	vehicle = {
		mass = 1560,
		wheelRadius = 0.335,
		grip = 1.2,
		drag = 0.37,
		downforce = 0.15,
		brakeG = 1.15,
		openAir = false,
	},

	driveline = {
		gears = { 3.231, 2.188, 1.609, 1.233, 0.97, 0.795 },
		finalDrive = 4.302,
		gearbox = "seq",
	},

	-- Sound character parameters passed into the shared engine model.
	-- Other vehicle profiles can use turbo/whine/pop options from EngineConfig.DefaultSound.
	sound = {
		pops = 0,
		popThump = 0,
		popBang = 0,
		popWhump = 0,
		camOverlap = 0.05,
		idleRough = 0.30,
		chamberGain = 1,
		intakeResonance = 0.95,
		engineScream = 0.16,
		engineExhaustSync = 0.08,
		wind = 0.9,
		gearWhine = 0,
		induction = "na",
	},

	-- Procedural electric starter. Values here are sound-design settings, not
	-- published Lexus starter-motor measurements. A short silent delay is followed
	-- by the metallic solenoid click and a lower-pitched, slower whir.
	starter = {
		enabled = true,
		nominalCrankRpm = 195,
		minimumTelemetryRpm = 60,
		catchRpmThreshold = 440,
		minimumCrankRpm = 135,
		maximumCrankRpm = 255,
		-- Slower, lower-pitched procedural rotor; values are sound-design controls,
		-- not measured OEM starter or gear dimensions.
		engagementDelaySeconds = 0.95,
		motorGearReduction = 10.5,
		minimumMotorRpm = 1500,
		maximumMotorRpm = 3200,
		gearMeshTeeth = 7,
		motorWhineGain = 0.16,
		gearMeshGain = 0.05,
		brushNoiseGain = 0.030,
		crankPulseGain = 0.18,
		compressionLoadDepth = 0.23,
		compressionPulseDecaySeconds = 0.042,
		engagementClickGain = 0.24,
		engagementImpactGain = 0.36,
		engagementClickDuration = 0.026,
		compressionSpeedDip = 0.11,
		engagementClickLowHz = 520,
		engagementClickHzA = 1050,
		engagementClickHzB = 1850,
		attackSeconds = 0.080,
		spinUpSeconds = 0.160,
		spinDownSeconds = 0.080,
		releaseSeconds = 0.100,
		catchReleaseSeconds = 0.004,
		outputGain = 0.90,
	},

	-- Sound-only crank-to-idle sequence. It never changes A-Chassis engine RPM.
	-- The flare is a restrained V10 startup rise, then an exponential settle to idle.
	startup = {
		enabled = true,
		flareTargetRpm = 1450,
		flareAttackSeconds = 0.65,
		flareHoldSeconds = 0.70,
		flareDecaySeconds = 3.0,
		flareBodyBoost = 1.35,
		flareIntakeGain = 1.18,
		flareEngineGain = 1.06,
		flareExhaustGain = 1.02,
		flarePresenceScale = 0.72,
		flareScreamScale = 0.12,
		flareTickScale = 0.25,
		flareExhaustDetailScale = 0.42,
		flareExhaustRawnessScale = 0.55,
	},

	features = {
		engine = true,
		exhaust = true,
		-- A separate gearbox spatial output is not wired into the current two-bus backend yet.
		gearbox = false,
		afterfire = false,
	},

	-- These names are resolved inside this particular car model.
	routing = {
		body = "Body",
		driveSeat = "DriveSeat",
		enginePart = "Engine",
		exhaustPart = "Exhaust",
		transmissionPart = "Transmission",
		muteLegacySounds = true,
	},

	-- Base audio settings; these do not change the vehicle's physics tune.
	audio = {
		mic = 0.22,
		body = 2.5,
		room = 0.08,
		cabin = 0,
		wind = 0,
		master = 0.95,
		clip = 0.15,
		tractionControl = true,
	},

	-- Runtime values are initialized from here, even when the tuner script is disabled.
	-- Press Export in the optional tuner to produce replacement defaults/curves.
	tuning = {
		uiEnabled = true,
		defaults = {
			engineBusOutputGain = 1.45,
			exhaustBusOutputGain = 0.92,
			rearEngineFeedGain = 0.80,
			master = 0.95,
			engineExhaustSync = 0.08,
			engineRawness = 1.00,
			exhaustRaw = 0.00,
			exhaustDetail = 1.00,
			engineScream = 0.16,
			intakeResonance = 0.95,
			body = 2.50,
			muffler = 0.30,
			chamberGain = 1.00,
			clip = 0.15,
		},
		curves = {
			enginePitchCurve = {
				{x = 0.00, y = 1.00},
				{x = 0.30, y = 1.00},
				{x = 0.60, y = 1.00},
				{x = 0.80, y = 1.125},
				{x = 0.90, y = 1.211},
				{x = 1.00, y = 1.25},
			},
			exhaustPitchCurve = {
				{x = 0.00, y = 1.00},
				{x = 0.30, y = 1.00},
				{x = 0.60, y = 1.00},
				{x = 0.80, y = 1.125},
				{x = 0.90, y = 1.211},
				{x = 1.00, y = 1.25},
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
				{x = 0.30, y = 0.00},
				{x = 0.50, y = 0.20},
				{x = 0.70, y = 0.61},
				{x = 0.85, y = 0.88},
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
