-- VehicleAudioState.lua
-- Private to this copied Audio Integration folder. Both LocalScripts require the
-- same ModuleScript instance to share the running parameter table without a remote.
local VehicleAudioState = {
	_readySignal = Instance.new("BindableEvent"),
	_params = nil,
	_profile = nil,
	_redline = nil,
	_runtimeStopped = false,
	_tunerCleanup = nil,
}

function VehicleAudioState.Publish(params, profile, redline)
	VehicleAudioState._params = params
	VehicleAudioState._profile = profile
	VehicleAudioState._redline = redline
	VehicleAudioState._runtimeStopped = false
	VehicleAudioState._readySignal:Fire()
end

function VehicleAudioState.WaitForRuntime()
	while VehicleAudioState._params == nil and not VehicleAudioState._runtimeStopped do
		VehicleAudioState._readySignal.Event:Wait()
	end

	if VehicleAudioState._runtimeStopped then
		return nil
	end

	return VehicleAudioState._params, VehicleAudioState._profile, VehicleAudioState._redline
end

function VehicleAudioState.RegisterTunerCleanup(cleanup)
	if type(cleanup) ~= "function" then
		return
	end

	VehicleAudioState._tunerCleanup = cleanup
	if VehicleAudioState._runtimeStopped then
		VehicleAudioState.StopTuner()
	end
end

function VehicleAudioState.StopTuner()
	local cleanup = VehicleAudioState._tunerCleanup
	VehicleAudioState._tunerCleanup = nil
	if cleanup then
		pcall(cleanup)
	end
end

function VehicleAudioState.Shutdown()
	VehicleAudioState._runtimeStopped = true
	VehicleAudioState.StopTuner()
	VehicleAudioState._readySignal:Fire()
end

return VehicleAudioState
