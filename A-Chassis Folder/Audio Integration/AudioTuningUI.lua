-- In-game LFA audio tuning panel.
-- Drag graph nodes vertically to tune RPM curves; slider edits apply immediately.

local UserInputService = game:GetService("UserInputService")

local AudioTuningUI = {}

local COLORS = {
	background = Color3.fromRGB(13, 17, 24),
	panel = Color3.fromRGB(22, 28, 38),
	card = Color3.fromRGB(28, 36, 48),
	cardAlt = Color3.fromRGB(34, 43, 57),
	line = Color3.fromRGB(54, 68, 86),
	text = Color3.fromRGB(235, 241, 248),
	muted = Color3.fromRGB(150, 164, 181),
	accent = Color3.fromRGB(80, 190, 210),
	accentDark = Color3.fromRGB(40, 112, 132),
	good = Color3.fromRGB(125, 214, 174),
}

local function make(className, parent, properties)
	local object = Instance.new(className)
	for key, value in pairs(properties or {}) do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function corner(object, radius)
	make("UICorner", object, {
		CornerRadius = UDim.new(0, radius or 8),
	})
end

local function stroke(object, color, thickness)
	make("UIStroke", object, {
		Color = color or COLORS.line,
		Thickness = thickness or 1,
		Transparency = 0.15,
	})
end

local function label(parent, text, size, position, dimensions, color, font)
	return make("TextLabel", parent, {
		BackgroundTransparency = 1,
		Position = position,
		Size = dimensions,
		Font = font or Enum.Font.Gotham,
		Text = text,
		TextColor3 = color or COLORS.text,
		TextSize = size or 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
	})
end

local function button(parent, text, dimensions, position, active)
	local object = make("TextButton", parent, {
		Size = dimensions,
		Position = position,
		BackgroundColor3 = active and COLORS.accentDark or COLORS.cardAlt,
		BorderSizePixel = 0,
		AutoButtonColor = true,
		Font = Enum.Font.GothamSemibold,
		Text = text,
		TextColor3 = COLORS.text,
		TextSize = 11,
	})
	corner(object, 7)
	return object
end

local function formatValue(value, unit)
	return string.format("%.2f%s", value, unit or "")
end

