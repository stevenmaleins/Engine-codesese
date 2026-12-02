-- StarterMotor.lua
-- Asset-free starter motor and cranking layer.
-- The event cadence is driven by the vehicle's generated firing-order angles so
-- compression pulses follow the configured engine rather than a fixed V10 loop.

local StarterMotor = {}
StarterMotor.__index = StarterMotor

local PI = math.pi
local TAU = PI * 2

local function clamp(value, low, high)
	return math.max(low, math.min(high, value))
end

local function numberOr(value, fallback)
	local number = tonumber(value)
	if not number or number ~= number then
		return fallback
	end
	return number
end

local function timeAlpha(seconds, sampleRate)
	return 1 - math.exp(-1 / (math.max(0.001, seconds) * sampleRate))
end

local function buildEventAngles(firing, cycle, cylinders)
	local angles = {}
	if type(firing) == "table" then
		for _, event in ipairs(firing) do
			local angle = type(event) == "table" and tonumber(event.angle) or nil
			if angle then
				table.insert(angles, angle % cycle)
			end
		end
	end

	if #angles == 0 then
		local count = math.max(1, math.floor(cylinders or 4))
		for index = 0, count - 1 do
			table.insert(angles, cycle * index / count)
		end
	end

	table.sort(angles)
	return angles
end

function StarterMotor.new(config, firing, cycle, sampleRate)
	config = type(config) == "table" and config or {}
	sampleRate = sampleRate or 48000
	cycle = numberOr(cycle, 720)
	if cycle <= 0 then
		cycle = 720
	end

	return setmetatable({
		config = config,
		sampleRate = sampleRate,
		cycle = cycle,
		compressionOrder = math.max(0.5, numberOr(config.cylinders, 4) * 0.5),
		eventAngles = buildEventAngles(firing, cycle, numberOr(config.cylinders, 4)),
		eventIndex = 1,
		crankPhase = 0,
		motorPhase = 0,
		motorRpm = 0,
		envelope = 0,
		compressionEnvelope = 0,
		engagementEnvelope = 0,
		engagementElapsed = 0,
		clickTriggered = false,
		clickPhaseA = 0,
		clickPhaseB = 0,
		clickLowPhase = 0,
		noiseState = 104729,
		brushFilter = 0,
		brushFilterCoef = 1 - math.exp(-TAU * 2600 / sampleRate),
		wasEngaged = false,
	}, StarterMotor)
end

