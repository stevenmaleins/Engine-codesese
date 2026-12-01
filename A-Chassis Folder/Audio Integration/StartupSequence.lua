-- StartupSequence.lua
-- Per-vehicle procedural start/catch/flare/settle envelope.
-- This changes only the synthesized audio RPM and timbre. It never writes to
-- A-Chassis telemetry or modifies physical engine RPM.
local StartupSequence = {}
StartupSequence.__index = StartupSequence

local function clamp(value, low, high)
	return math.max(low, math.min(high, value))
end

local function smoothStep(value)
	value = clamp(value, 0, 1)
	return value * value * (3 - 2 * value)
end

local function numberOr(value, fallback)
	local number = tonumber(value)
	if not number or number ~= number then
		return fallback
	end
	return number
end

function StartupSequence.new(config, idleRpm, sampleRate)
	config = type(config) == "table" and config or {}
	sampleRate = math.max(8000, numberOr(sampleRate, 48000))
	idleRpm = math.max(100, numberOr(idleRpm, 800))

	return setmetatable({
		config = config,
		idleRpm = idleRpm,
		sampleRate = sampleRate,
		initialized = false,
		seenCrank = false,
		stage = "idle",
		elapsed = 0,
		blend = 0,
	}, StartupSequence)
end

function StartupSequence:ProcessSample(state, physicalRpm)
	local config = self.config
	physicalRpm = math.max(0, numberOr(physicalRpm, 0))

	if config.enabled == false or type(state) ~= "table" then
		self.blend = 0
		return physicalRpm, 0
	end

	local running = state.running == true
	local starting = state.starting == true
	local starterEngaged = state.starter == true

	-- Do not replay a startup flare when the audio adapter attaches to a car
	-- that is already running. A real starter/Starting edge arms the sequence.
	if not self.initialized then
		self.initialized = true
		if starting or starterEngaged then
			self.seenCrank = true
			self.stage = "cranking"
		else
			self.stage = running and "running" or "idle"
		end
	end

	-- The sequence is a lightweight one-shot processor. During normal idle,
	-- normal driving or an engine-off wait, skip the transition logic entirely.
	if self.stage == "running" and running and not starting and not starterEngaged then
		return physicalRpm, 0
	elseif self.stage == "idle" and not running and not starting and not starterEngaged then
		return physicalRpm, 0
	end

	if starting or starterEngaged then
		self.seenCrank = true
		if not running then
			self.stage = "cranking"
			self.elapsed = 0
			self.blend = 0
		end
	end

	-- Catch can be detected either from the starter dropping out or from the
	-- configured catch threshold causing state.running to become true.
	if running and self.seenCrank
		and (self.stage == "cranking" or self.stage == "idle") then
		self.stage = "flare"
		self.elapsed = 0
		self.blend = 0
	end

	if self.stage == "flare" then
		if not running then
			-- A failed/aborted start cancels the flare. A later successful crank
			-- will arm a fresh sequence.
			self.stage = (starting or starterEngaged) and "cranking" or "idle"
			self.elapsed = 0
			self.blend = 0
			if self.stage == "idle" then
				self.seenCrank = false
			end
		else
			self.elapsed += 1 / self.sampleRate
			local attack = math.max(0.01, numberOr(config.flareAttackSeconds, 0.65))
			local hold = math.max(0, numberOr(config.flareHoldSeconds, 0.65))
			local decay = math.max(0.05, numberOr(config.flareDecaySeconds, 3.0))

			if self.elapsed < attack then
				self.blend = smoothStep(self.elapsed / attack)
			elseif self.elapsed < attack + hold then
				self.blend = 1
			else
				local decayProgress = (self.elapsed - attack - hold) / decay
				if decayProgress >= 1 then
					self.blend = 0
					self.stage = "running"
					self.seenCrank = false
				else
					-- Normalized exponential falloff gives a natural curved decay while
					-- reaching exactly zero at the end of the configured settle window.
					local decayEnd = math.exp(-3.0)
					self.blend = (math.exp(-3.0 * decayProgress) - decayEnd) / (1 - decayEnd)
				end
			end
		end
	elseif self.stage == "cranking" and not running
		and not starting and not starterEngaged then
		-- Button released before the engine caught.
		self.stage = "idle"
		self.elapsed = 0
		self.blend = 0
		self.seenCrank = false
	elseif self.stage == "running" and not running and not starting and not starterEngaged then
		-- Engine switched off; a future start can play its own sequence.
		self.stage = "idle"
		self.elapsed = 0
		self.blend = 0
		self.seenCrank = false
	end

	local blend = clamp(self.blend, 0, 1)
	if blend <= 0 then
		return physicalRpm, 0
	end

	local targetRpm = numberOr(config.flareTargetRpm,
		self.idleRpm * numberOr(config.flareRpmMultiplier, 1.7))
	targetRpm = math.max(self.idleRpm, targetRpm)

	-- Never pull a real RPM above the configured sound-only target downwards.
	-- If the physical car already flares higher, the real telemetry wins.
	local audioTargetRpm = math.max(physicalRpm, targetRpm)
	local audioRpm = physicalRpm + (audioTargetRpm - physicalRpm) * blend
	return audioRpm, blend
end

return StartupSequence