function AudioTuningUI.Start(player, settings, configModule, onChanged, redline)
	redline = math.max(1000, tonumber(redline) or 9000)
	local playerGui = player:WaitForChild("PlayerGui")
	local screenGui = make("ScreenGui", playerGui, {
		Name = "LFAAudioTuning",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		DisplayOrder = 70,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})

	local toggleButton = button(
		screenGui,
		"AUDIO TUNING  [F7]",
		UDim2.fromOffset(174, 38),
		UDim2.new(1, -18, 0, 18),
		false
	)
	toggleButton.AnchorPoint = Vector2.new(1, 0)
	toggleButton.BackgroundColor3 = COLORS.panel
	stroke(toggleButton, COLORS.accent, 1)

	local panel = make("Frame", screenGui, {
		Name = "TuningPanel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.new(0.86, 0, 0.84, 0),
		BackgroundColor3 = COLORS.background,
		BorderSizePixel = 0,
		Visible = false,
	})
	corner(panel, 12)
	stroke(panel, COLORS.line, 1)
	make("UISizeConstraint", panel, {
		MinSize = Vector2.new(650, 470),
		MaxSize = Vector2.new(1060, 780),
	})

	local header = make("Frame", panel, {
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, 58),
		BackgroundColor3 = COLORS.panel,
		BorderSizePixel = 0,
	})
	corner(header, 12)
	label(header, "LFA  |  LIVE AUDIO TUNER", 16,
		UDim2.fromOffset(18, 7), UDim2.new(0.45, 0, 0, 23), COLORS.text, Enum.Font.GothamBold)
	label(header, "Changes are applied instantly to this client", 10,
		UDim2.fromOffset(19, 31), UDim2.new(0.48, 0, 0, 17), COLORS.muted)

	local resetButton = button(header, "RESET", UDim2.fromOffset(68, 30), UDim2.new(1, -250, 0, 14), false)
	local exportButton = button(header, "PRINT CONFIG", UDim2.fromOffset(112, 30), UDim2.new(1, -174, 0, 14), true)
	local closeButton = button(header, "✕", UDim2.fromOffset(34, 30), UDim2.new(1, -50, 0, 14), false)
	closeButton.TextSize = 15

	local tabs = make("Frame", panel, {
		Position = UDim2.fromOffset(14, 66),
		Size = UDim2.new(1, -28, 0, 37),
		BackgroundTransparency = 1,
	})
	local content = make("Frame", panel, {
		Position = UDim2.fromOffset(14, 110),
		Size = UDim2.new(1, -28, 1, -145),
		BackgroundTransparency = 1,
	})
	local footer = label(panel,
		"F7 opens/closes this panel  •  Graph dots move vertically  •  PRINT CONFIG outputs values for permanent defaults",
		10, UDim2.new(0, 16, 1, -28), UDim2.new(1, -32, 0, 18), COLORS.muted)

	local activeDrag = nil
	local refreshers = {}
	local pageMap = {}
	local tabButtons = {}
	local activePageName = "ENGINE"

	local function markChanged()
		onChanged()
	end

	local inputChangedConnection = UserInputService.InputChanged:Connect(function(input)
		if not activeDrag then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch then
			activeDrag.update(input.Position)
		end
	end)

	local inputEndedConnection = UserInputService.InputEnded:Connect(function(input)
		if activeDrag and (
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		) then
			activeDrag = nil
		end
	end)

	local function makePage(name)
		local page = make("ScrollingFrame", content, {
			Name = name .. "Page",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 5,
			ScrollBarImageColor3 = COLORS.accentDark,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			Visible = false,
		})
		make("UIPadding", page, {
			PaddingLeft = UDim.new(0, 2),
			PaddingRight = UDim.new(0, 8),
			PaddingTop = UDim.new(0, 2),
			PaddingBottom = UDim.new(0, 12),
		})
		make("UIListLayout", page, {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 10),
		})
		pageMap[name] = page
		return page
	end

	local function createCurveEditor(parent, curveDefinitions)
		local card = make("Frame", parent, {
			Size = UDim2.new(1, -8, 0, 292),
			BackgroundColor3 = COLORS.card,
			BorderSizePixel = 0,
			LayoutOrder = 1,
		})
		corner(card, 9)
		stroke(card, COLORS.line, 1)
		local curveTitle = label(card, "RPM CURVE EDITOR", 12,
			UDim2.fromOffset(14, 8), UDim2.new(0.52, 0, 0, 20), COLORS.text, Enum.Font.GothamBold)
		local curveHelp = label(card, "Drag a point up/down to change its value", 10,
			UDim2.new(0.48, 0, 0, 8), UDim2.new(0.49, -12, 0, 20), COLORS.muted)

		local selector = make("Frame", card, {
			Position = UDim2.fromOffset(12, 34),
			Size = UDim2.new(1, -24, 0, 29),
			BackgroundTransparency = 1,
		})
		local plot = make("Frame", card, {
			Position = UDim2.fromOffset(35, 72),
			Size = UDim2.new(1, -55, 1, -112),
			BackgroundColor3 = COLORS.background,
			BorderSizePixel = 0,
			ClipsDescendants = false,
			Active = true,
		})
		corner(plot, 6)
		stroke(plot, COLORS.line, 1)

		local gridLines = {}
		for index = 0, 4 do
			local y = index / 4
			local gridLine = make("Frame", plot, {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 7, y, 0),
				Size = UDim2.new(1, -14, 0, 1),
				BackgroundColor3 = COLORS.line,
				BackgroundTransparency = 0.38,
				BorderSizePixel = 0,
			})
			table.insert(gridLines, gridLine)
		end

		local xAxis = make("Frame", card, {
			Position = UDim2.new(0, 35, 1, -31),
			Size = UDim2.new(1, -55, 0, 18),
			BackgroundTransparency = 1,
		})
		local xAxisLabels = {}
		for index = 1, 5 do
			local axisLabel = label(xAxis, "",
				9, UDim2.fromOffset(0, 0), UDim2.fromOffset(36, 16), COLORS.muted)
			axisLabel.TextXAlignment = Enum.TextXAlignment.Center
			table.insert(xAxisLabels, axisLabel)
		end
		label(card, "RPM →", 9,
			UDim2.new(1, -58, 1, -30), UDim2.fromOffset(48, 16), COLORS.muted)

		local segments = {}
		for index = 1, 4 do
			local segment = make("Frame", plot, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(20, 3),
				BackgroundColor3 = COLORS.accent,
				BorderSizePixel = 0,
				ZIndex = 2,
			})
			corner(segment, 2)
			table.insert(segments, segment)
		end

		local pointButtons = {}
		local valueLabels = {}
		for index = 1, 5 do
			local point = make("TextButton", plot, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(18, 18),
				BackgroundColor3 = COLORS.accent,
				BorderSizePixel = 0,
				Text = "",
				AutoButtonColor = false,
				Active = true,
				ZIndex = 4,
			})
			corner(point, 9)
			stroke(point, COLORS.text, 1)
			local valueLabel = label(plot, "", 9,
				UDim2.fromOffset(0, 0), UDim2.fromOffset(52, 15), COLORS.text, Enum.Font.GothamSemibold)
			valueLabel.TextXAlignment = Enum.TextXAlignment.Center
			valueLabel.ZIndex = 5
			table.insert(pointButtons, point)
			table.insert(valueLabels, valueLabel)
		end

		local selectorButtons = {}
		local activeDefinition = curveDefinitions[1]

		local function coordinates(point, definition)
			local size = plot.AbsoluteSize
			local paddingX = 12
			local paddingY = 12
			local usableX = math.max(1, size.X - paddingX * 2)
			local usableY = math.max(1, size.Y - paddingY * 2)
			local fraction = math.clamp(
				(point.value - definition.min) / (definition.max - definition.min),
				0, 1
			)
			local x = paddingX + math.clamp(point.rpm, 0, 1) * usableX
			local y = paddingY + (1 - fraction) * usableY
			return x, y
		end

		local function refreshGraph()
			local curve = settings[activeDefinition.key]
			if type(curve) ~= "table" then
				return
			end
			local pointPositions = {}
			for index = 1, 5 do
				local point = curve[index]
				if point then
					local x, y = coordinates(point, activeDefinition)
					pointButtons[index].Position = UDim2.fromOffset(x, y)
					valueLabels[index].Position = UDim2.fromOffset(x - 26, y - 25)
					valueLabels[index].Text = formatValue(point.value, activeDefinition.unit)
					xAxisLabels[index].Position = UDim2.new(
						math.clamp(point.rpm, 0, 1), -18, 0, 0
					)
					xAxisLabels[index].Text = string.format("%.0f", point.rpm * redline)
					pointPositions[index] = Vector2.new(x, y)
				end
			end
			for index, segment in ipairs(segments) do
				local first = pointPositions[index]
				local second = pointPositions[index + 1]
				if first and second then
					local delta = second - first
					segment.Position = UDim2.fromOffset(
						(first.X + second.X) * 0.5,
						(first.Y + second.Y) * 0.5
					)
					segment.Size = UDim2.fromOffset(delta.Magnitude, 3)
					segment.Rotation = math.deg(math.atan2(delta.Y, delta.X))
				end
			end
		end

		local function selectDefinition(definition)
			activeDefinition = definition
			curveTitle.Text = definition.label
			curveHelp.Text = string.format(
				"Scale %.2f%s to %.2f%s  •  X = RPM (0–%.0f)",
				definition.min, definition.unit,
				definition.max, definition.unit, redline
			)
			for _, entry in ipairs(selectorButtons) do
				entry.button.BackgroundColor3 = entry.definition == definition
					and COLORS.accentDark or COLORS.cardAlt
			end
			refreshGraph()
		end

		for index, definition in ipairs(curveDefinitions) do
			local tabButton = button(
				selector,
				definition.shortName,
				UDim2.new(0, math.max(108, math.floor(560 / #curveDefinitions)), 1, 0),
				UDim2.fromOffset((index - 1) * math.max(112, math.floor(564 / #curveDefinitions)), 0),
				index == 1
			)
			tabButton.MouseButton1Click:Connect(function()
				selectDefinition(definition)
			end)
			table.insert(selectorButtons, { button = tabButton, definition = definition })
		end

		selectDefinition(activeDefinition)

		for index, pointButton in ipairs(pointButtons) do
			pointButton.InputBegan:Connect(function(input)
				if input.UserInputType ~= Enum.UserInputType.MouseButton1
					and input.UserInputType ~= Enum.UserInputType.Touch then
					return
				end
				activeDrag = {
					update = function(position)
						local curve = settings[activeDefinition.key]
						local point = curve and curve[index]
						if not point then
							return
						end
						local top = plot.AbsolutePosition.Y + 12
						local usable = math.max(1, plot.AbsoluteSize.Y - 24)
						local fraction = 1 - math.clamp((position.Y - top) / usable, 0, 1)
						point.value = activeDefinition.min
							+ fraction * (activeDefinition.max - activeDefinition.min)
						refreshGraph()
						markChanged()
					end,
				}
				activeDrag.update(input.Position)
			end)
		end

		plot:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshGraph)
		table.insert(refreshers, refreshGraph)
		task.defer(refreshGraph)
		return card
	end

	local function createSlider(parent, key, title, minimum, maximum, step, unit, description)
		local card = make("Frame", parent, {
			Size = UDim2.new(1, -8, 0, 62),
			BackgroundColor3 = COLORS.card,
			BorderSizePixel = 0,
			LayoutOrder = 10 + #refreshers,
		})
		corner(card, 8)
		label(card, title, 11,
			UDim2.fromOffset(13, 5), UDim2.new(0.58, 0, 0, 19), COLORS.text, Enum.Font.GothamSemibold)
		local valueLabel = label(card, "", 11,
			UDim2.new(1, -105, 0, 5), UDim2.fromOffset(90, 19), COLORS.accent, Enum.Font.GothamBold)
		valueLabel.TextXAlignment = Enum.TextXAlignment.Right
		if description then
			label(card, description, 9,
				UDim2.fromOffset(13, 24), UDim2.new(0.55, 0, 0, 14), COLORS.muted)
		end

		local track = make("Frame", card, {
			Position = UDim2.new(0, 14, 1, -15),
			Size = UDim2.new(1, -28, 0, 5),
			BackgroundColor3 = COLORS.line,
			BorderSizePixel = 0,
			Active = true,
		})
		corner(track, 3)
		local fill = make("Frame", track, {
			Size = UDim2.new(0, 0, 1, 0),
			BackgroundColor3 = COLORS.accentDark,
			BorderSizePixel = 0,
		})
		corner(fill, 3)
		local knob = make("TextButton", track, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, 0, 0.5, 0),
			Size = UDim2.fromOffset(15, 15),
			BackgroundColor3 = COLORS.accent,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			Active = true,
			ZIndex = 3,
		})
		corner(knob, 8)
		stroke(knob, COLORS.text, 1)

		local function refresh()
			local value = math.clamp(settings[key], minimum, maximum)
			local fraction = (value - minimum) / (maximum - minimum)
			fill.Size = UDim2.new(fraction, 0, 1, 0)
			knob.Position = UDim2.new(fraction, 0, 0.5, 0)
			valueLabel.Text = formatValue(value, unit)
		end

		local function setFromX(x)
			local fraction = math.clamp(
				(x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X),
				0, 1
			)
			local rawValue = minimum + fraction * (maximum - minimum)
			local stepped = minimum + math.floor((rawValue - minimum) / step + 0.5) * step
			settings[key] = math.clamp(stepped, minimum, maximum)
			refresh()
			markChanged()
		end

		local function beginDrag(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1
				and input.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			activeDrag = { update = function(position) setFromX(position.X) end }
			activeDrag.update(input.Position)
		end
		track.InputBegan:Connect(beginDrag)
		knob.InputBegan:Connect(beginDrag)

		table.insert(refreshers, refresh)
		task.defer(refresh)
		return card
	end

	local enginePage = makePage("ENGINE")
	createCurveEditor(enginePage, {
		{ key = "enginePitchCurve", label = "Engine scream / formant pitch", shortName = "PITCH",
			min = 0.75, max = 1.60, unit = "x" },
		{ key = "engineRawnessCurve", label = "Engine rawness", shortName = "RAWNESS",
			min = 0.00, max = 2.00, unit = "x" },
	})
	createSlider(enginePage, "engineVolume", "Engine volume", 0, 2, 0.01, "x",
		"Relative to the current engine-bus level")
	createSlider(enginePage, "engineScream", "V10 scream amount", 0, 0.40, 0.005, "",
		"Filtered firing-order detail; raise carefully")
	createSlider(enginePage, "engineRawness", "Engine rawness", 0, 2, 0.01, "x",
		"Strength of direct combustion/header texture")
	createSlider(enginePage, "intakeResonance", "Intake resonance", 0, 1.5, 0.01, "x",
		"Intake formant level")

	local exhaustPage = makePage("EXHAUST")
	createCurveEditor(exhaustPage, {
		{ key = "exhaustPitchCurve", label = "Exhaust pipe resonance pitch", shortName = "PITCH",
			min = 0.75, max = 1.60, unit = "x" },
		{ key = "exhaustRawnessCurve", label = "Exhaust rawness", shortName = "RAWNESS",
			min = 0.00, max = 2.00, unit = "x" },
		{ key = "exhaustDetailCurve", label = "Upper harmonic detail", shortName = "AIR DETAIL",
			min = 0.00, max = 1.50, unit = "x" },
	})
	createSlider(exhaustPage, "exhaustVolume", "Exhaust volume", 0, 2, 0.01, "x",
		"Changes the exhaust voice, not the rear engine feed")
	createSlider(exhaustPage, "exhaustRawness", "Exhaust rawness", 0, 2, 0.01, "x",
		"More edge and bite from the same exhaust pulses")
	createSlider(exhaustPage, "exhaustAirGain", "Upper harmonics", 0, 1.5, 0.01, "x",
		"Level of the exhaust's filtered high-frequency band")
	createSlider(exhaustPage, "exhaustBodyGain", "Exhaust body", 0, 2, 0.01, "x",
		"Low/mid pipe and muffler resonance")
	createSlider(exhaustPage, "muffler", "Muffler amount", 0, 1, 0.01, "",
		"More muffling softens the exhaust tone")

	local routingPage = makePage("ROUTING")
	createCurveEditor(routingPage, {
		{ key = "rearEngineFeedCurve", label = "Engine sent to rear exhaust", shortName = "REAR FEED",
			min = 0.00, max = 1.25, unit = "x" },
	})
	createSlider(routingPage, "rearEngineFeedGain", "Rear engine feed limit", 0, 1.25, 0.01, "x",
		"Maximum amount of engine-bay signal sent to the rear emitter")
	createSlider(routingPage, "engineExhaustMix", "Engine / exhaust bias", 0, 1, 0.01, "",
		"Moves the internal balance between the two source voices")
	createSlider(routingPage, "engineExhaustSync", "Exhaust pulse in engine", 0, 0.50, 0.005, "",
		"Small shared pulse blend to keep both emitters rhythmically linked")

	local generalPage = makePage("GENERAL")
	createSlider(generalPage, "master", "Master output", 0, 1.5, 0.01, "x",
		"Overall limiter input level for all audio buses")
	createSlider(generalPage, "clip", "Output limiting", 0, 0.50, 0.005, "",
		"More limiting controls peaks; zero disables this limiter stage")
	createSlider(generalPage, "wind", "Wind and road noise", 0, 2, 0.01, "x",
		"Adds speed-reactive wind and tyre sound")

	local tabNames = { "ENGINE", "EXHAUST", "ROUTING", "GENERAL" }
	for index, name in ipairs(tabNames) do
		local tabButton = button(
			tabs,
			name,
			UDim2.new(0, 118, 1, 0),
			UDim2.fromOffset((index - 1) * 124, 0),
			index == 1
		)
		tabButton.MouseButton1Click:Connect(function()
			activePageName = name
			for pageName, page in pairs(pageMap) do
				page.Visible = pageName == name
			end
			for _, entry in ipairs(tabButtons) do
				entry.button.BackgroundColor3 = entry.name == name
					and COLORS.accentDark or COLORS.cardAlt
			end
		end)
		table.insert(tabButtons, { name = name, button = tabButton })
	end
	pageMap.ENGINE.Visible = true

	local function resetSettings()
		local defaults = configModule.Create()
		for key in pairs(settings) do
			settings[key] = nil
		end
		for key, value in pairs(defaults) do
			settings[key] = value
		end
		for _, refresh in ipairs(refreshers) do
			refresh()
		end
		markChanged()
	end

	resetButton.MouseButton1Click:Connect(resetSettings)
	exportButton.MouseButton1Click:Connect(function()
		print("[LFA AUDIO TUNING] Copy the following table into AudioTuningConfig.lua under AudioTuningConfig.Defaults:")
		print(configModule.ToLua(settings))
		footer.Text = "Config printed to Output. Copy it into AudioTuningConfig.lua to keep these values next time."
		footer.TextColor3 = COLORS.good
	end)

	local function setVisible(visible)
		panel.Visible = visible
		if visible then
			toggleButton.BackgroundColor3 = COLORS.accentDark
		else
			toggleButton.BackgroundColor3 = COLORS.panel
		end
	end

	toggleButton.MouseButton1Click:Connect(function()
		setVisible(not panel.Visible)
	end)
	closeButton.MouseButton1Click:Connect(function()
		setVisible(false)
	end)
	local keyboardConnection = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.F7 then
			setVisible(not panel.Visible)
		end
	end)

	return function()
		activeDrag = nil
		inputChangedConnection:Disconnect()
		inputEndedConnection:Disconnect()
		keyboardConnection:Disconnect()
		screenGui:Destroy()
	end
end

return AudioTuningUI