function StarterMotor:ProcessSample(state, reportedRpm)
	local config = self.config
	if config.enabled == false or type(state) ~= "table" then
		self.wasEngaged = false
		self.envelope = 0
		self.compressionEnvelope = 0
		self.engagementEnvelope = 0
		self.engagementElapsed = 0
		self.clickTriggered = false
		self.motorRpm = 0
		return 0
	end

	local running = state.running == true
	local engaged = state.starter == true and not running
	local justEngaged = engaged and not self.wasEngaged

	if justEngaged then
		self.crankPhase = 0
		self.eventIndex = 1
		self.compressionEnvelope = 0
		self.engagementEnvelope = 0
		self.engagementElapsed = 0
		self.clickTriggered = false
		self.motorRpm = numberOr(config.initialMotorRpm, 0)
	end
	self.wasEngaged = engaged

	-- The LFA profile stays quiet briefly after the start request, then gives
	-- the solenoid a clear one-shot before the motor begins turning.
	local engagementDelay = math.max(0, numberOr(config.engagementDelaySeconds, 0))
	if engaged and not self.clickTriggered then
		self.engagementElapsed += 1 / self.sampleRate
		if self.engagementElapsed >= engagementDelay then
			self.clickTriggered = true
			self.engagementEnvelope = 1
			-- Fixed initial phases make the clack immediate and repeatable.
			self.clickLowPhase = PI * 0.5
			self.clickPhaseA = 1.05
			self.clickPhaseB = 2.0
		end
	end
	local motorEngaged = engaged and self.clickTriggered

	-- The starter normally stays silent for the entire drive. Skip all per-sample
	-- envelope and oscillator work once both the motor and engagement transient
	-- have fully faded out.
	if not engaged and self.envelope < 0.00001 and self.engagementEnvelope < 0.00001 then
		self.motorRpm = 0
		self.compressionEnvelope = 0
		return 0
	end

	local targetEnvelope = motorEngaged and 1 or 0
	local envelopeSeconds
	if motorEngaged then
		envelopeSeconds = numberOr(config.attackSeconds, 0.080)
	elseif running then
		envelopeSeconds = numberOr(config.catchReleaseSeconds, 0.025)
	else
		envelopeSeconds = numberOr(config.releaseSeconds, 0.100)
	end
	self.envelope += (targetEnvelope - self.envelope) * timeAlpha(envelopeSeconds, self.sampleRate)

	if self.clickTriggered then
		self.engagementEnvelope *= math.exp(-1 / (
			math.max(0.001, numberOr(config.engagementClickDuration, 0.026)) * self.sampleRate
		))
	end

	if not engaged and self.envelope < 0.00001 then
		self.motorRpm = 0
		self.compressionEnvelope = 0
		return 0
	end

	-- Prefer actual A-Chassis crank RPM when it is reported. Some chassis versions
	-- keep RPM at zero until combustion catches; use this car's configured estimate then.
	local nominalCrankRpm = numberOr(config.nominalCrankRpm, 190)
	local crankRpm = numberOr(reportedRpm, 0)
	if crankRpm < numberOr(config.minimumTelemetryRpm, 60) then
		crankRpm = nominalCrankRpm
	end
	crankRpm = clamp(
		crankRpm,
		numberOr(config.minimumCrankRpm, 120),
		numberOr(config.maximumCrankRpm, 280)
	)

	local targetMotorRpm = 0
	if motorEngaged then
		targetMotorRpm = clamp(
			crankRpm * numberOr(config.motorGearReduction, 24),
			numberOr(config.minimumMotorRpm, 3000),
			numberOr(config.maximumMotorRpm, 7000)
		)
	end
	local motorResponse = motorEngaged
		and numberOr(config.spinUpSeconds, 0.160)
		or numberOr(config.spinDownSeconds, 0.080)
	self.motorRpm += (targetMotorRpm - self.motorRpm) * timeAlpha(motorResponse, self.sampleRate)

	-- Advance the crankshaft and trigger compression-load pulses at the actual
	-- firing-order intervals. A four-stroke engine turns 6 crank degrees per RPM
	-- per second; its generated event list already contains the engine's cadence.
	if motorEngaged then
		local nextCrankPhase = self.crankPhase + crankRpm * 6 / self.sampleRate
		if nextCrankPhase >= self.cycle then
			nextCrankPhase %= self.cycle
			self.eventIndex = 1
		end

		local firedCompression = false
		while self.eventIndex <= #self.eventAngles
			and self.eventAngles[self.eventIndex] <= nextCrankPhase do
			firedCompression = true
			self.eventIndex += 1
		end
		if firedCompression then
			self.compressionEnvelope = 1
		end
		self.crankPhase = nextCrankPhase
	end

	self.compressionEnvelope *= math.exp(-1 / (
		math.max(0.001, numberOr(config.compressionPulseDecaySeconds, 0.030)) * self.sampleRate
	))

	-- A geared DC starter has a low rotor fundamental, commutator harmonics and
	-- a finer pinion/flywheel mesh. Compression pulses briefly load the motor,
	-- creating the characteristic uneven "rr-rr-rr" beneath the electric whine.
	local compressionRatio = numberOr(config.compressionRatio, 10)
	local compressionScale = clamp(compressionRatio / 10, 0.65, 1.35)
	local compressionPulse = self.compressionEnvelope
	local loadDip = 1 - compressionPulse
		* numberOr(config.compressionLoadDepth, 0.16) * compressionScale

	local rotorHz = math.max(1, self.motorRpm / 60)
	local compressionSpeedDip = clamp(numberOr(config.compressionSpeedDip, 0.055), 0, 0.25)
	local loadedRotorHz = rotorHz * (1 - compressionPulse * compressionSpeedDip)
	self.motorPhase = (self.motorPhase + TAU * loadedRotorHz / self.sampleRate) % TAU
	self.clickLowPhase = (self.clickLowPhase
		+ TAU * numberOr(config.engagementClickLowHz, 520) / self.sampleRate) % TAU
	self.clickPhaseA = (self.clickPhaseA
		+ TAU * numberOr(config.engagementClickHzA, 1050) / self.sampleRate) % TAU
	self.clickPhaseB = (self.clickPhaseB
		+ TAU * numberOr(config.engagementClickHzB, 1850) / self.sampleRate) % TAU

	-- Keep the electric starter's body in the low/mid band. The old strong
	-- 6x/12x/17x partials made it sound like a high-pitched electronic whine.
	local motorTone =
		math.sin(self.motorPhase) * 0.38
		+ math.sin(self.motorPhase * 4.5 + 0.22) * 0.18
		+ math.sin(self.motorPhase * 8 + 0.51) * 0.06
		+ math.sin(self.motorPhase * 11.3 + math.sin(self.motorPhase * 0.73)) * 0.012

	local gearTeeth = math.max(1, numberOr(config.gearMeshTeeth, 7))
	local gearTone = math.sin(
		self.motorPhase * gearTeeth + 0.12 * math.sin(self.motorPhase * 0.5)
	) * 0.12

	-- Light brush/commutator roughness keeps the starter from sounding like a
	-- perfectly clean electronic oscillator.
	self.noiseState = (self.noiseState * 48271) % 2147483647
	local whiteNoise = self.noiseState / 1073741823.5 - 1
	self.brushFilter += (whiteNoise - self.brushFilter) * self.brushFilterCoef
	local brushTexture = self.brushFilter * 0.65 + (whiteNoise - self.brushFilter) * 0.35

	local crankRadians = self.crankPhase * PI / 180
	local compressionTone = compressionPulse * (
		math.sin(crankRadians * self.compressionOrder + 0.30) * 0.65
		+ math.sin(crankRadians * self.compressionOrder * 2 + 0.90) * 0.25
	)

	local clickTone = self.engagementEnvelope * (
		math.sin(self.clickLowPhase) * 0.58
		+ math.sin(self.clickPhaseA) * 0.28
		+ math.sin(self.clickPhaseB) * 0.14
	)

	local motorOutput =
		motorTone * numberOr(config.motorWhineGain, 0.16) * loadDip
		+ gearTone * numberOr(config.gearMeshGain, 0.05)
		+ compressionTone * numberOr(config.crankPulseGain, 0.18)
		+ brushTexture * numberOr(config.brushNoiseGain, 0.03) * loadDip

	-- A broadband impact plus three short resonances makes a metallic clack,
	-- rather than the old faint, high-frequency two-tone chirp.
	local clickNoise = (whiteNoise * 0.45 + self.brushFilter * 0.55)
		* self.engagementEnvelope * numberOr(config.engagementImpactGain, 0.36)
	local clickOutput = clickTone * numberOr(config.engagementClickGain, 0.24) + clickNoise
	return (motorOutput * self.envelope + clickOutput) * numberOr(config.outputGain, 0.90)
end

return StarterMotor
