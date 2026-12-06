-- Ferrari 812 Superfast / F140 GA V12 profile
-- Copy this file's contents into the VehicleAudioConfig ModuleScript in the
-- Ferrari's own copied Audio Integration folder.
--
-- Reference data: 6,496 cc, 65-degree naturally aspirated V12, 13.6:1 compression,
-- 800 cv / 588 kW at 8,500 rpm, 718 Nm at 7,000 rpm, 8,900 rpm limiter.
-- The 7-speed DCT ratios and 4.375 final drive below come from the 812 owner's manual.
--
-- Acoustic path lengths, idle target, starter sound and startup envelope are sound-design
-- starting points; they are not published Ferrari calibration values.
-- Current EngineFiring generates an even-fire V12 cadence (60 crank degrees) with
-- alternating bank assignment. It does NOT accept a per-cylinder firing-order array.

return {
	schemaVersion = 1,
	id = "ferrari_812_superfast_f140ga",
	displayName = "Ferrari 812 Superfast - F140 GA V12",

	engine = {
		cylinders = 12,
		layout = "v",
		bankAngle = 65,
		crank = "even",

		idleRpm = 850, -- sound-model target; verify against desired idle behaviour
		redline = 8900,
		-- 718 Nm ≈ 529 lb-ft. This assumes A-Chassis Values.Torque is in lb-ft.
		-- If the installed tune exposes torque in Nm, use peakTorque = 718 instead.
		peakTorque = 529,

		displacementCc = 6496,
		compressionRatio = 13.6,
		inertia = 0.10, -- pass-through only; not a direct sound control

		-- Acoustic delay lengths (metres); approximations to tune by ear.
		headerLength = 0.58,
		collectorLength = 1.55,
		tailLength = 0.48,
		intakeLength = 0.18,
		chamber = 0.40,

		muffler = 0.24,
		-- Ferrari uses exhaust bypass valves; this is only an RPM-based approximation,
		-- not a recreation of the factory ECU control logic.
		valve = "auto",
		valveRpm = 3800,
	},

	vehicle = {
		mass = 1630, -- approximate kerb mass in kg; metadata/pass-through, not physics
		wheelRadius = 0.364, -- approximate from rear 315/35 ZR20 tyre dimensions
		grip = 1.0,
		drag = 0.30,
		downforce = 0.0,
		brakeG = 1.0,
		openAir = false,
	},

	driveline = {
		-- Ferrari 812 Superfast 7-speed DCT ratios.
		gears = { 3.334, 2.285, 1.728, 1.369, 1.115, 0.904, 0.703 },
		finalDrive = 4.375,
		gearbox = "dct",
		shiftTime = 0.08, -- metadata only: separate gearbox audio bus is not implemented
		engageTime = 0.12,
		driveline = {
			stiffness = 14,
			lash = 1.2,
			damping = 0.30,
		},
	},

	sound = {
		-- F140 GA is naturally aspirated. No turbo or supercharger noises.
		induction = "na",
		whine = 0,
		whinePitch = 1,
		bov = "none",

		-- Keep exhaust overrun mostly clean by default; enable only if wanted for the target tune.
		pops = 0,
		popBang = 0,
		popThump = 0,
		popWhump = 0.1,
		popSub = 4,
		popSpread = 10,
		popCrack = 1,
		popPitch = 1,
		popBright = 1,

		-- Smooth, even low-rpm V12 with progressive upper-register bite.
		-- These are synthesis character controls, not physical camshaft measurements.
		camOverlap = 0.08,
		idleRough = 0.22,
		blowdownSharp = 0.12,
		engineExhaustMix = 0.34,
		wind = 0.90,
		mguk = 0,
	},

	starter = {
		enabled = true,
		cylinders = 12,
		compressionRatio = 13.6,
		nominalCrankRpm = 180, -- estimated audio fallback, not an OEM starter spec
		minimumTelemetryRpm = 60,
		catchRpmThreshold = 460, -- runtime catch threshold; verify against A-Chassis telemetry
		minimumCrankRpm = 125,
		maximumCrankRpm = 260,
		engagementDelaySeconds = 0.16,
		initialMotorRpm = 0,
		motorGearReduction = 11.0, -- sound-model pitch mapping, not a physical reduction ratio
		minimumMotorRpm = 1400,
		maximumMotorRpm = 3100,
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
		flareTargetRpm = 1450, -- synthesized audio target, not a claim about factory flare RPM
		flareRpmMultiplier = 1.7,
		flareAttackSeconds = 0.50,
		flareHoldSeconds = 0.45,
		flareDecaySeconds = 2.7,
		flareBodyBoost = 1.28,
		flareIntakeGain = 1.18,
		flareEngineGain = 1.05,
		flareExhaustGain = 1.02,
		flarePresenceScale = 0.76,
		flareScreamScale = 0.14,
		flareTickScale = 0.25,
		flareExhaustDetailScale = 0.48,
		flareExhaustRawnessScale = 0.58,
	},

	features = {
		engine = true,
		exhaust = true,
		gearbox = false, -- keep false: no dedicated gearbox audio output exists yet
		afterfire = false,
	},

	-- Verify against the imported Ferrari model. These default names are not guaranteed
	-- to match a third-party Roblox model; Engine and Exhaust must resolve to BaseParts.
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
		wind = 0.82,
		master = 0.95,
		clip = 0.15,
		tractionControl = true, -- pass-through only in current synthesis
		tunnel = false,
	},

	tuning = {
		uiEnabled = true,
		defaults = {
			engineBusOutputGain = 1.24,
			exhaustBusOutputGain = 1.02,
			rearEngineFeedGain = 0.72,
			master = 0.95,
			engineExhaustSync = 0.07,
			engineRawness = 0.98,
			exhaustRaw = 0.05,
			exhaustDetail = 1.12,
			engineScream = 0.22,
			intakeResonance = 1.05,
			body = 2.45,
			muffler = 0.24,
			chamberGain = 0.90,
			clip = 0.15,
		},
		curves = {
			enginePitchCurve = {
				{x = 0.00, y = 1.00},
				{x = 0.30, y = 1.00},
				{x = 0.60, y = 1.04},
				{x = 0.80, y = 1.13},
				{x = 0.90, y = 1.21},
				{x = 1.00, y = 1.27},
			},
			exhaustPitchCurve = {
				{x = 0.00, y = 1.00},
				{x = 0.30, y = 1.00},
				{x = 0.60, y = 1.02},
				{x = 0.80, y = 1.10},
				{x = 0.90, y = 1.17},
				{x = 1.00, y = 1.22},
			},
			engineLevelCurve = {
				{x = 0.00, y = 0.94},
				{x = 0.30, y = 1.00},
				{x = 0.60, y = 1.00},
				{x = 0.80, y = 1.05},
				{x = 1.00, y = 1.08},
			},
			exhaustLevelCurve = {
				{x = 0.00, y = 0.95},
				{x = 0.30, y = 1.00},
				{x = 0.60, y = 1.04},
				{x = 0.80, y = 1.10},
				{x = 1.00, y = 1.16},
			},
			rearEngineFeedCurve = {
				{x = 0.00, y = 0.00},
				{x = 0.30, y = 0.04},
				{x = 0.50, y = 0.24},
				{x = 0.70, y = 0.60},
				{x = 0.85, y = 0.86},
				{x = 1.00, y = 1.00},
			},
			engineScreamCurve = {
				{x = 0.00, y = 0.58},
				{x = 0.25, y = 0.72},
				{x = 0.50, y = 0.92},
				{x = 0.75, y = 1.12},
				{x = 1.00, y = 1.32},
			},
			exhaustDetailCurve = {
				{x = 0.00, y = 0.80},
				{x = 0.30, y = 0.88},
				{x = 0.60, y = 1.00},
				{x = 0.80, y = 1.10},
				{x = 1.00, y = 1.18},
			},
		},
	},
}
