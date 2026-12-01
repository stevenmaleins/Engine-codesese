-- VehicleAudioRuntime.lua
-- Copyable per-car runtime. This module owns the audio lifecycle but does not own
-- a vehicle-specific preset or a dependency on the optional tuner.

local RunService = game:GetService("RunService")
local VehicleAudioRuntime = {}

local BASE_TUNING_DEFAULTS = {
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
}

local BASE_TUNING_CURVES = {
	enginePitchCurve = {{x=0.00,y=1.00},{x=0.30,y=1.00},{x=0.60,y=1.00},{x=0.80,y=1.125},{x=0.90,y=1.211},{x=1.00,y=1.25}},
	exhaustPitchCurve = {{x=0.00,y=1.00},{x=0.30,y=1.00},{x=0.60,y=1.00},{x=0.80,y=1.125},{x=0.90,y=1.211},{x=1.00,y=1.25}},
	engineLevelCurve = {{x=0.00,y=1.00},{x=0.30,y=1.00},{x=0.60,y=1.00},{x=0.80,y=1.00},{x=1.00,y=1.00}},
	exhaustLevelCurve = {{x=0.00,y=1.00},{x=0.30,y=1.00},{x=0.60,y=1.00},{x=0.80,y=1.00},{x=1.00,y=1.00}},
	rearEngineFeedCurve = {{x=0.00,y=0.00},{x=0.30,y=0.00},{x=0.50,y=0.20},{x=0.70,y=0.61},{x=0.85,y=0.88},{x=1.00,y=1.00}},
	engineScreamCurve = {{x=0.00,y=1.00},{x=0.25,y=1.00},{x=0.50,y=1.00},{x=0.75,y=1.00},{x=1.00,y=1.00}},
	exhaustDetailCurve = {{x=0.00,y=1.00},{x=0.30,y=1.00},{x=0.60,y=1.00},{x=0.80,y=1.00},{x=1.00,y=1.00}},
}

local function cloneValue(value)
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, child in pairs(value) do
		result[key] = cloneValue(child)
	end
	return result
end

local function buildEnginePreset(profile)
	local preset = {}
	for _, sectionName in ipairs({"engine", "vehicle", "driveline"}) do
		local section = profile[sectionName]
		if type(section) == "table" then
			for key, value in pairs(section) do
				preset[key] = cloneValue(value)
			end
		end
	end
	preset.name = profile.displayName or profile.id or preset.name or "Vehicle"
	preset.sound = cloneValue(profile.sound or preset.sound or {})
	return preset
end

local function applyProfileTuning(params, profile)
	local tuning = type(profile.tuning) == "table" and profile.tuning or {}
	for key, value in pairs(BASE_TUNING_DEFAULTS) do
		if params[key] == nil then
			params[key] = value
		end
	end
	for key, value in pairs(tuning.defaults or {}) do
		params[key] = cloneValue(value)
	end

	for key, points in pairs(BASE_TUNING_CURVES) do
		if type(params[key]) ~= "table" then
			params[key] = cloneValue(points)
		end
	end
	for key, points in pairs(tuning.curves or {}) do
		params[key] = cloneValue(points)
	end
end

function VehicleAudioRuntime.Start(modules, ownerScript)
	assert(modules and modules:IsA("Folder"), "[VehicleAudio] Expected the Audio Integration folder")
	local interface = modules.Parent

	local EngineConfig = require(modules:WaitForChild("EngineConfig"))
	local SoundSynthesis = require(modules:WaitForChild("SoundSynthesis"))
	local AudioOutput = require(modules:WaitForChild("AudioOutput"))
	local VehicleAudioState = require(modules:WaitForChild("VehicleAudioState"))
	local profile = require(modules:WaitForChild("VehicleAudioConfig"))
	local preset = buildEnginePreset(profile)

