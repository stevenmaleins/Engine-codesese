-- BMW M5 E60 / S85B50 profile
-- Copy this file's contents into the VehicleAudioConfig ModuleScript inside
-- the BMW's own copied Audio Integration folder.
--
-- Verified BMW S85 facts: 4,999 cc naturally aspirated 90-degree V10,
-- 12.0:1 compression, 507 hp at 7,750 rpm, 520 Nm at 6,100 rpm,
-- 8,250 rpm cutoff. BMW firing order: 1-6-5-10-2-7-3-8-4-9.
-- The current EngineFiring module models an even 72-degree V10 event cadence
-- with alternating banks; it does not accept a cylinder-number firing-order
-- array. This matches the evenly spaced event cadence, but not cylinder identity.
--
-- Sound path lengths, idle RPM, starter and startup figures below are initial
-- sound-design estimates, not measurements published by BMW.

return {
	schemaVersion = 1,
	id = "bmw_m5_e60_s85",
	displayName = "BMW M5 E60 - S85 V10",

	engine = {
		cylinders = 10,
		layout = "v",
		bankAngle = 90,
		crank = "even",

		idleRpm = 750, -- starting estimate; adjust to the actual car/tune
		redline = 8250,
		-- 520 Nm = approx. 383 lb-ft. Match this to the units used by A-Chassis
		-- Values.Torque / the target car tune. Use 520 instead if telemetry is Nm.
		peakTorque = 383,

		displacementCc = 4999,
		compressionRatio = 12.0,
		inertia = 0.10, -- pass-through only; not a direct sound control

		-- Acoustic delay lengths (metres), not factory dimensions.
		headerLength = 0.62,
		collectorLength = 1.65,
		tailLength = 0.42,
		intakeLength = 0.20,
		chamber = 0.42,

		muffler = 0.25,
		-- The stock exhaust flap is simplified as an RPM-only valve model.
		-- It does not reproduce BMW's complete exhaust-flap control strategy.
		valve = "auto",
		valveRpm = 3500,
	},

	vehicle = {
		mass = 1830, -- metadata/pass-through, approximate vehicle mass only
		wheelRadius = 0.341, -- derived approx. from a 285/35 R19 rear tyre
		grip = 1.0,
		drag = 0.31,
		downforce = 0.0,
		brakeG = 1.0,
		openAir = false,
	},

	driveline = {
		-- BMW E60 M5 7-speed SMG III ratios.
		gears = { 3.985, 2.652, 1.806, 1.392, 1.159, 1.000, 0.833 },
		finalDrive = 3.615,
		gearbox = "seq",
		shiftTime = 0.08, -- metadata only in the current two-bus output
		engageTime = 0.06,
		driveline = {
			stiffness = 20,
			lash = 3,
			damping = 0.12,
		},
	},

	sound = {
		-- The S85 is naturally aspirated with individual throttle assemblies.
		induction = "na",
		whine = 0,
		whinePitch = 1,
		bov = "none",

		-- Start with clean OEM-style overrun: no artificial pops/bangs.
		pops = 0,
		popBang = 0,
		popThump = 0,
		popWhump = 0,
		popSub = 4,
		popSpread = 10,
		popCrack = 1,
		popPitch = 1,
		popBright = 1,

		-- Initial V10 tone balance: crisp high-rpm character with some mechanical
		-- body, but avoid forcing an exaggerated F1/aftermarket rasp.
		camOverlap = 0.10,
		idleRough = 0.28,
		blowdownSharp = 0.14,
		engineExhaustMix = 0.34,
		wind = 0.90,
		mguk = 0,
	},

	starter = {
		enabled = true,
		cylinders = 10,
		compressionRatio = 12.0,
		nominalCrankRpm = 185, -- estimated audio fallback, not an OEM spec
		minimumTelemetryRpm = 60,
		catchRpmThreshold = 440, -- sound/runtime threshold; tune to A-Chassis telemetry
		minimumCrankRpm = 130,
		maximumCrankRpm = 260,
		engagementDelaySeconds = 0.18,
		initialMotorRpm = 0,
		motorGearReduction = 11.5, -- procedural pitch mapping, not a physical ratio
		minimumMotorRpm = 1450,
		maximumMotorRpm = 3200,
		gearMeshTeeth = 7,
		motorWhineGain = 0.15,
		gearMeshGain = 0.045,
		brushNoiseGain = 0.025,
		crankPulseGain = 0.19,
		compressionLoadDepth = 0.22,
		compressionPulseDecaySeconds = 0.040,
		engagementClickGain = 0.22,
		engagementImpactGain = 0.32,
		engagementClickDuration = 0.026,
		compressionSpeedDip = 0.09,
		engagementClickLowHz = 500,
		engagementClickHzA = 1050,
		engagementClickHzB = 1800,
		attackSeconds = 0.085,
		spinUpSeconds = 0.16,
		spinDownSeconds = 0.08,
		releaseSeconds = 0.10,
		catchReleaseSeconds = 0.012,
		outputGain = 0.88,
	},

	startup = {
		enabled = true,
		flareTargetRpm = 1250, -- initial sound-design target
		flareRpmMultiplier = 1.7,
		flareAttackSeconds = 0.45,
		flareHoldSeconds = 0.40,
		flareDecaySeconds = 2.4,
		flareBodyBoost = 1.28,
		flareIntakeGain = 1.20,
		flareEngineGain = 1.05,
		flareExhaustGain = 1.02,
		flarePresenceScale = 0.78,
		flareScreamScale = 0.16,
		flareTickScale = 0.28,
		flareExhaustDetailScale = 0.50,
		flareExhaustRawnessScale = 0.62,
	},

	features = {
		engine = true,
		exhaust = true,
		gearbox = false, -- no dedicated gearbox audio output exists yet
		afterfire = false,
	},

	-- Verify these exact names in the imported BMW model. The profile does not
	-- create missing parts; enginePart and exhaustPart must resolve to BaseParts.
	routing = {
		body = "Body",
		driveSeat = "DriveSeat",
		enginePart = "Engine",
		exhaustPart = "Exhaust",
		transmissionPart = "Transmission",
		muteLegacySounds = true,
	},

	audio = {
		mic = 0.34,
		body = 2.45,
		room = 0.12,
		cabin = 0,
		wind = 0.85,
		master = 0.95,
		clip = 0.15,
		tractionControl = true, -- pass-through only in current synthesis
		tunnel = false,
	},

	tuning = {
		uiEnabled = true,
		defaults = {
			engineBusOutputGain = 1.25,
			exhaustBusOutputGain = 1.00,
			rearEngineFeedGain = 0.68,
			master = 0.95,
			engineExhaustSync = 0.09,
			engineRawness = 1.08,
			exhaustRaw = 0.08,
			exhaustDetail = 1.08,
			engineScream = 0.19,
			intakeResonance = 1.05,
			body = 2.45,
			muffler = 0.25,
			chamberGain = 0.90,
			clip = 0.15,
		},
		curves = {
			enginePitchCurve = {
				{x = 0.00, y = 1.00},
				{x = 0.30, y = 1.00},
				{x = 0.60, y = 1.03},
				{x = 0.80, y = 1.12},
				{x = 0.90, y = 1.20},
				{x = 1.00, y = 1.25},
			},
			exhaustPitchCurve = {
				{x = 0.00, y = 1.00},
				{x = 0.30, y = 1.00},
				{x = 0.60, y = 1.02},
				{x = 0.80, y = 1.10},
				{x = 0.90, y = 1.16},
				{x = 1.00, y = 1.20},
			},
			engineLevelCurve = {
				{x = 0.00, y = 0.95},
				{x = 0.30, y = 1.00},
				{x = 0.60, y = 1.00},
				{x = 0.80, y = 1.05},
				{x = 1.00, y = 1.08},
			},
			exhaustLevelCurve = {
				{x = 0.00, y = 0.92},
				{x = 0.30, y = 1.00},
				{x = 0.60, y = 1.04},
				{x = 0.80, y = 1.12},
				{x = 1.00, y = 1.16},
			},
			rearEngineFeedCurve = {
				{x = 0.00, y = 0.00},
				{x = 0.30, y = 0.04},
				{x = 0.50, y = 0.22},
				{x = 0.70, y = 0.55},
				{x = 0.85, y = 0.84},
				{x = 1.00, y = 1.00},
			},
			engineScreamCurve = {
				{x = 0.00, y = 0.55},
				{x = 0.25, y = 0.70},
				{x = 0.50, y = 0.90},
				{x = 0.75, y = 1.08},
				{x = 1.00, y = 1.28},
			},
			exhaustDetailCurve = {
				{x = 0.00, y = 0.78},
				{x = 0.30, y = 0.85},
				{x = 0.60, y = 0.98},
				{x = 0.80, y = 1.08},
				{x = 1.00, y = 1.16},
			},
		},
	},
}
