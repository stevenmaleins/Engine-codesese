-- LFA A-Chassis audio adapter.
-- Parent this folder under A-Chassis Tune > A-Chassis Interface.
-- A-Chassis remains responsible for vehicle physics and live RPM/gear telemetry.

local RunService = game:GetService("RunService")

local modules = script.Parent
local interface = modules.Parent

local EngineConfig = require(modules:WaitForChild("EngineConfig"))
local SoundSynthesis = require(modules:WaitForChild("SoundSynthesis"))
local AudioOutput = require(modules:WaitForChild("AudioOutput"))
local preset = require(modules:WaitForChild("LFAEnginePreset"))

local TAU = math.pi * 2
local STUDS_TO_METERS = 0.28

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
assert(car and car:IsA("Model"), "[LFA Audio] A-Chassis Interface.Car is not a Model")

local values = interface:WaitForChild("Values")
local isOnValue = interface:FindFirstChild("IsOn")
local startingValue = isOnValue and isOnValue:FindFirstChild("Starting")

local body = car:WaitForChild("Body", 15)
local driveSeat = car:WaitForChild("DriveSeat", 15)
assert(body, "[LFA Audio] Car.Body was not found")
assert(driveSeat and driveSeat:IsA("BasePart"), "[LFA Audio] Car.DriveSeat was not found")

local enginePart = findBasePart(body, "Engine")
local exhaustPart = findBasePart(body, "Exhaust")
local transmissionPart = findBasePart(body, "Transmission")
assert(enginePart, "[LFA Audio] Body.Engine BasePart was not found")
assert(exhaustPart, "[LFA Audio] Body.Exhaust BasePart was not found")
assert(transmissionPart, "[LFA Audio] Body.Transmission BasePart was not found")

-- Use the vehicle's A-Chassis tune only to normalize boost telemetry. The LFA
-- sound preset remains naturally aspirated and does not add turbo/supercharger audio.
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

local params = EngineConfig.BuildWorkletParams(preset, {
	gearWhine = 0.48,
	gearWhineOrder = 11,
	gearWhineOrderIn = 23,
	gearWhineIn = 0.30,
}, {
	mic = 0.22,
	body = 2.5,
	room = 0.08,
	cabin = 0,
	wind = 0,
	master = 0.74,
	clip = 0.15,
	tractionControl = true,
})
params.engineSoundEnabled = true
params.exhaustSoundEnabled = true
params.transmissionSoundEnabled = true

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
	-- One DSP instance calculates the engine, exhaust and gear layers together.
	-- Each layer is then written to its own spatial emitter without re-running
	-- the 10-cylinder combustion and exhaust calculations three times.
	local synth = SoundSynthesis.new(params, 48000)
	local busDefinitions = {
		{ name = "engine", parent = enginePart },
		{ name = "exhaust", parent = exhaustPart },
		{ name = "transmission", parent = transmissionPart },
	}

	for _, definition in ipairs(busDefinitions) do
		local output, outputError = AudioOutput.Start(synth, definition.parent, {
			listenerParent = camera,
			emitterName = "LFAProcedural_" .. definition.name,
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
	warn("[LFA Audio] Could not start procedural audio: " .. tostring(setupError))
	return
end

-- Silence legacy Sound objects only after all three procedural emitters are ready.
-- Their original local volumes are restored when the interface is removed.
for _, part in ipairs({ enginePart, exhaustPart, transmissionPart }) do
	for _, descendant in ipairs(part:GetDescendants()) do
		if descendant:IsA("Sound") then
			savedSoundVolumes[descendant] = descendant.Volume
			descendant.Volume = 0
		end
	end
end

local previousRawGear = getNumberValue(values, "Gear", 0)
local shiftTimer = 0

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
	local rawGear = getNumberValue(values, "Gear", 0)

	if rawGear ~= previousRawGear then
		previousRawGear = rawGear
		shiftTimer = 0.16
	else
		shiftTimer = math.max(0, shiftTimer - math.max(0, dt))
	end

	local gear
	if rawGear == -1 then
		gear = 1 -- Reverse uses the first mesh order for its gearbox whine.
	elseif rawGear > 0 then
		gear = math.clamp(math.floor(rawGear), 1, #preset.gears)
	else
		gear = 0 -- Neutral and Park.
	end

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

	local running = (isOnValue and (isOnValue :: any).Value == true) or rpm > 120
	local starting = startingValue and (startingValue :: any).Value == true or false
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
		gear = gear,
		clutch = getNumberValue(values, "Clutch", 0),
		shifting = shiftTimer > 0,
		running = running,
		starter = starting,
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
scriptDestroyingConnection = script.Destroying:Connect(cleanup)

print("[LFA Audio] Procedural V10 engine, exhaust and transmission emitters are ready.")
