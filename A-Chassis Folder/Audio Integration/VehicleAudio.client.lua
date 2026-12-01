-- VehicleAudio.client.lua
-- Thin LocalScript entry point. The runtime has no dependency on the optional tuner.
local modules = script.Parent
local VehicleAudioState = require(modules:WaitForChild("VehicleAudioState"))
local VehicleAudioRuntime = require(modules:WaitForChild("VehicleAudioRuntime"))

local ok, runtimeError = pcall(function()
	VehicleAudioRuntime.Start(modules, script)
end)

if not ok then
	VehicleAudioState.Shutdown()
	warn("[VehicleAudio] Runtime startup failed: " .. tostring(runtimeError))
end
