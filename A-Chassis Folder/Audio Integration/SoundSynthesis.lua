-- SoundSynthesis.lua
-- Procedural, asset-free engine audio for the Roblox port.
-- This is a Luau DSP port of the reference worklet's main signal paths:
-- per-cylinder firing -> header delay -> collector/chamber/tailpipe -> radiation,
-- plus intake, pops, induction whine, gear whine, wind, tyres, cabin and room.
-- The original worklet is more detailed; this module is the first real-time Roblox
-- implementation and keeps the same parameter vocabulary and major dependencies.

local SoundSynthesis = {}
SoundSynthesis.__index = SoundSynthesis

local DEFAULT_SAMPLE_RATE = 48000
local RING_SIZE = 8192
local PI = math.pi
local TAU = 2 * PI
local SPEED_OF_SOUND = 343

local StarterMotor = require(script.Parent:WaitForChild("StarterMotor"))
local StartupSequence = require(script.Parent:WaitForChild("StartupSequence"))

local function clamp(x, lo, hi)
	return math.max(lo, math.min(hi, x))
end

local function sampleRpmCurve(points, x, fallback)
	if type(points) ~= "table" or #points == 0 then
		return fallback
	end
	local first = points[1]
	local firstX = type(first) == "table" and tonumber(first.x) or nil
	local firstY = type(first) == "table" and tonumber(first.y) or nil
	if firstX == nil or firstY == nil then
		return fallback
	end
	if x <= firstX then
		return firstY
	end
	for index = 2, #points do
		local left = points[index - 1]
		local right = points[index]
		if type(left) == "table" and type(right) == "table" then
			local x0 = tonumber(left.x) or 0
			local x1 = tonumber(right.x) or x0
			local y0 = tonumber(left.y) or fallback
			local y1 = tonumber(right.y) or y0
			if x <= x1 then
				local alpha = clamp((x - x0) / math.max(0.000001, x1 - x0), 0, 1)
				return y0 + (y1 - y0) * alpha
			end
		end
	end
	return tonumber(points[#points].y) or fallback
end

local function coefficient(sampleRate, cutoffHz)
	return 1 - math.exp(-2 * PI * math.max(1, cutoffHz) / sampleRate)
end

local function tanh(x)
	if x > 10 then return 1 end
	if x < -10 then return -1 end
	local e = math.exp(2 * x)
	return (e - 1) / (e + 1)
end

local function softClip(x, drive)
	return tanh(x * drive)
end

local function newBiquad()
	return {
		b0 = 1, b1 = 0, b2 = 0, a1 = 0, a2 = 0,
		z1 = 0, z2 = 0,
	}
end

local function setBandpass(filter, sampleRate, frequency, q)
	frequency = clamp(frequency, 10, sampleRate * 0.45)
	q = math.max(0.1, q)
	local omega = 2 * PI * frequency / sampleRate
	local cosine = math.cos(omega)
	local alpha = math.sin(omega) / (2 * q)
	local a0 = 1 + alpha
	filter.b0 = alpha / a0
	filter.b1 = 0
	filter.b2 = -alpha / a0
	filter.a1 = -2 * cosine / a0
	filter.a2 = (1 - alpha) / a0
end

local function processBiquad(filter, input)
	local output = filter.b0 * input + filter.z1
	filter.z1 = filter.b1 * input - filter.a1 * output + filter.z2
	filter.z2 = filter.b2 * input - filter.a2 * output
	return output
end

local function nextPinkNoise(self)
	local p = self.rng:NextNumber(-1, 1)
	local pink = self.pink
	pink[1] = 0.99886 * pink[1] + p * 0.0555179
	pink[2] = 0.99332 * pink[2] + p * 0.0750759
	pink[3] = 0.96900 * pink[3] + p * 0.1538520
	pink[4] = 0.86650 * pink[4] + p * 0.3104856
	pink[5] = 0.55000 * pink[5] + p * 0.5329522
	pink[6] = -0.7616 * pink[6] - p * 0.0168980
	local output = (pink[1] + pink[2] + pink[3] + pink[4] + pink[5] + pink[6] + pink[7] + p * 0.5362) * 0.11
	pink[7] = p * 0.115926
	return output
end

local function pressureProfile(angleDegrees)
	local angle = angleDegrees * PI / 180
	return math.pow(1 + 4.5 * (1 - math.cos(angle)), -1.3)
end

local function pressureEnvelope(angleDegrees, riseDegrees, startDegrees)
	if angleDegrees < startDegrees or angleDegrees >= 375 then
		return 0
	end

	local rise = math.max(0.5, riseDegrees)
	local t = (angleDegrees - startDegrees) / rise
	if t < 1 then
		return t * t * (3 - 2 * t)
	end

	local tail = (375 - angleDegrees) / 70
	if tail < 1 then
		return tail * tail * (3 - 2 * tail)
	end
	return 1
end

local function raisedSineWindow(angleDegrees, startDegrees, endDegrees)
	if angleDegrees < startDegrees or angleDegrees >= endDegrees then
		return 0
	end
	local phase = PI * (angleDegrees - startDegrees) / (endDegrees - startDegrees)
	local value = math.sin(phase)
	return value * value
end

local function outputLimitWithEnvelope(envelopes, signal, channel, master, clipAmount)
	if clipAmount <= 0 then
		return tanh(signal * master * 1.8)
	end

	local magnitude = math.abs(signal)
	local envelope = envelopes[channel]
	if magnitude > envelope then
		envelope += (magnitude - envelope) * 0.02
	else
		envelope += (magnitude - envelope) * 0.0003
	end
	envelopes[channel] = math.max(0, envelope)

	local peak = math.max(0.001, envelope)
	local ceiling = peak * (1 - 0.8 * clipAmount)
	local limited = clamp(signal, -ceiling, ceiling) * math.pow(peak / ceiling, 0.8)
	return tanh(limited * master * 1.8)
end

local function outputLimit(self, signal, channel, master, clipAmount)
	return outputLimitWithEnvelope(self.clipEnv, signal, channel, master, clipAmount)
end

local function makeDelay(delaySamples, feedback, lpCutoff, sampleRate)
	-- Short reflection/room delay. Unlike the exhaust tubes, this is an echo line.
	return {
		data = buffer.create(RING_SIZE * 4),
		index = 0,
		delay = clamp(delaySamples, 2, RING_SIZE - 2),
		feedback = feedback,
		lp = 0,
		lpCoef = coefficient(sampleRate, lpCutoff),
	}
end

local function delayProcess(line, input)
	-- The ring cursor is an integer invariant maintained by makeDelay and this
	-- function. Wrap explicitly so every buffer offset is valid and integral.
	local writeIndex = line.index
	if writeIndex < 0 or writeIndex >= RING_SIZE then
		writeIndex = 0
	end

	-- Validate the allocation only at ring wrap, not on every audio sample.
	-- The hot path stays light enough for 48 kHz real-time synthesis.
	if writeIndex == 0 and buffer.len(line.data) ~= RING_SIZE * 4 then
		line.data = buffer.create(RING_SIZE * 4)
		line.lp = 0
	end

	local readPosition = writeIndex - line.delay
	if readPosition < 0 then
		readPosition += RING_SIZE
	end
	if readPosition >= RING_SIZE then
		readPosition -= RING_SIZE
	end

	local readIndex = math.floor(readPosition)
	local fraction = readPosition - readIndex
	local nextIndex = readIndex + 1
	if nextIndex >= RING_SIZE then
		nextIndex = 0
	end

	local first = buffer.readf32(line.data, readIndex * 4)
	local second = buffer.readf32(line.data, nextIndex * 4)
	local delayed = first + (second - first) * fraction

	line.lp += line.lpCoef * (delayed - line.lp)
	buffer.writef32(line.data, writeIndex * 4, input + line.feedback * line.lp)
	writeIndex += 1
	if writeIndex >= RING_SIZE then
		writeIndex = 0
	end
	line.index = writeIndex
	return delayed
end

local function newExhaustChain(params, sampleRate, lengthScale)
	local muffler = clamp(params.muffler or 0.3, 0, 1)
	lengthScale = lengthScale or 1
	local function delayMs(length)
		-- Keep the original tube lengths; high-RPM pitch lift is applied dynamically.
		return 2 * math.max(0.05, length or 0.5) * lengthScale * sampleRate / SPEED_OF_SOUND
	end
	local collector = makeDelay(delayMs(params.collectorLength), -0.13, 3200, sampleRate)
	local chamber = makeDelay(delayMs(params.chamber), 0.12, 1900, sampleRate)
	local tail = makeDelay(delayMs(params.tailLength), -0.10, 3600 - 1300 * muffler, sampleRate)
	return {
		collector = collector,
		chamber = chamber,
		tail = tail,
		collectorBaseDelay = collector.delay,
		chamberBaseDelay = chamber.delay,
		tailBaseDelay = tail.delay,
		muffler = muffler,
		chamberGain = params.chamberGain or 0.5,
		exhaustRaw = clamp(params.exhaustRaw or 0, 0, 1),
		mufLp = 0,
		mufLpCoef = coefficient(sampleRate, 10000 - 7500 * muffler),
		air = 0,
		airCoef = coefficient(sampleRate, 3150),
		radLp = 0,
		radCoef = coefficient(sampleRate, 58),
		previous = 0,
		upperAir = 0,
		upperAirCoef = coefficient(sampleRate, 10500),
	}
end

local function processExhaust(chain, input, load, detailBlend, sampleRate, exhaustRawness, exhaustDetail, chamberGain)
	local collector = delayProcess(chain.collector, input)
	chain.mufLp += chain.mufLpCoef * (collector - chain.mufLp)
	local chamber = delayProcess(chain.chamber, chain.mufLp)
	local liveChamberGain = clamp(tonumber(chamberGain) or chain.chamberGain, 0, 2)
	local mixed = collector + liveChamberGain * chamber
		+ chain.muffler * (0.5 * chain.mufLp - collector)
	local tail = delayProcess(chain.tail, mixed)
	local liveRawness = clamp(tonumber(exhaustRawness) or chain.exhaustRaw or 0, 0, 2)
	local liveDetail = clamp(tonumber(exhaustDetail) or 1, 0, 2)
	local edge = (0.055 + 0.13 * load) * (1 + 0.25 * liveRawness)
	local differentiated = tail + edge * (tail - chain.previous)
	chain.previous = tail
	local scaled = differentiated * (0.9 + 0.35 * (1 - chain.muffler))
	local clipped = scaled > 0 and (2.2 * tanh(scaled / 2.2))
		or (2.2 * tanh(0.7 * scaled / 2.2) / 0.7)
	-- Keep the complete pipe/muffler body as the low and middle voice.
	chain.air += chain.airCoef * (clipped - chain.air)
	chain.radLp += chain.radCoef * (chain.air - chain.radLp)
	local exhaustBody = (chain.air - chain.radLp)
		* (0.55 - 0.22 * chain.muffler) * (1 - 0.55 * chain.muffler)
	-- In parallel, retain the exhaust pulse's own upper spectrum. This is a
	-- broad band from above the body filter to 10.5 kHz, not a copied engine tone
	-- or a pair of narrow synthetic notes. It carries the natural firing harmonics
	-- through the standalone exhaust output while leaving the hollow body intact.
	chain.upperAir += chain.upperAirCoef * (clipped - chain.upperAir)
	local exhaustUpperBand = chain.upperAir - chain.air
	local upperBandGain = 0.42 * detailBlend * liveDetail
	local bodyGain = 1 - 0.10 * detailBlend * math.min(liveDetail, 2)
	return exhaustBody * bodyGain + exhaustUpperBand * upperBandGain
end

function SoundSynthesis.new(params, sampleRate)
	assert(type(params) == "table", "SoundSynthesis.new expects EngineConfig parameters")
	sampleRate = sampleRate or DEFAULT_SAMPLE_RATE
	assert(sampleRate >= 8000, "Sample rate is unexpectedly low")

	local firing = params.firing or {}
	local headers = {}
	for index, event in ipairs(firing) do
		local jitter = (((index - 1) * 7919) % 97) / 97 - 0.5
		local length = (params.headerLength or 0.5) * (1 + 0.2 * jitter)
		headers[index] = makeDelay(2 * length * sampleRate / SPEED_OF_SOUND, -0.10, 4200, sampleRate)
	end

	local chains = {
		newExhaustChain(params, sampleRate, 1),
		newExhaustChain(params, sampleRate, 1.035),
	}

	return setmetatable({
		params = params,
		sampleRate = sampleRate,
		starterMotor = StarterMotor.new(params.starter or {}, firing, params.cycle or 720, sampleRate),
		startupSequence = StartupSequence.new(params.startup or {}, params.idleRpm, sampleRate),
		phase = 0,
		phaseInitialized = false,
		audioTime = 0,
		audioLoad = 0,
		runningMix = 0,
		mufflerState = clamp(params.muffler or 0.3, 0, 1),
		soundTurbo = 0,
		turboPhase = 0,
		whooshLp = 0,
		turboWhineHz = 700,
		turboAirflowDuck = 0,
		superWhinePhase = 0,
		superWhinePhase2 = 0,
		superWhineDriven = 0,
		superWhineLoad = 0,
		superBumpPhase = 0,
		superBumpEnvelope = 0,
		superLastThrottle = 0,
		superGulpEnvelope = 0,
		superGulpLow = 0,
		superGulpHigh = 0,
		superGulpLowCoef = coefficient(sampleRate, 350),
		superGulpHighCoef = coefficient(sampleRate, 3200),
		bovSpoolHold = 0,
		prevPsi = table.create(math.max(1, #firing), 0),
		p0 = table.create(math.max(1, #firing), 0),
		pe = table.create(math.max(1, #firing), 0),
		crack = table.create(math.max(1, #firing), 0),
		evoJit = table.create(math.max(1, #firing), 0),
		wet = table.create(math.max(1, #firing), 0),
		kBlow = 1 / (0.0015 * sampleRate),
		crackDecay = math.exp(-1 / (0.0005 * sampleRate)),
		tick = 0,
		tickDecay = math.exp(-1 / (0.0007 * sampleRate)),
		intakeFormant = newBiquad(),
		intakeFormantHz = 0,
		intakeCounter = 0,
		clipEnv = {0, 0},
		bovFlow = 0,
		bovPressure = 0,
		bovRev = 0,
		bovStart = 1,
		surgeFade = 0,
		surgePhase = 0,
		ventP = 0,
		ventV = 0,
		jetState = 0,
		bovBp = newBiquad(),
		bovBp2 = newBiquad(),
		bovFilterCounter = 0,
		gearWhineFilter = newBiquad(),
		gearWhineHz = 600,
		gearWhinePhase = 0,
		gearWhineMix = 0,
		gearWhineGearGain = 0.22,
		gearWhineCounter = 0,
		headers = headers,
		chains = chains,
		rng = Random.new(17391),
		intakeLine = makeDelay(2 * (params.intakeLength or 0.3) * sampleRate / SPEED_OF_SOUND, -0.10, 1850, sampleRate),
		intakeLp = 0,
		intakeLpCoef = coefficient(sampleRate, 760),
		blockLp = 0,
		blockLpCoef = coefficient(sampleRate, 112),
		bodyLp = {0, 0},
		bodyLpCoef = {coefficient(sampleRate, 110), coefficient(sampleRate, 225)},
		enginePresenceFilter = newBiquad(),
		enginePresenceHz = 0,
		enginePresenceCounter = 0,
		engineScreamFilter = newBiquad(),
		engineScreamHz = 0,
		engineScreamCounter = 0,
		turboLp = {0, 0},
		turboLpCoef = coefficient(sampleRate, 2200),
		dcInput = {0, 0},
		dcOutput = {0, 0},
		windLp = 0,
		windRum = 0,
		windCounter = 0,
		gust = 0,
		pink = {0, 0, 0, 0, 0, 0, 0},
		windMods = {wk0 = 0, wk1 = 0, wk2 = 0, wkA = 0, wkL = 0, wkR = 0},
		windLoFilter = newBiquad(),
		windMidFilter = newBiquad(),
		windHiFilter = newBiquad(),
		windGlassFilter = newBiquad(),
		tyreFilter = newBiquad(),
		tyrePhase = 0,
		cabinLp = {0, 0},
		cabinMix = clamp(params.cabinMix or (0.35 * clamp(params.cabin or 0, 0, 1)), 0, 0.95),
		engineBusMix = params.engineSoundEnabled == false and 0 or 1,
		exhaustBusMix = params.exhaustSoundEnabled == false and 0 or 1,
		transmissionBusMix = params.transmissionSoundEnabled == false and 0 or 1,
		busDcInput = {0, 0, 0, 0},
		busDcOutput = {0, 0, 0, 0},
		busClipEnv = {0, 0, 0, 0},
		roomLeft = makeDelay(sampleRate * 0.031, 0.36, 6500, sampleRate),
		roomRight = makeDelay(sampleRate * 0.043, 0.31, 6200, sampleRate),
		tunnelLeft = makeDelay(sampleRate * 0.084, 0.68, 3800, sampleRate),
		tunnelRight = makeDelay(sampleRate * 0.103, 0.68, 3800, sampleRate),
		popVoices = {},
		popEnvelope = 0,
		popThumpEnvelope = 0,
		popLow = 0,
		popLowCoef = coefficient(sampleRate, 190),
		bovEnvelope = 0,
		bovPhase = 0,
		bovFlutterPhase = 0,
		previousThrottle = 0,
		previousBoost = 0,
		previousGear = 0,
		previousShifting = false,
		previousSpeed = 0,
		previousState = nil,
		blockCounter = 0,
	}, SoundSynthesis)
end

function SoundSynthesis:SetSampleRate(sampleRate)
	if sampleRate == self.sampleRate then
		return
	end
	-- Delay lines are sample-rate dependent. Recreate the processor cleanly.
	local replacement = SoundSynthesis.new(self.params, sampleRate)
	for key, value in pairs(replacement) do
		self[key] = value
	end
end

function SoundSynthesis:TriggerPop(size)
	local p = self.params
	size = clamp(size or 0.5, 0, 1)
	local randomShape = self.rng:NextNumber() ^ 2
	local subCount = math.floor(clamp((p.popSub or 4) * (0.4 + size + 0.4 * self.rng:NextNumber()) + 0.5, 1, 6))
	local spreadSamples = (p.popSpread or 10) * 0.001 * self.sampleRate * (0.5 + size)
	local pitch = math.max(0.2, p.popPitch or 1)

	for sub = 1, subCount do
		local amplitude = size * (0.6 + 0.8 * self.rng:NextNumber())
		local crackShape = self.rng:NextNumber()
		local fastTime = (0.00012 + 0.0005 * size) * (2.2 - 1.2 * randomShape) / pitch
		local slowTime = (0.0012 + 0.006 * size) * (1.5 - 0.5 * randomShape) / pitch
		fastTime /= (1 + 2.5 * amplitude * (p.popCrack or 1) * (0.5 + randomShape))
		table.insert(self.popVoices, {
			wait = sub == 1 and 0 or math.floor(spreadSamples * self.rng:NextNumber()),
			amplitude = amplitude,
			fast = 0,
			slow = 0,
			hiss = 0,
			hissAmplitude = amplitude * (0.1 + 2.6 * randomShape) * (p.popBright or 1)
				* math.min(1, 0.4 + amplitude * (p.popCrack or 1)),
			fastDecay = math.exp(-1 / (math.max(0.00005, fastTime) * self.sampleRate)),
			slowDecay = math.exp(-1 / (math.max(0.0002, slowTime) * self.sampleRate)),
			hissDecay = math.exp(-1 / ((0.0012 + 0.0025 * randomShape) * self.sampleRate)),
			started = false,
			age = 0,
		})
	end

	self.popEnvelope = math.max(self.popEnvelope, size * (p.popThump or 1))
	self.popThumpEnvelope = math.min(0.6, self.popThumpEnvelope + size * (p.popWhump or 0.1) * 0.08)
end

function SoundSynthesis:_CheckEvents(state)
	local p = self.params
	local throttle = state.requestedThrottle or state.throttle or 0
	local rpm = state.rpm or 0

	-- Lift-off pops are optional tuning, not a mandatory one-shot on every engine.
	-- Both their chance and size follow the preset's pop/bang settings.
	if self.previousThrottle > 0.3 and throttle < 0.05
		and rpm > (p.idleRpm or 700) * 1.6 then
		local popAmount = clamp(p.pops or 0, 0, 1)
		local popBang = clamp(p.popBang or 0, 0, 1)
		local popChance = clamp(popAmount * 0.55 + popBang * 0.45, 0, 1)
		if popChance > 0 and self.rng:NextNumber() < popChance then
			local popStrength = clamp(0.12 + popAmount * 0.35 + popBang * 0.38, 0, 0.75)
			self:TriggerPop(popStrength)
		end
	end

	local boost = state.boost or 0
	local boostDrop = self.previousBoost - boost
	local throttleLift = self.previousThrottle > 0.30 and throttle < 0.05
	local shiftActive = state.shifting == true
	local shiftStarted = shiftActive and not self.previousShifting
	local boostDumpThreshold = math.max(0.06, (p.boost or 1) * 0.07)
	local separateBoostDump = boostDrop > boostDumpThreshold and self.bovEnvelope < 0.08
	local releaseEvent = throttleLift or ((separateBoostDump or shiftStarted) and self.bovEnvelope < 0.08)
	if p.induction == "turbo" and p.bov ~= "none" and releaseEvent then
		local spool = clamp(math.max(state.turbo or 0, self.soundTurbo or 0, self.bovSpoolHold or 0), 0, 1.2)
		local boostAmount = clamp(self.previousBoost / math.max(0.35, p.boost or 1), 0, 1)
		-- A free-revving turbo may have little manifold boost in neutral. Use
		-- its recently accumulated rotor speed to make the lift event audible.
		if p.bov == "flutter" then
			local spoolReleaseFloor = spool * ((state.gear or 0) <= 0 and 1.0 or 0.22)
			boostAmount = math.max(boostAmount, spoolReleaseFloor)
		end
		-- Shifts vent a little less aggressively than a full pedal lift.
		if shiftStarted and not throttleLift then
			boostAmount *= 0.72
		end
		if boostAmount > 0.04 then
			self.bovEnvelope = math.max(self.bovEnvelope, boostAmount)
			self.bovStart = math.max(0.05, boostAmount)
			self.bovFlow = math.max(self.bovFlow, math.max(0.1, spool))
			self.bovPressure = math.max(self.bovPressure, 1.29 * spool * spool)
			self.bovRev = 0
			self.surgeFade = 0
			self.ventP = self.previousBoost
			self.ventV = 0
			self.jetState = 0
		end
	end

	self.previousThrottle = throttle
	self.previousBoost = boost
	self.previousGear = state.gear or 0
	self.previousShifting = shiftActive
	self.previousSpeed = state.speed or 0
end

local function renderBlock(self, state, frameCount, previousState, alphaStart, alphaEnd, renderBuses)
	assert(type(state) == "table", "RenderBlock expects engine state")
	frameCount = math.floor(clamp(frameCount or 512, 1, 4096))

	local p = self.params
	local sampleRate = self.sampleRate
	local left, right
	local busBuffers
	if renderBuses then
		busBuffers = {
			engineLeft = buffer.create(frameCount * 4),
			engineRight = buffer.create(frameCount * 4),
			exhaustLeft = buffer.create(frameCount * 4),
			exhaustRight = buffer.create(frameCount * 4),
		}
	else
		left = buffer.create(frameCount * 4)
		right = buffer.create(frameCount * 4)
	end
	local fromState = previousState or self.previousState or state
	alphaStart = clamp(alphaStart or 0, 0, 1)
	alphaEnd = clamp(alphaEnd or 1, alphaStart, 1)
	local function mixState(key, fallback)
		local from = fromState[key]
		local to = state[key]
		if type(from) ~= "number" then from = fallback end
		if type(to) ~= "number" then to = fallback end
		return from, to
	end
	local rpmFrom, rpmTo = mixState("rpm", 0)
	local speedFrom, speedTo = mixState("speed", 0)
	local loadFrom, loadTo = mixState("load", 0)
	local boostFrom, boostTo = mixState("boost", 0)
	local turboFrom, turboTo = mixState("turbo", 0)
	local omegaInFrom, omegaInTo = mixState("omegaIn", 0)
	local shaftFrom, shaftTo = mixState("shaftTorque", 0)
	local liftFrom, liftTo = mixState("liftTime", 0)
	local cutBurstFrom, cutBurstTo = mixState("cutBurst", 0)
	local throttleFrom, throttleTo = mixState("requestedThrottle", state.throttle or 0)
	local gearWhine = p.gearWhine or 0
	-- Keep the engine/exhaust balance independent from the cabin/outside mic profile.
	local engineExhaustMix = clamp(
		p.engineExhaustMix ~= nil and p.engineExhaustMix or p.mic or 0.3,
		0, 1
	)
	local body = p.body or 2.5
	local windAmount = p.wind or 1
	local openAir = p.openAir == true
	local banks = p.banks or 1
	local cycle = p.cycle or 720
	-- A small third-order V10 firing harmonic adds a hint of high-rpm scream.
	-- This is a filtered slice of the real header pulses, not a synthetic tone.
	local engineScreamBaseGain = clamp(p.engineScream or 0, 0, 0.35)
	local engineScreamOrderHzPerRpm = (#p.firing / 120) * 3
	local startupConfig = type(p.startup) == "table" and p.startup or {}
	local startupBodyBoost = clamp(tonumber(startupConfig.flareBodyBoost) or 1.30, 1, 1.8)
	local startupIntakeGain = clamp(tonumber(startupConfig.flareIntakeGain) or 1.18, 0, 2)
	local startupEngineGain = clamp(tonumber(startupConfig.flareEngineGain) or 1.05, 0.5, 1.5)
	local startupExhaustGain = clamp(tonumber(startupConfig.flareExhaustGain) or 1.0, 0.5, 1.5)
	local startupPresenceScale = clamp(tonumber(startupConfig.flarePresenceScale) or 0.75, 0, 1)
	local startupScreamScale = clamp(tonumber(startupConfig.flareScreamScale) or 0.12, 0, 1)
	local startupTickScale = clamp(tonumber(startupConfig.flareTickScale) or 0.25, 0, 1)
	local startupExhaustDetailScale = clamp(tonumber(startupConfig.flareExhaustDetailScale) or 0.45, 0, 1)
	local startupExhaustRawnessScale = clamp(tonumber(startupConfig.flareExhaustRawnessScale) or 0.60, 0, 1)
	local engineRawness = clamp(p.engineRawness or 1, 0, 2)
	-- A small shared exhaust-pulse blend helps both spatial buses read as one engine.
	local engineExhaustSync = clamp(p.engineExhaustSync or 0, 0, 0.25)

	if not self.phaseInitialized then
		self.phase = fromState.crankAngle or state.crankAngle or 0
		self.phaseInitialized = true
	end
	self:_CheckEvents(state)

	local muffler = clamp(p.muffler or 0.3, 0, 1)
	local valveOpen = state.valveOpen
	if type(valveOpen) ~= "boolean" then
		valveOpen = p.valve == "open"
			or (p.valve == "auto" and (state.rpm or 0) >= (p.valveRpm or 3500))
	end
	local targetMuffler = valveOpen and muffler or clamp(muffler + 0.55, 0, 1)
	local blockSeconds = frameCount / sampleRate
	self.mufflerState += (targetMuffler - self.mufflerState)
		* (1 - math.exp(-blockSeconds / 0.25))
	for _, chain in ipairs(self.chains) do
		if math.abs(chain.muffler - self.mufflerState) > 0.003 then
			chain.muffler = self.mufflerState
			chain.mufLpCoef = coefficient(sampleRate, 10000 - 7500 * self.mufflerState)
			chain.tail.lpCoef = coefficient(sampleRate, 3600 - 1300 * self.mufflerState)
		end
	end

	local superWhine = p.induction == "super" and (p.whine or 0) > 0
	local turboWhine = p.induction == "turbo" and (p.whine or 0) > 0
	local cabinAmount = clamp(p.cabin or 0, 0, 1)
	local cabinCoef = coefficient(sampleRate, 12000 - 8500 * cabinAmount)
	local cabinMixTarget = clamp(p.cabinMix ~= nil and p.cabinMix or (0.35 * cabinAmount), 0, 0.95)
	local cabinAttackAlpha = 1 - math.exp(-1 / (0.045 * sampleRate))
	local cabinReleaseAlpha = 1 - math.exp(-1 / (0.075 * sampleRate))
	local engineBusTarget = p.engineSoundEnabled == false and 0 or 1
	local exhaustBusTarget = p.exhaustSoundEnabled == false and 0 or 1
	local transmissionBusTarget = p.transmissionSoundEnabled == false and 0 or 1
	local busFadeAlpha = 1 - math.exp(-1 / (0.018 * sampleRate))
	local reportedThrottle = type(state.throttle) == "number" and clamp(state.throttle, 0, 1) or nil

	-- Tuning curves are low-rate controls, not audio-rate signals. Evaluate them
	-- once every 64 samples (about 1.33 ms at 48 kHz), then reuse the results for
	-- the samples between updates. This matches the existing filter-coefficient
	-- update cadence and removes repeated table scans from the 48 kHz hot loop.
	local enginePitchMultiplier = 1
	local exhaustPitchMultiplier = 1
	local engineRpmLevel = 1
	local exhaustRpmLevel = 1
	local exhaustDetailCurveGain = 1
	local engineScreamCurveGain = 1
	local rearEngineFeedBlend = 0

	for sample = 0, frameCount - 1 do
		local alpha = alphaStart + (alphaEnd - alphaStart) * ((sample + 1) / frameCount)
		local rpm = math.max(0, rpmFrom + (rpmTo - rpmFrom) * alpha)
		local startupBlend
		rpm, startupBlend = self.startupSequence:ProcessSample(state, rpm)
		local speed = math.max(0, speedFrom + (speedTo - speedFrom) * alpha)
		local targetLoad = clamp(loadFrom + (loadTo - loadFrom) * alpha, 0, 1)
		local loadTau = targetLoad > self.audioLoad and 0.045 or 0.105
		self.audioLoad += (targetLoad - self.audioLoad)
			* (1 - math.exp(-1 / (loadTau * sampleRate)))
		local load = clamp(self.audioLoad, 0, 1)
		local boost = math.max(0, boostFrom + (boostTo - boostFrom) * alpha)
		local turboTarget = math.max(0, turboFrom + (turboTo - turboFrom) * alpha)
		local turboTau = turboTarget > self.soundTurbo and 0.060 or 0.17
		self.soundTurbo += (turboTarget - self.soundTurbo)
			* (1 - math.exp(-1 / (turboTau * sampleRate)))
		local turbo = self.soundTurbo
		local omegaIn = math.max(0, omegaInFrom + (omegaInTo - omegaInFrom) * alpha)
		local shaftTorque = shaftFrom + (shaftTo - shaftFrom) * alpha
		local liftTime = math.max(0, liftFrom + (liftTo - liftFrom) * alpha)
		local cutBurst = math.max(0, cutBurstFrom + (cutBurstTo - cutBurstFrom) * alpha)
		local throttle = throttleFrom + (throttleTo - throttleFrom) * alpha
		local physicalThrottle = reportedThrottle or throttle
		-- Preserve a short memory of rotor speed across throttle lift. This is
		-- especially important in neutral, where the physics spool can collapse
		-- before the compressor's flutter has finished sounding.
		if physicalThrottle > 0.12 then
			local holdTarget = math.max(turbo, turboTarget)
			if holdTarget > self.bovSpoolHold then
				self.bovSpoolHold += (holdTarget - self.bovSpoolHold)
					* (1 - math.exp(-1 / (0.045 * sampleRate)))
			end
		else
			self.bovSpoolHold *= math.exp(-1 / (0.42 * sampleRate))
		end
		local gear = state.gear or 0
		local gearRatio = gear > 0 and (p.gears[gear] or 1) or 1
		local kmh = speed * 3.6
		local rpmFraction = clamp(rpm / math.max(1, p.redline), 0, 1.5)
		-- Begin the pitch rise only in the upper 40% of the rev range.
		local highRpmPitchBlend = clamp((rpmFraction - 0.60) / 0.40, 0, 1)
		highRpmPitchBlend = highRpmPitchBlend * highRpmPitchBlend
			* (3 - 2 * highRpmPitchBlend)
		if sample % 64 == 0 then
			local legacyPitchMultiplier = 1 + 0.25 * highRpmPitchBlend
			enginePitchMultiplier = clamp(
				sampleRpmCurve(p.enginePitchCurve, rpmFraction, legacyPitchMultiplier), 0.5, 2)
			exhaustPitchMultiplier = clamp(
				sampleRpmCurve(p.exhaustPitchCurve, rpmFraction, legacyPitchMultiplier), 0.5, 2)
			engineRpmLevel = clamp(sampleRpmCurve(p.engineLevelCurve, rpmFraction, 1), 0, 2)
			exhaustRpmLevel = clamp(sampleRpmCurve(p.exhaustLevelCurve, rpmFraction, 1), 0, 2)
			exhaustDetailCurveGain = sampleRpmCurve(p.exhaustDetailCurve, rpmFraction, 1)
			engineScreamCurveGain = sampleRpmCurve(p.engineScreamCurve, rpmFraction, 1)

			local legacyRearFeedBlend = clamp((rpmFraction - 0.30) / 0.70, 0, 1)
			legacyRearFeedBlend = legacyRearFeedBlend * legacyRearFeedBlend
				* (3 - 2 * legacyRearFeedBlend)
			rearEngineFeedBlend = clamp(
				sampleRpmCurve(p.rearEngineFeedCurve, rpmFraction, legacyRearFeedBlend), 0, 1.25)

			-- Pipe delay retuning is also a control-rate operation, not a per-sample
			-- operation. The 64-sample cadence is already faster than the UI needs.
			local exhaustDelayScale = 1 / exhaustPitchMultiplier
			for _, chain in ipairs(self.chains) do
				chain.collector.delay = chain.collectorBaseDelay * exhaustDelayScale
				chain.chamber.delay = chain.chamberBaseDelay * exhaustDelayScale
				chain.tail.delay = chain.tailBaseDelay * exhaustDelayScale
			end

			-- Update the exhaust brightness filters on this same control tick.
			local exhaustBrightnessBlend = clamp((rpmFraction - 0.48) / 0.52, 0, 1)
			exhaustBrightnessBlend = exhaustBrightnessBlend * exhaustBrightnessBlend
				* (3 - 2 * exhaustBrightnessBlend)
			local exhaustAirCutoff = 3150 + 2100 * exhaustBrightnessBlend
			for _, chain in ipairs(self.chains) do
				chain.airCoef = coefficient(sampleRate, exhaustAirCutoff)
				local tailBaseCutoff = 3600 - 1300 * chain.muffler
				chain.tail.lpCoef = coefficient(sampleRate,
					tailBaseCutoff + 2100 * exhaustBrightnessBlend)
			end
		end
		local boostWhine = 0
		local superGulp = 0
		local noise = self.rng:NextNumber(-1, 1)
		local pinkNoise = nextPinkNoise(self)
		self.audioTime += 1 / sampleRate
		local crankRpmForPhase = rpm
		local starterConfig = p.starter
		if state.starter == true and type(starterConfig) == "table" and starterConfig.enabled ~= false then
			if crankRpmForPhase < (tonumber(starterConfig.minimumTelemetryRpm) or 60) then
				crankRpmForPhase = tonumber(starterConfig.nominalCrankRpm) or 190
			end
			crankRpmForPhase = clamp(
				crankRpmForPhase,
				tonumber(starterConfig.minimumCrankRpm) or 120,
				tonumber(starterConfig.maximumCrankRpm) or 280
			)
		end
		local crankStep = crankRpmForPhase * 6 / sampleRate
		self.phase += crankStep
		-- Combustion starts only after the runtime reports a caught/running engine.
		-- Cranking compression and electric starter texture are handled separately.
		local runningTarget = state.running and 1 or 0
		local runningTau = runningTarget > self.runningMix and 0.025 or 0.14
		self.runningMix += (runningTarget - self.runningMix)
			* (1 - math.exp(-1 / (runningTau * sampleRate)))

		-- The LFA reference and the other presets share a combustion-pressure source.
		-- Every cylinder has its own phase, pressure envelope and tiny timing/energy variation.
		local bank0, bank1 = 0, 0
		local pressureRumble = 0
		local intakeTone = 0
		local effectiveLoad = 0.3 + 0.7 * load
		local idleRpm = p.idleRpm or 700
		local closedThrottle = clamp((0.10 - throttle) / 0.10, 0, 1)
		local overrunAmount = closedThrottle
			* clamp((rpm - idleRpm * 1.25) / (idleRpm * 0.55), 0, 1)
		-- Fuel-cut reduces combustion and intake energy, while mechanical pumping
		-- still leaves a softer low-frequency deceleration texture.
		local combustionLoad = effectiveLoad * (1 - 0.94 * overrunAmount)
		local mechanicalLoad = effectiveLoad * (1 - 0.52 * overrunAmount)
		local intakeLoad = effectiveLoad * (1 - 0.85 * overrunAmount)
		local rpmTexture = clamp(rpm / 2500, 0, 1)
		local hiCam = state.hiCam == true
		local pressureStart = hiCam and 112 or 135
		local camShift = hiCam and 18 or 0
		local camScale = hiCam and 1.7 or 1
		local phaseScale = 720 / math.max(720, cycle)
		local blowdownAmount = clamp((p.blowdownSharp or 0)
			* clamp((load - 0.12) / 0.88, 0, 1), 0, 1)
		local pulseRise = math.min(
			14 / (1 + 1.33 * blowdownAmount),
			0.006 * math.max(300, rpm) / (1 + 2 * blowdownAmount)
		)
		local crackStrength = 3 * math.sqrt(blowdownAmount)
		local overrun = overrunAmount > 0.88
		local idleRoughness = clamp(p.idleRough or 1, 0, 3)
		local camOverlap = clamp(p.camOverlap or 0, 0, 1)

		for index, event in ipairs(p.firing) do
			local cylinderPhase = ((self.phase - (event.angle or 0)) % cycle) * phaseScale
			local previousCylinderPhase = self.prevPsi[index] or cylinderPhase
			self.prevPsi[index] = cylinderPhase
			local phaseSine = math.sin(cylinderPhase * PI / 180)

			-- A firing event only injects pressure at the actual crank-phase wrap.
			-- The exhaust pressure then develops over the next ~135 crank degrees.
			if cylinderPhase < previousCylinderPhase - 360 then
				self.evoJit[index] = self.rng:NextNumber(0, 3)
				local shouldFire = state.running == true and state.cut ~= true
				-- Real overrun fuel-cut is consistent, not a random 70% misfire.
				-- Sparse afterfire is handled separately by the preset-controlled pop model.
				if overrun then
					shouldFire = false
				end
				local idleMissChance = camOverlap * (1 - load)
					* (rpm < (p.idleRpm or 700) * 1.25 and 0.04 or 0.008)
				if shouldFire and self.rng:NextNumber() < idleMissChance then
					shouldFire = false
				end

				if shouldFire then
					local variation = 0.08 + 0.22 * idleRoughness
						* (1 - load) * (1 - load) + 0.5 * (1 - self.runningMix)
					local pressure = combustionLoad * (0.35 + 0.65 * self.runningMix)
					self.p0[index] = pressure
						* (1 + variation * self.rng:NextNumber(-1, 1))
				else
					self.p0[index] = 0
				end
			end

			local jitter = self.evoJit[index] or 0
			if previousCylinderPhase < pressureStart + jitter
				and cylinderPhase >= pressureStart + jitter then
				if self.p0[index] > 0 then
					self.pe[index] = self.p0[index] * pressureProfile(pressureStart)
				else
					self.pe[index] = -0.02 * (1 - 0.6 * effectiveLoad)
				end
				self.crack[index] = crackStrength * self.pe[index]
				self.tick += 0.5
			end

			local envelope = pressureEnvelope(cylinderPhase - jitter, pulseRise, pressureStart)
			local pressurePulse = self.pe[index] * envelope
			self.pe[index] -= pressurePulse * self.kBlow

			local pistonPulse = 0
			if cylinderPhase > 180 and cylinderPhase < 360 then
				pistonPulse = envelope * (-phaseSine)
					* (0.004 + 0.01 * mechanicalLoad) * rpmTexture
			end

			local excitation = pressurePulse + pistonPulse + self.crack[index] * envelope
			self.crack[index] *= self.crackDecay
			excitation += self.rng:NextNumber(-1, 1) * envelope
				* (pressurePulse * 0.22 + 3e-4 * combustionLoad * rpmTexture)

			local headerOut = delayProcess(self.headers[index], excitation * 9)
			local bank = (event.collector ~= nil and event.collector or event.bank or 0) + 1
			if bank <= 1 then
				bank0 += headerOut
			else
				bank1 += headerOut
			end

			-- A low-order pressure contribution supplies engine-body weight; this is
			-- driven by the running engine's cylinder pressure, not a constant bass
			-- oscillator. With the engine off the pre-ignition baseline stays quiet;
			-- cranking texture comes from StarterMotor rather than false combustion.
			if state.running == true then
				if cylinderPhase < 180 then
					pressureRumble += self.p0[index] * pressureProfile(cylinderPhase)
				end
				if cylinderPhase >= 540 then
					pressureRumble += 0.3 * mechanicalLoad
						* pressureProfile(720 - cylinderPhase)
				end
			end

			-- Intake resonance follows cylinder phase and engine speed. The filter
			-- below adds a broad acoustic formant instead of a fixed sine tone.
			local intakeStart = 345 - camShift * 0.7
			local intakeEnd = 600 + camShift * 0.7
			intakeTone += raisedSineWindow(cylinderPhase, intakeStart, intakeEnd)
				* math.max(0, phaseSine) * intakeLoad * rpmTexture * camScale
		end

		self.tick *= self.tickDecay

		local rawHeaderLeft = bank0
		local rawHeaderRight = banks > 1 and bank1 or bank0
		local bodySource = rawHeaderLeft + rawHeaderRight
		local headerLeft = rawHeaderLeft
		local headerRight = rawHeaderRight

		-- Turbochargers attenuate the exhaust runner signal, but should not create
		-- a permanent, high-frequency noise layer across the engine sound.
		if p.induction == "turbo" then
			if banks > 1 then
				self.turboLp[1] += self.turboLpCoef * (headerLeft - self.turboLp[1])
				self.turboLp[2] += self.turboLpCoef * (headerRight - self.turboLp[2])
				headerLeft = self.turboLp[1] * 0.55
				headerRight = self.turboLp[2] * 0.55
			else
				self.turboLp[1] += self.turboLpCoef * (bodySource - self.turboLp[1])
				headerLeft = self.turboLp[1] * 0.45
				headerRight = headerLeft
			end
		end

		-- Blend a broad upper band from the exhaust's own pulse spectrum as the
		-- V10 crosses into its midrange howl, with the most detail near redline.
		local exhaustDetailBlend = clamp((rpmFraction - 0.45) / 0.55, 0, 1)
		exhaustDetailBlend = exhaustDetailBlend * exhaustDetailBlend
			* (3 - 2 * exhaustDetailBlend)
		exhaustDetailBlend *= 1 - (1 - startupExhaustDetailScale) * startupBlend
		local exhaustDetailGain = clamp((p.exhaustDetail or 1) * exhaustDetailCurveGain, 0, 2)
		local exhaustRawness = clamp(p.exhaustRaw or 0, 0, 2)
		exhaustRawness *= 1 - (1 - startupExhaustRawnessScale) * startupBlend
		local liveChamberGain = clamp(p.chamberGain or 0.5, 0, 2)
		-- Both exhaust banks follow the same live pitch and tone controls.
		local exhaustL = processExhaust(self.chains[1], headerLeft, load,
			exhaustDetailBlend, sampleRate, exhaustRawness, exhaustDetailGain, liveChamberGain)
		local exhaustR = processExhaust(self.chains[2], headerRight, load,
			exhaustDetailBlend, sampleRate, exhaustRawness, exhaustDetailGain, liveChamberGain)

		-- Match the reference radiation point: body coloration comes from the
		-- same header signal after turbo attenuation, not the raw unfiltered pulses.
		bodySource = headerLeft + headerRight

		-- Keep the lower body resonance from the cylinder pressure waveform.
		self.blockLp += self.blockLpCoef * (pressureRumble - self.blockLp)
		self.bodyLp[1] += self.bodyLpCoef[1] * (bodySource - self.bodyLp[1])
		self.bodyLp[2] += self.bodyLpCoef[2] * (self.bodyLp[1] - self.bodyLp[2])
		local bodyOut = self.bodyLp[2] * (0.55 * body)
			* (1 + (startupBodyBoost - 1) * startupBlend)

		-- Engine-bay microphone: retain a restrained midrange slice of the actual
		-- cylinder/header pulses before the exhaust tubes colour them. This gives
		-- the intake/engine source a real V10 firing texture instead of only low rumble.
		self.enginePresenceCounter += 1
		local enginePresenceTargetHz = clamp(380 + rpm * 0.075, 420, 1150)
		if self.enginePresenceCounter % 64 == 1
			or math.abs(enginePresenceTargetHz - self.enginePresenceHz) > 85 then
			self.enginePresenceHz += (enginePresenceTargetHz - self.enginePresenceHz) * 0.35
			setBandpass(self.enginePresenceFilter, sampleRate, self.enginePresenceHz, 0.9)
		end
		local enginePresence = processBiquad(self.enginePresenceFilter, bodySource)

		-- Bring out a little third firing-order energy as the LFA approaches redline.
		-- The narrow, RPM-tracking band keeps the engine's existing character intact.
		local engineScreamGain = clamp(
			engineScreamBaseGain * engineScreamCurveGain, 0, 0.60)
			* (1 - (1 - startupScreamScale) * startupBlend)
		local engineScreamSignal = 0
		if engineScreamGain > 0 then
			self.engineScreamCounter += 1
			-- Its center frequency follows the live engine-pitch RPM curve.
			local screamTargetHz = clamp(rpm * engineScreamOrderHzPerRpm * enginePitchMultiplier, 650, 4000)
			if self.engineScreamCounter % 64 == 1
				or math.abs(screamTargetHz - self.engineScreamHz) > 90 then
				self.engineScreamHz += (screamTargetHz - self.engineScreamHz) * 0.28
				setBandpass(self.engineScreamFilter, sampleRate, self.engineScreamHz, 1.25)
			end
			local screamRpmBlend = clamp((rpmFraction - 0.25) / 0.75, 0, 1)
			engineScreamSignal = processBiquad(self.engineScreamFilter, bodySource) * screamRpmBlend
		end

		-- A broad intake formant sweeps from bass/midrange to a clearer wail as rpm rises.
		-- High-redline engines naturally reach a higher formant; low-revving engines do not.
		self.intakeCounter += 1
		local redline = math.max(1800, p.redline or 6800)
		local highRevFactor = clamp((redline - 2500) / 6500, 0, 1)
		local topFormantHz = clamp(360 + (redline - 4000) * 0.05, 380, 850)
		local rpmPosition = clamp(rpm / redline, 0, 1)
		local targetFormantHz = (210
			+ (topFormantHz - 210) * math.pow(rpmPosition, 1.2))
			* enginePitchMultiplier
		if self.intakeCounter % 64 == 1
			or math.abs(targetFormantHz - self.intakeFormantHz) > 45 then
			self.intakeFormantHz += (targetFormantHz - self.intakeFormantHz) * 0.35
			setBandpass(self.intakeFormant, sampleRate, self.intakeFormantHz, 1.35)
		end

		local intakeNoise = noise * intakeTone
			* (0.12 + 0.14 * math.sqrt(load))
		self.intakeLp += self.intakeLpCoef * (intakeNoise - self.intakeLp)
		local intakeTube = delayProcess(self.intakeLine, self.intakeLp) + self.intakeLp
		local intakeResonance = processBiquad(self.intakeFormant, intakeTube)
		local defaultIntakeResonance = 0.24 + 0.28 * highRevFactor
		local intakeResonanceGain = clamp(p.intakeResonance or defaultIntakeResonance, 0, 1.5)
		local intake = intakeTube * 0.055 + intakeResonance * intakeResonanceGain * 0.11


		-- Procedural afterfire transient with crack, hiss and low thump components.
		local popNoise = self.rng:NextNumber(-1, 1)
		self.popLow += self.popLowCoef * (popNoise - self.popLow)
		local pop = (popNoise - self.popLow) * self.popEnvelope * 0.035
		self.popEnvelope *= math.exp(-1 / (0.014 * sampleRate))
		self.popThumpEnvelope *= math.exp(-1 / (0.032 * sampleRate))
		-- Low thump is coloured noise, not a fixed 55-105 Hz oscillator.
		pop += self.popLow * self.popThumpEnvelope * 0.30
		for voiceIndex = #self.popVoices, 1, -1 do
			local voice = self.popVoices[voiceIndex]
			if voice.wait > 0 then
				voice.wait -= 1
			else
				if not voice.started then
					voice.fast = voice.amplitude
					voice.slow = voice.amplitude
					voice.hiss = voice.hissAmplitude
					voice.started = true
				end
				voice.fast *= voice.fastDecay
				voice.slow *= voice.slowDecay
				voice.hiss *= voice.hissDecay
				pop += voice.fast - voice.slow + voice.hiss * popNoise * 0.35
				voice.age += 1
				if voice.age > sampleRate * 0.09 or (voice.fast + voice.slow + voice.hiss) < 0.00001 then
					table.remove(self.popVoices, voiceIndex)
				end
			end
		end

		-- Induction tone and compressor airflow are separate voices.
		-- The airflow bed runs on every turbo preset; p.whine enables the pitched whistle.
		boostWhine = 0
		if superWhine then
			-- A belt-driven twin-screw follows crank speed directly: no turbo-style spool lag.
			local rpmFraction = clamp(rpm / math.max(1, p.redline), 0, 1.25)
			local targetHz = rpm / 60
				* (p.superchargerDriveRatio or 2.8)
				* (p.superchargerLobeOrder or 4)
				* (p.whinePitch or 1)
			-- Keep older supercharger presets on their existing pitch contour. The
			-- Hellcat opts into the mechanically linear crank/RPM relationship.
			if p.superchargerLinearPitch ~= true then
				local pitchDip = 1 - 0.095 * math.exp(-((rpmFraction - 0.48) / 0.17) ^ 2)
				local pitchRise = 1 + 0.045 * rpmFraction
				targetHz *= pitchDip * pitchRise
			end
			local phaseStep = targetHz / sampleRate
			self.superWhinePhase += phaseStep
			if self.superWhinePhase >= 1 then
				self.superWhinePhase -= math.floor(self.superWhinePhase)
			end
			self.superWhinePhase2 += phaseStep * 1.004
			if self.superWhinePhase2 >= 1 then
				self.superWhinePhase2 -= math.floor(self.superWhinePhase2)
			end

			-- The Hellcat bypass closes with throttle. Drive this envelope from the
			-- actual smoothed throttle, rather than adding another slow load filter.
			local whineLoadTarget = p.superchargerThrottleDriven == true and physicalThrottle or load
			local whineAttack = p.superchargerAttack or 0.025
			local whineRelease = p.superchargerRelease or 0.085
			local whineLoadTau = whineLoadTarget > self.superWhineLoad
				and whineAttack or whineRelease
			self.superWhineLoad += (whineLoadTarget - self.superWhineLoad)
				* (1 - math.exp(-1 / (whineLoadTau * sampleRate)))
			local mechanicalLoad = clamp(self.superWhineLoad, 0, 1)

			local phase = self.superWhinePhase * TAU
			local phase2 = self.superWhinePhase2 * TAU
			local harmonicLift = clamp(p.superchargerHarmonicGain or 0, 0, 1.5)
			local superWave = math.sin(phase)
				+ mechanicalLoad * (
					0.60 * math.sin(phase2 * 2)
					+ 0.35 * math.sin(phase * 3)
					+ 0.25 * math.sin(phase2 * 4)
					+ 0.08 * math.sin(phase * 5 + 0.18)
					-- Extra upper rotor/mesh harmonics give the loaded Hellcat its
					-- sharper metallic 2-5 kHz scream without making idle tonal.
					+ harmonicLift * (
						0.34 * math.sin(phase * 3 + 0.03)
						+ 0.28 * math.sin(phase2 * 4 + 0.08)
						+ 0.18 * math.sin(phase * 5 + 0.18)
						+ 0.12 * math.sin(phase2 * 6 + 0.25)
					)
				)

			-- A throttle stab closes the bypass and produces a short intake gulp
			-- plus a restrained low rotor/belt bump.
			local throttleRise = math.max(0, physicalThrottle - self.superLastThrottle)
			if throttleRise > (p.superchargerTipInThreshold or 0.025) then
				local tipIn = clamp(throttleRise * (p.superchargerTipInScale or 3), 0, 1)
				self.superBumpEnvelope = math.max(self.superBumpEnvelope, tipIn)
				self.superGulpEnvelope = math.max(self.superGulpEnvelope, tipIn)
			end
			self.superLastThrottle = physicalThrottle

			local bumpHz = 150 + 0.035 * rpm
			self.superBumpPhase += bumpHz / sampleRate
			if self.superBumpPhase >= 1 then
				self.superBumpPhase -= math.floor(self.superBumpPhase)
			end
			local bump = math.sin(self.superBumpPhase * TAU) * self.superBumpEnvelope
			self.superBumpEnvelope *= math.exp(-1 / (0.075 * sampleRate))

			-- Band-limit white noise into a brief suction/air gulp on tip-in.
			if (p.superchargerGulp or 0) > 0 then
				self.superGulpLow += self.superGulpLowCoef * (noise - self.superGulpLow)
				self.superGulpHigh += self.superGulpHighCoef * (noise - self.superGulpHigh)
				self.superGulpEnvelope *= math.exp(-1
					/ ((p.superchargerGulpRelease or 0.055) * sampleRate))
				superGulp = (self.superGulpHigh - self.superGulpLow)
					* self.superGulpEnvelope * p.superchargerGulp
			end

			local engineRunningTarget = state.running == false and 0 or 1
			self.superWhineDriven += (engineRunningTarget - self.superWhineDriven)
				* (1 - math.exp(-1 / (0.15 * sampleRate)))
			local rpmExponent = p.superchargerRpmExponent or 1.8
			local rpmMix = math.pow(math.min(1, rpmFraction * 1.1), rpmExponent)
			local loadFloor = clamp(p.superchargerLoadFloor or 0.06, 0, 1)
			local loadExponent = p.superchargerLoadExponent or 0.72
			local loadMix = loadFloor + (1 - loadFloor)
				* math.pow(mechanicalLoad, loadExponent)
			local rpmContour = p.superchargerLinearPitch == true
				and 1 or (0.78 + 0.12 * math.cos(rpmFraction * TAU * 1.2))
			local superGain = (p.whine or 0) * (p.superchargerGain or 0.16)
				* self.superWhineDriven * loadMix * rpmMix * rpmContour
			local bumpGain = p.superchargerBumpGain or 0
			boostWhine = superWave * superGain
				+ bump * (superGain * 0.30 + bumpGain * self.superWhineDriven)
			superGulp *= self.superWhineDriven
		end

		if p.induction == "turbo" then
			-- The reference worklet uses one low-passed airflow voice, not a stack
			-- of high-band filtered noise. Keep it about 40% below its reference gain.
			self.whooshLp += 0.25 * (noise - self.whooshLp)
			local flutterActivity = 0
			if p.bov == "flutter" and self.bovEnvelope > 0.002 then
				flutterActivity = clamp(
					self.bovEnvelope / math.max(0.05, self.bovStart), 0, 1
				)
			end
			local airflowDuckTau = flutterActivity > self.turboAirflowDuck and 0.012 or 0.075
			self.turboAirflowDuck += (flutterActivity - self.turboAirflowDuck)
				* (1 - math.exp(-1 / (airflowDuckTau * sampleRate)))
			local airflowBlend = 1 - 0.28 * self.turboAirflowDuck
			local airflowPressure = 0.3 + 0.7 * math.min(1, load * 1.5)
			local compressorAirflow = self.whooshLp
				* airflowPressure * turbo * turbo * 0.036 * airflowBlend
			boostWhine += compressorAirflow

			-- Follow the reference compressor speed curve, but retain the quieter
			-- whistle gain so the engine remains the dominant sound.
			if turboWhine and turbo > 0.015 then
				local targetWhineHz = (200 + 3200 * turbo) * (p.whinePitch or 1)
				self.turboWhineHz += (targetWhineHz - self.turboWhineHz)
					* (1 - math.exp(-1 / (0.055 * sampleRate)))
				self.turboPhase += self.turboWhineHz / sampleRate
				if self.turboPhase >= 1 then
					self.turboPhase -= math.floor(self.turboPhase)
				end
				local phase = self.turboPhase * TAU
				boostWhine += (math.sin(phase) + 0.3 * math.sin(phase * 2))
					* (p.whine or 0) * turbo * turbo * 0.0025
			end
		end

		local bov = 0
		if p.induction == "turbo" and self.bovEnvelope > 0.002 then
			local spool = clamp(turbo, 0, 1.2)
			if p.bov == "flutter" then
				-- Direct port of the reference worklet's compressor pressure/flow oscillator.
				-- flRate controls the pressure/flow dynamics; it is not the audible pulse pitch.
				local flowScale = clamp(math.max(spool, self.bovSpoolHold or 0), 0, 1.2)
				local halfFlow = 0.5 * flowScale + 0.02
				local pressureForce = 0.6 * flowScale * flowScale
				local spring = 0.15 * flowScale * flowScale
				local flowRatio = self.bovFlow / halfFlow - 1
				local flowCurve
				if self.bovFlow >= 0 then
					flowCurve = spring + pressureForce
						* (1 + 1.5 * flowRatio - 0.5 * flowRatio * flowRatio * flowRatio)
				else
					local ratio = self.bovFlow / halfFlow
					flowCurve = spring + 0.5 * pressureForce * ratio * ratio
				end

				local flowScaleFactor = 1.5 * (0.5 + 0.5 * flowScale)
				local flowStepSize = TAU * (p.flRate or 14) * 1.25
					* (0.35 + 0.65 * flowScale) / sampleRate
				local damping = (0.06 + 3 * load) * math.sqrt(math.max(0, self.bovPressure))
				local pressureStep = flowScaleFactor * (flowCurve - self.bovPressure) * flowStepSize
				local flowStep = (self.bovFlow - damping) / flowScaleFactor * flowStepSize
				self.bovFlow = clamp(self.bovFlow + pressureStep, -3, 3)
				self.bovPressure = clamp(self.bovPressure + flowStep, -0.5, 3)

				local negativeFlow = math.max(0, -self.bovFlow)
				local positiveFlow = math.max(0, self.bovFlow)
				local revTau = negativeFlow > self.bovRev and 0.009 or 0.014
				self.bovRev += (negativeFlow - self.bovRev)
					* (1 - math.exp(-1 / (revTau * sampleRate)))

				-- Follow the actual pedal command for release fade. Load is block-interpolated,
				-- so it can still contain pre-lift values at the start of this audio block.
				local stillReleasing = throttle > 0.2
				local fadeTau = stillReleasing and 0.06 or 0.01
				local fadeTarget = stillReleasing and 0 or 1
				self.surgeFade += (fadeTarget - self.surgeFade)
					* (1 - math.exp(-1 / (fadeTau * sampleRate)))

				local pressureMix = 0.3 + 0.7 * math.min(1, load * 1.5)
				local surgeTarget = 0.35 + self.bovRev + positiveFlow * 0.3
				pressureMix += (surgeTarget - pressureMix) * self.surgeFade

				self.bovFilterCounter += 1
				local flutterHz = (p.flPitch or 650) * (0.3 + 0.7 * flowScale)
				if self.bovFilterCounter % 64 == 1 then
					setBandpass(self.bovBp, sampleRate, flutterHz, 5.0)
					setBandpass(self.bovBp2, sampleRate,
						clamp(p.flPitchEnd or 130, 70, 700), 4.0)
				end

				-- This phase-continuous harmonic waveform is the actual stutter sound.
				-- Its amplitude follows reverse compressor flow, not a gated random-noise pulse.
				self.surgePhase += flutterHz / sampleRate
				if self.surgePhase >= 1 then
					self.surgePhase -= math.floor(self.surgePhase)
				end
				local flutterPhase = self.surgePhase * TAU
				local flutterWave = math.sin(flutterPhase)
					+ 0.45 * math.sin(flutterPhase * 2)
					+ 0.20 * math.sin(flutterPhase * 3)
					+ 0.10 * math.sin(flutterPhase * 4)

				local ventBase = (self.whooshLp * 0.6
					+ flutterWave * 0.25 * self.bovRev)
					* pressureMix * flowScale * flowScale
				local filteredVent = processBiquad(self.bovBp, ventBase) * 4.0
				local ventHiss = (noise - self.whooshLp) * pressureMix
					* flowScale * flowScale * 0.6 * (p.flHiss or 0.6)
				local ventTail = processBiquad(self.bovBp2,
					math.max(0, -flowStep) * 25 * flowScale)
				-- Keep the release alive through the block boundary, then let its
				-- own preset duration shape the audible flutter tail.
				local flutterEnvelope = clamp(
					self.bovEnvelope / math.max(0.05, self.bovStart), 0, 1
				)
				local neutralFlutterGain = gear <= 0 and 1.45 or 1.0
				bov = (filteredVent + ventHiss + ventTail)
					* math.min(1, self.bovStart / 0.6) * 1.8 * neutralFlutterGain
					* self.surgeFade * flutterEnvelope * (p.flLevel or 0.5)
				local flutterDuration = math.max(0.12, p.flDur or 0.34)
				self.bovEnvelope *= math.exp(-1 / (flutterDuration * sampleRate))
			else
				-- Vent-style valves use a decaying pressure reservoir and broad airflow noise.
				self.ventP = math.max(0, self.ventP - (0.5 + 2.5 * load) / sampleRate)
				local openTarget = physicalThrottle < 0.12 and self.ventP > 0.04 and 1 or 0
				local openTau = openTarget > self.ventV and 0.025 or 0.05
				self.ventV += (openTarget - self.ventV)
					* (1 - math.exp(-1 / (openTau * sampleRate)))
				local jet = self.ventV * math.pow(math.max(0, self.ventP), 0.75)
				self.jetState += (jet - self.jetState)
					* (1 - math.exp(-1 / (0.004 * sampleRate)))
				self.bovFilterCounter += 1
				if self.bovFilterCounter % 64 == 1 then
					setBandpass(self.bovBp, sampleRate,
						clamp(850 + 2800 * math.sqrt(math.min(1, self.ventP / math.max(0.1, p.boost or 1))), 450, 3400), 0.9)
				end
				-- A slightly warmer, less steamy vent hiss; keep this secondary change modest.
				bov = (processBiquad(self.bovBp, noise) * 1.85
					+ (noise - self.whooshLp) * 0.27) * self.jetState * 0.62 * (p.flLevel or 0.5)
			end
			-- Vent-style releases use their own decay. Compressor flutter has a
			-- bounded release envelope, so a pre-lift audio sample cannot erase it.
			if p.bov == "flutter" then
				if self.bovEnvelope < 0.01 then
					self.bovEnvelope = 0
					self.bovFlow = 0
					self.bovPressure = 0
					self.bovRev = 0
				end
			else
				local releaseEnvelope = clamp(
					self.bovEnvelope / math.max(0.05, self.bovStart), 0, 1
				)
				bov *= releaseEnvelope
				self.bovEnvelope *= math.exp(-1 / (0.24 * sampleRate))
				if self.bovEnvelope < 0.01 then
					self.bovEnvelope = 0
					self.ventP = 0
					self.ventV = 0
					self.jetState = 0
				end
			end
		end

		-- Straight-cut gearbox whine: keep one continuous shaft-linked voice,
		-- with a very lightly detuned layer for a less synthetic, less brittle tone.
		local gearTone = 0
		local targetGearWhineMix = 0
		local gearCount = type(p.gears) == "table" and #p.gears or 1
		local gearPosition = gearCount > 1
			and clamp((gear - 1) / (gearCount - 1), 0, 1) or 0
		local targetGearGain = gear > 0
			and (0.22 + 0.78 * math.pow(gearPosition, 1.15)) or 0.22

		-- A road-speed gate prevents a gearbox tone from leaking into idle,
		-- even when the transmission is in first gear with the clutch engaged.
		if gearWhine > 0 and gear > 0 and omegaIn > 1 and kmh > 2 then
			local outputHz = (omegaIn / gearRatio) / TAU
			local inputHz = omegaIn / TAU
			local order = (p.gearWhineTeeth and p.gearWhineTeeth[gear])
				or p.gearWhineOrder or 11
			local inputOrder = p.gearWhineOrderIn or 23
			local meshHz = outputHz * order
			local inputMeshHz = inputHz * inputOrder
			local inputShare = clamp(p.gearWhineIn or 0.3, 0, 1)
			local sourceHz = meshHz * (1 - 0.25 * inputShare)
				+ inputMeshHz * (0.25 * inputShare)
			-- Keep the last accepted pitch range; smooth the transitions across RPM and shifts.
			local targetHz = clamp(760 + math.sqrt(math.max(0, sourceHz)) * 28, 900, 2400)
			self.gearWhineHz += (targetHz - self.gearWhineHz)
				* (1 - math.exp(-1 / (0.045 * sampleRate)))
			self.gearWhineCounter += 1
			if self.gearWhineCounter % 64 == 1 then
				setBandpass(self.gearWhineFilter, sampleRate, self.gearWhineHz, 2.0)
			end

			self.gearWhinePhase += self.gearWhineHz / sampleRate
			if self.gearWhinePhase >= 1 then
				self.gearWhinePhase -= math.floor(self.gearWhinePhase)
			end
			-- Keep one phase-continuous oscillator. The former detuned duplicate
			-- produced a repeating beat/pulse that sounded like a pitch-loop artifact.
			local phase = self.gearWhinePhase * TAU
			local meshTone = math.sin(phase)
			local meshHarmonic = math.sin(phase * 2 + 0.13)
			local gearNoise = processBiquad(self.gearWhineFilter, pinkNoise)
			local torqueFactor = clamp(math.abs(shaftTorque) / math.max(1, p.peakTorque), 0, 1.5)
			local loadMix = 0.55 + 0.45 * clamp(torqueFactor, 0, 1)
			-- Use vehicle road speed for fade-in; engine RPM alone caused audible whine at idle.
			targetGearWhineMix = clamp((kmh - 2) / 13, 0, 1)
			gearTone = gearWhine * loadMix
				* (gearNoise * (0.045 + 0.012 * inputShare)
					+ meshTone * (0.22 + 0.08 * inputShare)
					+ meshHarmonic * (0.018 + 0.008 * inputShare))
		end

		local gearMixTau = targetGearWhineMix > self.gearWhineMix and 0.055 or 0.14
		self.gearWhineMix += (targetGearWhineMix - self.gearWhineMix)
			* (1 - math.exp(-1 / (gearMixTau * sampleRate)))
		local gearGainTau = targetGearGain > self.gearWhineGearGain and 0.10 or 0.16
		self.gearWhineGearGain += (targetGearGain - self.gearWhineGearGain)
			* (1 - math.exp(-1 / (gearGainTau * sampleRate)))
		-- Lower overall level; first gear is deliberately much quieter than the top gear.
		gearTone *= self.gearWhineMix * self.gearWhineGearGain * 0.52
		local ersTone = 0
		if (p.mguk or 0) > 0 then
			local ersFrequency = rpm * 0.16
			self.ersPhase = (self.ersPhase or 0) + ersFrequency / sampleRate
			if self.ersPhase >= 1 then self.ersPhase -= 1 end
			local ersLoad = load > 0.5 and load * load or 0.03
			ersTone = (math.sin(self.ersPhase * TAU) + 0.12 * math.sin(self.ersPhase * TAU * 2))
				* p.mguk * ersLoad * math.min(1, rpmFraction * 1.5) * 0.022
		end

		-- Speed-reactive wind and tyre model ported from the worklet's pink-noise path.
		local windLeft = 0
		local windRight = 0
		local tyre = 0
		if windAmount > 0 and speed > 0.5 then
			local h = kmh
			self.windCounter += 1
			if (self.windCounter % 64) == 1 then
				local d = 64 / sampleRate
				local mods = self.windMods
				mods.wk0 += (self.rng:NextNumber(-1, 1) - mods.wk0) * d / 0.35
				mods.wk1 += (self.rng:NextNumber(-1, 1) - mods.wk1) * d / 0.8
				mods.wk2 += (self.rng:NextNumber(-1, 1) - mods.wk2) * d / 1.6
				mods.wkA += (self.rng:NextNumber(-1, 1) - mods.wkA) * d / 0.5
				mods.wkL += (self.rng:NextNumber(-1, 1) - mods.wkL) * d / 0.9
				mods.wkR += (self.rng:NextNumber(-1, 1) - mods.wkR) * d / 0.9
				self.gust = math.max(0, self.gust * (1 - d / 0.6))
				if self.rng:NextNumber(-1, 1) > (0.985 - 0.01 * math.min(1, h / 200)) then
					self.gust = math.min(1, self.gust + 0.5 + 0.5 * math.abs(self.rng:NextNumber(-1, 1)))
				end

				local speedScale = math.sqrt(math.max(0.2, h / 120))
				local lowHz = clamp(170 * speedScale * (1 + 0.18 * mods.wk2), 100, 600)
				local midHz = clamp(520 * speedScale * (1 + 0.22 * mods.wk1), 250, 1600)
				local highHz = clamp(1250 * speedScale * (1 + 0.3 * mods.wk0 + 0.15 * self.gust), 500, 4200)
				setBandpass(self.windLoFilter, sampleRate, lowHz, 2.2)
				setBandpass(self.windMidFilter, sampleRate, midHz, 3.5)
				setBandpass(self.windHiFilter, sampleRate, highHz, 6)
				setBandpass(self.windGlassFilter, sampleRate, 240 + 60 * mods.wk2, 1.8)
				setBandpass(self.tyreFilter, sampleRate, clamp(110 + 1.2 * h, 110, 420), 1.2)
			end

			local mods = self.windMods
			local low = processBiquad(self.windLoFilter, pinkNoise)
			local mid = processBiquad(self.windMidFilter, pinkNoise)
			local high = processBiquad(self.windHiFilter, pinkNoise)
			local windMix = windAmount * math.pow(math.min(1, h / 320), 3)
				* (0.75 + 0.25 * mods.wkA + 0.6 * self.gust)
			local windCore
			if openAir then
				self.windRum += (pinkNoise - self.windRum) * 0.012
				local rumble = tanh(self.windRum * 6) * 0.5
				windCore = (low * 2.6 + mid * 2.2 + high * 1.3 * (0.6 + 0.4 * self.gust) + rumble)
					* windMix * 1.1
			else
				local glass = processBiquad(self.windGlassFilter, pinkNoise)
				local filtered = low * 2.2 + mid * 1.2 + glass * 2.5
				self.windLp += (filtered - self.windLp) * 0.09
				windCore = (self.windLp * 1.4 + mid * 0.25) * windMix * 0.9
			end

			self.tyrePhase += clamp(30 + 0.6 * h, 30, 150) / sampleRate * TAU
			if self.tyrePhase >= TAU then self.tyrePhase -= TAU end
			local tyreMix = windAmount * math.min(1, h / 220) * (openAir and 0.45 or 0.4)
				* (0.85 + 0.15 * mods.wkA)
			tyre = (processBiquad(self.tyreFilter, pinkNoise) * 2
				+ 0.12 * math.sin(self.tyrePhase)) * tyreMix * 0.4
			windLeft = windCore * (1 + 0.25 * mods.wkL)
			windRight = windCore * (1 + 0.25 * mods.wkR)
		end

		-- Reference-style mix: the exhaust is the main voice; the intake/body layers
		-- supply low-mid weight, and accessories sit around the engine rather than on top.
		local exhaustWeight = banks > 1 and 0.70 or 0.60
		-- Match the creator's Tail -> Mixed -> Bay gain curves.
		local exhaustBalanceGain = 1 - 0.75 * engineExhaustMix
		local engineBalanceGain = 0.35 + 0.65 * engineExhaustMix
		local exhaustLeft = (exhaustL * exhaustWeight + exhaustR * (1 - exhaustWeight))
			* exhaustBalanceGain
		local exhaustRight = (exhaustR * exhaustWeight + exhaustL * (1 - exhaustWeight))
			* exhaustBalanceGain
		local tickSound = self.tick * noise * 0.012 * (1 - rpmFraction) * (1 - rpmFraction)
		local engineAux = self.blockLp * (1.15 + 0.30 * startupBlend)
			+ intake * 1.55 * (1 + (startupIntakeGain - 1) * startupBlend)
			+ enginePresence * (0.30 * engineRawness)
				* (1 - (1 - startupPresenceScale) * startupBlend)
			+ engineScreamSignal * engineScreamGain * engineRawness
			+ tickSound * (1 - (1 - startupTickScale) * startupBlend)
			+ (headerLeft + headerRight) * (0.012 * engineRawness)
			+ ersTone + boostWhine + superGulp + bov
		-- The original worklet keeps transmission whine separate from the engine voice.
		local gearBalanceGain = 0.45 + 0.55 * engineExhaustMix
		local gearLayer = gearTone * 0.90 * gearBalanceGain
		-- Fade the independent buses rather than hard-gating the waveform.
		self.engineBusMix += (engineBusTarget - self.engineBusMix) * busFadeAlpha
		self.exhaustBusMix += (exhaustBusTarget - self.exhaustBusMix) * busFadeAlpha
		self.transmissionBusMix += (transmissionBusTarget - self.transmissionBusMix) * busFadeAlpha
		-- Reuse a little of the very same post-header exhaust pulse in the engine bus.
		-- Define it before the engine mix uses it (Luau locals are not hoisted).
		-- This shared component keeps engine and exhaust accents rhythmically glued,
		-- while the main exhaust signal and its processing stay completely unchanged.
		local engineExhaustLink = (exhaustLeft + exhaustRight)
			* (0.5 * engineExhaustSync) * self.exhaustBusMix
		-- Port of the creator's original four-part mix:
		-- exhaust voice * os + engine/intake voice * ps + body resonance + gearbox voice * gear mix.
		-- No extra engine-only boost or synthetic combustion layer is added.
		-- Keep each physical source independent so the A-Chassis adapter can place
		-- engine, exhaust and transmission sound on their matching BaseParts.
		local starterSample = self.starterMotor:ProcessSample(state, rpm)
		local startupEngineVoice = (engineAux * engineBalanceGain + bodyOut + engineExhaustLink)
			* (1 + (startupEngineGain - 1) * startupBlend)
		local engineLayerLeft = (startupEngineVoice + starterSample) * self.engineBusMix
		local engineLayerRight = engineLayerLeft
		local transmissionLayer = gearLayer * self.transmissionBusMix
		-- Afterfire is part of the exhaust path and follows the exhaust-side balance.
		local exhaustPop = pop * exhaustBalanceGain
		local exhaustLayerLeft = (exhaustLeft + exhaustPop) * self.exhaustBusMix
			* (1 + (startupExhaustGain - 1) * startupBlend)
		local exhaustLayerRight = (exhaustRight + exhaustPop) * self.exhaustBusMix
			* (1 + (startupExhaustGain - 1) * startupBlend)
		-- Independent output trims keep the engine bay present without having
		-- to overdrive the exhaust channel that already has the desired character.
		local engineBusOutputGain = clamp(p.engineBusOutputGain or 1, 0, 2)
		local exhaustBusOutputGain = clamp(p.exhaustBusOutputGain or 1, 0, 2)
		-- Slightly taper level as the boosted high-RPM harmonics come in, so pitch
		-- does not turn into an uncontrolled loudness increase. This trim is zero below 60% RPM.
		local highRpmLevelTrim = 1 - 0.10 * highRpmPitchBlend
		-- Raise only the engine-bay bus by 30%; keep the standalone exhaust bus unchanged.
		local engineLevelBoost = 1.30
		local engineRawLeft = (engineLayerLeft + windLeft + tyre) * engineBusOutputGain
			* engineRpmLevel * highRpmLevelTrim * engineLevelBoost
		local engineRawRight = (engineLayerRight + windRight + tyre * 0.98) * engineBusOutputGain
			* engineRpmLevel * highRpmLevelTrim * engineLevelBoost
		-- Feed the real engine-bay bus to the rear emitter as well. The earlier
		-- narrow scream-only copy was too quiet to survive under the exhaust.
		-- This smooth RPM blend carries the recognizable engine voice to the rear
		-- while keeping the original exhaust signal and processing intact.
		local rearEngineFeedGain = clamp(p.rearEngineFeedGain or 0, 0, 1.25)
			* rearEngineFeedBlend
		local rearEngineFeedLeft = engineRawLeft * rearEngineFeedGain
		local rearEngineFeedRight = engineRawRight * rearEngineFeedGain
		local exhaustRawLeft = exhaustLayerLeft * exhaustBusOutputGain * exhaustRpmLevel * highRpmLevelTrim
			+ rearEngineFeedLeft
		local exhaustRawRight = exhaustLayerRight * exhaustBusOutputGain * exhaustRpmLevel * highRpmLevelTrim
			+ rearEngineFeedRight

		if renderBuses then
			-- Synthesize all three physical buses in one pass through the expensive DSP.
			local master = p.master or 1
			local clipAmount = clamp(p.clip or 0.15, 0, 1)

			local engineLeftDc = engineRawLeft - self.busDcInput[1] + 0.998 * self.busDcOutput[1]
			local engineRightDc = engineRawRight - self.busDcInput[2] + 0.998 * self.busDcOutput[2]
			local exhaustLeftDc = exhaustRawLeft - self.busDcInput[3] + 0.998 * self.busDcOutput[3]
			local exhaustRightDc = exhaustRawRight - self.busDcInput[4] + 0.998 * self.busDcOutput[4]

			self.busDcInput[1] = engineRawLeft
			self.busDcInput[2] = engineRawRight
			self.busDcInput[3] = exhaustRawLeft
			self.busDcInput[4] = exhaustRawRight
			self.busDcOutput[1] = engineLeftDc
			self.busDcOutput[2] = engineRightDc
			self.busDcOutput[3] = exhaustLeftDc
			self.busDcOutput[4] = exhaustRightDc

			buffer.writef32(busBuffers.engineLeft, sample * 4,
				outputLimitWithEnvelope(self.busClipEnv, engineLeftDc, 1, master, clipAmount))
			buffer.writef32(busBuffers.engineRight, sample * 4,
				outputLimitWithEnvelope(self.busClipEnv, engineRightDc, 2, master, clipAmount))
			buffer.writef32(busBuffers.exhaustLeft, sample * 4,
				outputLimitWithEnvelope(self.busClipEnv, exhaustLeftDc, 3, master, clipAmount))
			buffer.writef32(busBuffers.exhaustRight, sample * 4,
				outputLimitWithEnvelope(self.busClipEnv, exhaustRightDc, 4, master, clipAmount))
		else
			local leftRaw, rightRaw
			if p.outputBus == "engine" then
				leftRaw, rightRaw = engineRawLeft, engineRawRight
			elseif p.outputBus == "exhaust" then
				leftRaw, rightRaw = exhaustLayerLeft, exhaustLayerRight
			elseif p.outputBus == "transmission" then
				leftRaw, rightRaw = 0, 0
			else
				leftRaw = exhaustLayerLeft + engineLayerLeft + transmissionLayer + windLeft + tyre
				rightRaw = exhaustLayerRight + engineLayerRight + transmissionLayer + windRight + tyre * 0.98
			end

			-- Smooth the cabin/exterior transition to avoid a click when switching perspective.
			local cabinAlpha = cabinMixTarget > self.cabinMix and cabinAttackAlpha or cabinReleaseAlpha
			self.cabinMix += (cabinMixTarget - self.cabinMix) * cabinAlpha
			self.cabinLp[1] += cabinCoef * (leftRaw - self.cabinLp[1])
			self.cabinLp[2] += cabinCoef * (rightRaw - self.cabinLp[2])
			leftRaw = leftRaw * (1 - self.cabinMix) + self.cabinLp[1] * self.cabinMix
			rightRaw = rightRaw * (1 - self.cabinMix) + self.cabinLp[2] * self.cabinMix

			local room = clamp(p.room or 0, 0, 1)
			local roomInput = (leftRaw + rightRaw) * 0.5
			local leftEcho = delayProcess(self.roomLeft, roomInput)
			local rightEcho = delayProcess(self.roomRight, roomInput)
			leftRaw += leftEcho * room * 0.28
			rightRaw += rightEcho * room * 0.28
			if p.tunnel then
				local tunnelLeft = delayProcess(self.tunnelLeft, roomInput)
				local tunnelRight = delayProcess(self.tunnelRight, roomInput)
				leftRaw += tunnelLeft * room * 0.65
				rightRaw += tunnelRight * room * 0.65
			else
				delayProcess(self.tunnelLeft, 0)
				delayProcess(self.tunnelRight, 0)
			end

			local leftSignal = leftRaw
			local rightSignal = rightRaw

			-- Mild DC blocking: keep the low engine modes while removing buffer drift.
			local leftDc = leftSignal - self.dcInput[1] + 0.998 * self.dcOutput[1]
			local rightDc = rightSignal - self.dcInput[2] + 0.998 * self.dcOutput[2]
			self.dcInput[1], self.dcInput[2] = leftSignal, rightSignal
			self.dcOutput[1], self.dcOutput[2] = leftDc, rightDc

			-- Soft, envelope-following output limiting inspired by the reference audio engine.
			-- A fixed saturator was exaggerating sharp edges and adding more "robot" harmonics.
			local master = p.master or 1
			local clipAmount = clamp(p.clip or 0.15, 0, 1)
			local leftOut = outputLimit(self, leftDc, 1, master, clipAmount)
			local rightOut = outputLimit(self, rightDc, 2, master, clipAmount)

			buffer.writef32(left, sample * 4, leftOut)
			buffer.writef32(right, sample * 4, rightOut)
		end
	end

	if renderBuses then
		return busBuffers
	end
	return left, right
end

function SoundSynthesis:RenderBlock(state, frameCount, previousState, alphaStart, alphaEnd)
	return renderBlock(self, state, frameCount, previousState, alphaStart, alphaEnd, false)
end

function SoundSynthesis:RenderBusesBlock(state, frameCount, previousState, alphaStart, alphaEnd)
	return renderBlock(self, state, frameCount, previousState, alphaStart, alphaEnd, true)
end

function SoundSynthesis:CommitState(state)
	if type(state) ~= "table" then
		return
	end
	self.previousState = {
		rpm = state.rpm or 0,
		speed = state.speed or 0,
		load = state.load or 0,
		boost = state.boost or 0,
		turbo = state.turbo or 0,
		omegaIn = state.omegaIn or 0,
		shaftTorque = state.shaftTorque or 0,
		liftTime = state.liftTime or 0,
		cutBurst = state.cutBurst or 0,
		requestedThrottle = state.requestedThrottle or state.throttle or 0,
		throttle = state.throttle or 0,
		gear = state.gear or 0,
		crankAngle = state.crankAngle or self.phase,
		running = state.running == true,
		starter = state.starter == true,
	}
	if type(state.crankAngle) == "number" then
		self.phase = state.crankAngle % (self.params.cycle or 720)
	end
end

return SoundSynthesis