local TAU = math.pi * 2
local STUDS_TO_METERS = 0.28
local displayName = profile.displayName or profile.id or "Vehicle"
local routing = profile.routing or {}
local features = profile.features or {}

local function getNumberValue(parent: Instance, name: string, fallback: number): number
	local object = parent:FindFirstChild(name)
	if not object then
		return fallback
	end

	local value = (object :: any).Value
	if type(value) == "number" then
		return value
	end
	return fallback
end

local function findBasePart(root: Instance, name: string): BasePart?
	local object = root:FindFirstChild(name, true)
	if not object then
		return nil
	end
	if object:IsA("BasePart") then
		return object
	end
	return object:FindFirstChildWhichIsA("BasePart", true)
end

local carValue = interface:WaitForChild("Car") :: ObjectValue
while carValue.Value == nil do
	carValue:GetPropertyChangedSignal("Value"):Wait()
end

local car = carValue.Value
assert(car and car:IsA("Model"), "[VehicleAudio] A-Chassis Interface.Car is not a Model")

local values = interface:WaitForChild("Values")
local isOnValue = interface:FindFirstChild("IsOn")
local startingValue = isOnValue and isOnValue:FindFirstChild("Starting")

local bodyName = routing.body or "Body"
local driveSeatName = routing.driveSeat or "DriveSeat"
local body = car:WaitForChild(bodyName, 15)
local driveSeat = car:WaitForChild(driveSeatName, 15)
assert(body, "[" .. displayName .. " Audio] Car." .. bodyName .. " was not found")
assert(driveSeat and driveSeat:IsA("BasePart"), "[" .. displayName .. " Audio] Car." .. driveSeatName .. " was not found")

local enginePart = findBasePart(body, routing.enginePart or "Engine")
local exhaustPart = findBasePart(body, routing.exhaustPart or "Exhaust")
local transmissionPart = findBasePart(body, routing.transmissionPart or "Transmission")
assert(enginePart, "[" .. displayName .. " Audio] Body engine BasePart was not found (configured name: " .. tostring(routing.enginePart or "Engine") .. ")")
assert(exhaustPart, "[" .. displayName .. " Audio] Body exhaust BasePart was not found (configured name: " .. tostring(routing.exhaustPart or "Exhaust") .. ")")

-- Use the active A-Chassis tune only to normalize boost telemetry. The per-car
-- sound profile controls whether and how induction/boost sounds are synthesized.
local vehicleTune: any = nil
local tuneModule = car:FindFirstChild("A-Chassis Tune")
if tuneModule and tuneModule:IsA("ModuleScript") then
	local tuneOk, tuneResult = pcall(require, tuneModule)
	if tuneOk and type(tuneResult) == "table" then
		vehicleTune = tuneResult
	end
end

local turboMaxBoost = vehicleTune
	and math.max(0, (tonumber(vehicleTune.Turbochargers) or 0) * (tonumber(vehicleTune.T_Boost) or 0))
	or 0
local superMaxBoost = vehicleTune
	and math.max(0, (tonumber(vehicleTune.Superchargers) or 0) * (tonumber(vehicleTune.S_Boost) or 0))
	or 0
local totalMaxBoost = turboMaxBoost + superMaxBoost

local params = EngineConfig.BuildWorkletParams(preset, nil, profile.audio or {})
applyProfileTuning(params, profile)

-- Per-car starter configuration is passed into the shared sample processor.
-- The firing list comes from EngineFiring, so crank pulses follow this engine's
-- cylinder count/layout rather than assuming a fixed firing interval.
local starterConfig = table.clone(profile.starter or {})
starterConfig.cylinders = tonumber(starterConfig.cylinders) or tonumber(preset.cylinders) or 4
starterConfig.compressionRatio = tonumber(starterConfig.compressionRatio)
	or tonumber(preset.compressionRatio) or 10
if starterConfig.enabled == nil then
	starterConfig.enabled = false
end
params.starter = starterConfig

