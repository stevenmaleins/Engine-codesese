-- Live-tuning defaults and parameter bridge for the LFA audio integration.
-- The UI edits a per-client copy of these values while Play is running.

local AudioTuningConfig = {}

AudioTuningConfig.Defaults = {
	engineVolume = 1.0,
	exhaustVolume = 1.0,
	engineScream = 0.16,
	engineRawness = 1.0,
	exhaustRawness = 1.0,
	exhaustAirGain = 0.42,
	exhaustBodyGain = 1.0,
	intakeResonance = 0.95,
	muffler = 0.30,
	rearEngineFeedGain = 0.80,
	engineExhaustMix = 0.22,
	engineExhaustSync = 0.08,
	master = 0.95,
	clip = 0.15,
	wind = 0.0,

	-- rpm is normalized to redline: 0.0 = 0 RPM, 1.0 = redline.
	-- The default pitch curves preserve the existing 25% high-RPM rise.
	enginePitchCurve = {
		{ rpm = 0.00, value = 1.00 },
		{ rpm = 0.25, value = 1.00 },
		{ rpm = 0.50, value = 1.00 },
		{ rpm = 0.75, value = 1.08 },
		{ rpm = 1.00, value = 1.25 },
	},
	exhaustPitchCurve = {
		{ rpm = 0.00, value = 1.00 },
		{ rpm = 0.25, value = 1.00 },
		{ rpm = 0.50, value = 1.00 },
		{ rpm = 0.75, value = 1.08 },
		{ rpm = 1.00, value = 1.25 },
	},
	engineRawnessCurve = {
		{ rpm = 0.00, value = 1.00 },
		{ rpm = 0.25, value = 1.00 },
		{ rpm = 0.50, value = 1.00 },
		{ rpm = 0.75, value = 1.00 },
		{ rpm = 1.00, value = 1.00 },
	},
	exhaustRawnessCurve = {
		{ rpm = 0.00, value = 1.00 },
		{ rpm = 0.25, value = 1.00 },
		{ rpm = 0.50, value = 1.00 },
		{ rpm = 0.75, value = 1.00 },
		{ rpm = 1.00, value = 1.00 },
	},
	exhaustDetailCurve = {
		{ rpm = 0.00, value = 0.00 },
		{ rpm = 0.25, value = 0.00 },
		{ rpm = 0.50, value = 0.02 },
		{ rpm = 0.75, value = 0.57 },
		{ rpm = 1.00, value = 1.00 },
	},
	rearEngineFeedCurve = {
		{ rpm = 0.00, value = 0.00 },
		{ rpm = 0.25, value = 0.00 },
		{ rpm = 0.50, value = 0.20 },
		{ rpm = 0.75, value = 0.71 },
		{ rpm = 1.00, value = 1.00 },
	},
}

local curveKeys = {
	"enginePitchCurve",
	"exhaustPitchCurve",
	"engineRawnessCurve",
	"exhaustRawnessCurve",
	"exhaustDetailCurve",
	"rearEngineFeedCurve",
}

local scalarKeys = {
	"engineVolume",
	"exhaustVolume",
	"engineScream",
	"engineRawness",
	"exhaustRawness",
	"exhaustAirGain",
	"exhaustBodyGain",
	"intakeResonance",
	"muffler",
	"rearEngineFeedGain",
	"engineExhaustMix",
	"engineExhaustSync",
	"master",
	"clip",
	"wind",
}

function AudioTuningConfig.Create()
	local copy = {}
	for key, value in pairs(AudioTuningConfig.Defaults) do
		if type(value) == "table" then
			local curveCopy = {}
			for index, point in ipairs(value) do
				curveCopy[index] = {
					rpm = point.rpm,
					value = point.value,
				}
			end
			copy[key] = curveCopy
		else
			copy[key] = value
		end
	end
	return copy
end

function AudioTuningConfig.Apply(params, settings)
	-- These fields are read from the same parameter table by the running DSP.
	params.engineVolume = settings.engineVolume
	params.exhaustVolume = settings.exhaustVolume
	params.engineScream = settings.engineScream
	params.engineRawness = settings.engineRawness
	params.exhaustRawness = settings.exhaustRawness
	params.exhaustAirGain = settings.exhaustAirGain
	params.exhaustBodyGain = settings.exhaustBodyGain
	params.intakeResonance = settings.intakeResonance
	params.muffler = settings.muffler
	params.rearEngineFeedGain = settings.rearEngineFeedGain
	params.engineExhaustMix = settings.engineExhaustMix
	params.engineExhaustSync = settings.engineExhaustSync
	params.master = settings.master
	params.clip = settings.clip
	params.wind = settings.wind

	for _, key in ipairs(curveKeys) do
		params[key] = settings[key]
	end
end

function AudioTuningConfig.ToLua(settings)
	local lines = { "AudioTuningConfig.Defaults = {" }
	for _, key in ipairs(scalarKeys) do
		table.insert(lines, string.format("\t%s = %.4f,", key, settings[key]))
	end
	for _, key in ipairs(curveKeys) do
		table.insert(lines, string.format("\t%s = {", key))
		for _, point in ipairs(settings[key]) do
			table.insert(lines, string.format(
				"\t\t{ rpm = %.2f, value = %.4f },",
				point.rpm,
				point.value
			))
		end
		table.insert(lines, "\t},")
	end
	table.insert(lines, "}")
	return table.concat(lines, "\n")
end

return AudioTuningConfig
