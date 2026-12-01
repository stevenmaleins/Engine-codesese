-- TuningUI.client.lua
-- Optional live tuner. Disable this LocalScript in Explorer (Enabled = false),
-- or set VehicleAudioConfig.tuning.uiEnabled = false. Audio does not require this script.
local Players = game:GetService("Players")
local modules = script.Parent

local VehicleAudioState = require(modules:WaitForChild("VehicleAudioState"))

local params, profile, redline = VehicleAudioState.WaitForRuntime()
if not params or not script.Enabled then
	return
end

local tuning = type(profile.tuning) == "table" and profile.tuning or {}
if tuning.uiEnabled == false then
	return
end

-- Only load the controller when the profile actually requests a tuner.
local TuningUIController = require(modules:WaitForChild("TuningUIController"))
local player = Players.LocalPlayer
if not player then
	return
end

local ok, cleanupOrError = pcall(function()
	return TuningUIController.Start(player:WaitForChild("PlayerGui"), params, redline, profile)
end)

if ok and type(cleanupOrError) == "function" then
	VehicleAudioState.RegisterTunerCleanup(cleanupOrError)
elseif not ok then
	warn("[VehicleAudio] Optional tuner could not start: " .. tostring(cleanupOrError))
end

script.Destroying:Connect(function()
	VehicleAudioState.StopTuner()
end)