-- Startup flare/settling behavior is independently configured per vehicle.
params.startup = table.clone(profile.startup or {})
if params.startup.enabled == nil then
	params.startup.enabled = false
end

params.engineSoundEnabled = features.engine ~= false
params.exhaustSoundEnabled = features.exhaust ~= false
if features.gearbox == true then
	warn("[VehicleAudio] This output backend has no dedicated gearbox bus yet; gearbox audio remains disabled.")
end
params.transmissionSoundEnabled = false
if features.afterfire == false then
	params.pops = 0
	params.popThump = 0
	params.popBang = 0
	params.popWhump = 0
end

local camera = workspace.CurrentCamera
while not camera do
	RunService.Heartbeat:Wait()
	camera = workspace.CurrentCamera
end

local outputs = {}
local savedSoundVolumes = {}
local heartbeatConnection: RBXScriptConnection? = nil
local carDestroyConnection: RBXScriptConnection? = nil
local interfaceAncestryConnection: RBXScriptConnection? = nil
local scriptDestroyingConnection: RBXScriptConnection? = nil
local uiEnabledConnection: RBXScriptConnection? = nil
local stopped = false

local function cleanup()
	if stopped then
		return
	end
	stopped = true

	if heartbeatConnection then heartbeatConnection:Disconnect() end
	if carDestroyConnection then carDestroyConnection:Disconnect() end
	if interfaceAncestryConnection then interfaceAncestryConnection:Disconnect() end
	if scriptDestroyingConnection then scriptDestroyingConnection:Disconnect() end
	VehicleAudioState.StopTuner()
	VehicleAudioState.Shutdown()
	if uiEnabledConnection then uiEnabledConnection:Disconnect() end

	for index = #outputs, 1, -1 do
		pcall(function()
			outputs[index]:Stop()
		end)
	end
	table.clear(outputs)

	for sound, originalVolume in pairs(savedSoundVolumes) do
		if sound.Parent then
			sound.Volume = originalVolume
		end
	end
	table.clear(savedSoundVolumes)
end

local function startOutputs()
	-- One DSP instance renders the engine and exhaust buses in a single pass,
	-- avoiding a full re-run of combustion/exhaust processing for each emitter.
	local synth = SoundSynthesis.new(params, 48000)
	local busDefinitions = {
		{ name = "engine", parent = enginePart },
		{ name = "exhaust", parent = exhaustPart },
	}

	for _, definition in ipairs(busDefinitions) do
		local output, outputError = AudioOutput.Start(synth, definition.parent, {
			listenerParent = camera,
			emitterName = "VehicleAudio_" .. tostring(profile.id or "car") .. "_" .. definition.name,
			busName = definition.name,
			windowSize = Enum.AudioWindowSize.Large,
		})
		if not output then
			error(outputError or ("Audio output failed for " .. definition.name))
		end
		table.insert(outputs, output)
	end
end

local setupOk, setupError = pcall(startOutputs)
if not setupOk then
	cleanup()
	warn("[" .. displayName .. " Audio] Could not start procedural audio: " .. tostring(setupError))
	return
end

-- The tuner is an independent LocalScript. Turning it off never stops or changes audio.
local tunerScript = modules:FindFirstChild("TuningUI")
if tunerScript and tunerScript:IsA("LocalScript") then
	uiEnabledConnection = tunerScript:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not tunerScript.Enabled then
			VehicleAudioState.StopTuner()
		end
	end)
end
VehicleAudioState.Publish(params, profile, preset.redline)

-- Mute old sounds only after procedural outputs are ready; restore their volumes on cleanup.
if routing.muteLegacySounds ~= false then
	local legacySoundParts = { enginePart, exhaustPart }
	if transmissionPart then
		table.insert(legacySoundParts, transmissionPart)
	end
	for _, part in ipairs(legacySoundParts) do
		for _, descendant in ipairs(part:GetDescendants()) do
			if descendant:IsA("Sound") then
				savedSoundVolumes[descendant] = descendant.Volume
				descendant.Volume = 0
			end
		end
	end
end

heartbeatConnection = RunService.Heartbeat:Connect(function(dt)
	if stopped then
		return
	end
	if not car.Parent or not driveSeat.Parent then
		cleanup()
		return
	end

	local rpm = math.max(0, getNumberValue(values, "RPM", 0))
	local throttle = math.clamp(getNumberValue(values, "Throttle", 0), 0, 1)
	local requestedThrottle = math.clamp(getNumberValue(values, "InputThrottle", 0), 0, 1)
	local torque = getNumberValue(values, "Torque", 0)
	-- A-Chassis gearbox physics remains active. A separate procedural gearbox
	-- audio bus is not wired to this two-emitter output yet.

	local velocityObject = values:FindFirstChild("Velocity")
	local velocity = velocityObject and (velocityObject :: any).Value
	local speedStudsPerSecond = typeof(velocity) == "Vector3"
		and velocity.Magnitude
		or driveSeat.AssemblyLinearVelocity.Magnitude
	local speed = math.max(0, speedStudsPerSecond * STUDS_TO_METERS)

	local boost = getNumberValue(values, "Boost", 0)
	local turboBoost = getNumberValue(values, "BoostTurbo", 0)
	local normalizedBoost = totalMaxBoost > 0 and math.clamp(boost / totalMaxBoost, 0, 1) or 0
	local normalizedTurbo = turboMaxBoost > 0 and math.clamp(turboBoost / turboMaxBoost, 0, 1) or 0

	local starting = startingValue and (startingValue :: any).Value == true or false
	local chassisOn = isOnValue and (isOnValue :: any).Value == true or false

	-- The starter can remain engaged briefly as RPM rises through the catch.
	-- Use the configured idle RPM to distinguish true firing speed from starter
	-- cranking speed; the A-Chassis Starting value remains the primary signal.
	local catchRpmThreshold = tonumber(starterConfig.catchRpmThreshold)
		or math.max(120, (tonumber(preset.idleRpm) or 700) * 0.55)
	local rpmConfirmsCatch = rpm >= catchRpmThreshold
	local running = (not starting and chassisOn) or rpmConfirmsCatch
	local starterEngaged = starting and not running
	local torqueLoad = math.abs(torque) / math.max(1, preset.peakTorque)
	local load = math.clamp(math.max(throttle, torqueLoad * 0.8), 0, 1)

	local state = {
		rpm = rpm,
		speed = speed,
		load = load,
		boost = normalizedBoost,
		turbo = normalizedTurbo,
		omegaIn = rpm * TAU / 60,
		shaftTorque = torque,
		requestedThrottle = requestedThrottle,
		throttle = throttle,
		gear = 0,
		clutch = 0,
		shifting = false,
		running = running,
		starter = starterEngaged,
		starting = starting,
	}

	for _, output in ipairs(outputs) do
		if not output.running then
			cleanup()
			return
		end
	end

	AudioOutput.WriteBusesForDelta(outputs, state, dt)
end)

carDestroyConnection = car.Destroying:Connect(cleanup)
interfaceAncestryConnection = interface.AncestryChanged:Connect(function(_, parent)
	if parent == nil then
		cleanup()
	end
end)
if ownerScript and ownerScript:IsA("LocalScript") then
	scriptDestroyingConnection = ownerScript.Destroying:Connect(cleanup)
end

print("[" .. displayName .. " Audio] Procedural engine and exhaust emitters are ready.")
if tunerScript and tunerScript:IsA("LocalScript") and tunerScript.Enabled and (profile.tuning or {}).uiEnabled ~= false then
	print("[" .. displayName .. " Audio] Optional tuner enabled; press F7 to hide/show it.")
else
	print("[" .. displayName .. " Audio] Tuner disabled; audio runs from VehicleAudioConfig.")
end

end

return VehicleAudioRuntime
