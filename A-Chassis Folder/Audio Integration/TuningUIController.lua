-- TuningUIController.lua
-- In-game, client-side live audio tuner for the Vehicle procedural sound system.
-- The controls write directly into the SoundSynthesis parameter table.

local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local TuningUIController = {}

local COLORS = {
	background = Color3.fromRGB(15, 18, 24),
	panel = Color3.fromRGB(23, 28, 37),
	panel2 = Color3.fromRGB(31, 38, 49),
	panel3 = Color3.fromRGB(39, 49, 63),
	text = Color3.fromRGB(232, 238, 246),
	muted = Color3.fromRGB(145, 158, 177),
	accent = Color3.fromRGB(91, 190, 255),
	accent2 = Color3.fromRGB(255, 166, 77),
	green = Color3.fromRGB(105, 220, 164),
	border = Color3.fromRGB(61, 73, 91),
}

local CURVES = {
	enginePitch = {
		key = "enginePitchCurve",
		label = "ENGINE PITCH",
		description = "Multiplier for the engine scream and intake formant as RPM rises.",
		min = 0.70,
		max = 1.60,
		unit = "x",
		color = COLORS.accent,
		points = {
			{x = 0.00, y = 1.00},
			{x = 0.30, y = 1.00},
			{x = 0.60, y = 1.00},
			{x = 0.80, y = 1.125},
			{x = 0.90, y = 1.211},
			{x = 1.00, y = 1.25},
		},
	},
	exhaustPitch = {
		key = "exhaustPitchCurve",
		label = "EXHAUST PITCH",
		description = "Changes exhaust pipe resonance by retuning the collector, chamber and tail delays.",
		min = 0.70,
		max = 1.60,
		unit = "x",
		color = COLORS.accent2,
		points = {
			{x = 0.00, y = 1.00},
			{x = 0.30, y = 1.00},
			{x = 0.60, y = 1.00},
			{x = 0.80, y = 1.125},
			{x = 0.90, y = 1.211},
			{x = 1.00, y = 1.25},
		},
	},
	engineLevel = {
		key = "engineLevelCurve",
		label = "ENGINE LEVEL",
		description = "Shapes the engine-bay output volume at each RPM, before the rear send.",
		min = 0.00,
		max = 2.00,
		unit = "x",
		color = COLORS.accent,
		points = {
			{x = 0.00, y = 1.00},
			{x = 0.30, y = 1.00},
			{x = 0.60, y = 1.00},
			{x = 0.80, y = 1.00},
			{x = 1.00, y = 1.00},
		},
	},
	exhaustLevel = {
		key = "exhaustLevelCurve",
		label = "EXHAUST LEVEL",
		description = "Shapes the original exhaust bus volume at each RPM, independently of the engine feed.",
		min = 0.00,
		max = 2.00,
		unit = "x",
		color = COLORS.accent2,
		points = {
			{x = 0.00, y = 1.00},
			{x = 0.30, y = 1.00},
			{x = 0.60, y = 1.00},
			{x = 0.80, y = 1.00},
			{x = 1.00, y = 1.00},
		},
	},
	rearFeed = {
		key = "rearEngineFeedCurve",
		label = "ENGINE TO REAR",
		description = "How much of the engine-bay voice is sent to the rear exhaust emitter at each RPM.",
		min = 0.00,
		max = 1.25,
		unit = "x",
		color = COLORS.green,
		points = {
			{x = 0.00, y = 0.00},
			{x = 0.30, y = 0.00},
			{x = 0.50, y = 0.20},
			{x = 0.70, y = 0.61},
			{x = 0.85, y = 0.88},
			{x = 1.00, y = 1.00},
		},
	},
	scream = {
		key = "engineScreamCurve",
		label = "SCREAM AMOUNT",
		description = "Shapes how strongly the engine firing-order scream comes through over the rev range.",
		min = 0.00,
		max = 2.00,
		unit = "x",
		color = COLORS.accent,
		points = {
			{x = 0.00, y = 1.00},
			{x = 0.25, y = 1.00},
			{x = 0.50, y = 1.00},
			{x = 0.75, y = 1.00},
			{x = 1.00, y = 1.00},
		},
	},
	exhaustDetail = {
		key = "exhaustDetailCurve",
		label = "EXHAUST DETAIL",
		description = "Shapes the upper exhaust harmonics independently at each RPM.",
		min = 0.00,
		max = 2.00,
		unit = "x",
		color = COLORS.accent2,
		points = {
			{x = 0.00, y = 1.00},
			{x = 0.30, y = 1.00},
			{x = 0.60, y = 1.00},
			{x = 0.80, y = 1.00},
			{x = 1.00, y = 1.00},
		},
	},
}

local DEFAULTS = {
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

local SLIDER_GROUPS = {
	mix = {
		{key = "engineBusOutputGain", label = "Engine output", min = 0, max = 2, step = 0.01, note = "Engine bay emitter level; the existing +30% engine lift remains applied."},
		{key = "exhaustBusOutputGain", label = "Exhaust output", min = 0, max = 2, step = 0.01, note = "Original exhaust bus level, separate from the engine feed."},
		{key = "rearEngineFeedGain", label = "Engine → rear exhaust", min = 0, max = 1.25, step = 0.01, note = "Overall amount of engine sound mixed into the rear emitter; the RPM graph shapes when it arrives."},
		{key = "master", label = "Master volume", min = 0, max = 1.5, step = 0.01, note = "Overall output level for both buses."},
		{key = "engineExhaustSync", label = "Engine / exhaust sync", min = 0, max = 0.25, step = 0.005, note = "Shared exhaust-pulse content in the engine-bay signal."},
	},
	tone = {
		{key = "engineRawness", label = "Engine rawness / bite", min = 0, max = 2, step = 0.01, note = "Amount of header texture, engine presence and sharp firing detail."},
		{key = "exhaustRaw", label = "Exhaust rawness / edge", min = 0, max = 2, step = 0.01, note = "Adds more attack and edge to the actual exhaust pulse."},
		{key = "engineScream", label = "Engine scream strength", min = 0, max = 0.35, step = 0.005, note = "Base gain of the RPM-tracking firing-order scream. Use its graph for RPM shaping."},
		{key = "intakeResonance", label = "Intake resonance", min = 0, max = 1.5, step = 0.01, note = "Strength of the moving intake formant."},
		{key = "exhaustDetail", label = "Exhaust upper detail", min = 0, max = 2, step = 0.01, note = "Level of the exhaust's own upper harmonic band. Use its graph for RPM shaping."},
		{key = "body", label = "Engine body resonance", min = 0, max = 5, step = 0.01, note = "Low / mid engine-bay body resonance."},
		{key = "muffler", label = "Muffler amount", min = 0, max = 1, step = 0.01, note = "Higher values make the pipe path more muffled."},
		{key = "chamberGain", label = "Exhaust chamber resonance", min = 0, max = 2, step = 0.01, note = "Strength of the exhaust chamber reflection."},
		{key = "clip", label = "Limiter / clipping", min = 0, max = 1, step = 0.01, note = "0 is least limiting; higher values apply stronger envelope limiting."},
	},
}

local function clonePoints(points)
	local result = {}
	for index, point in ipairs(points) do
		result[index] = {x = point.x, y = point.y}
	end
	return result
end

local activeDefaults = table.clone(DEFAULTS)
local activeCurveDefaults = {}

function TuningUIController.Prepare(params, profile)
	local tuning = profile and profile.tuning or {}
	activeDefaults = table.clone(DEFAULTS)
	for key, value in pairs(tuning.defaults or {}) do
		activeDefaults[key] = value
	end

	activeCurveDefaults = {}
	for _, curve in pairs(CURVES) do
		local configured = tuning.curves and tuning.curves[curve.key]
		activeCurveDefaults[curve.key] = type(configured) == "table"
			and clonePoints(configured)
			or clonePoints(curve.points)
		if type(params[curve.key]) ~= "table" then
			params[curve.key] = clonePoints(activeCurveDefaults[curve.key])
		end
	end

	for key, value in pairs(activeDefaults) do
		if params[key] == nil then
			params[key] = value
		end
	end
end

local function create(className, parent, properties)
	local object = Instance.new(className)
	for key, value in pairs(properties or {}) do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function addCorner(parent, radius)
	create("UICorner", parent, {CornerRadius = UDim.new(0, radius or 8)})
end

local function addStroke(parent, color, thickness, transparency)
	create("UIStroke", parent, {
		Color = color or COLORS.border,
		Thickness = thickness or 1,
		Transparency = transparency or 0,
	})
end

local function makeLabel(parent, text, position, size, color, textSize, font)
	return create("TextLabel", parent, {
		BackgroundTransparency = 1,
		Position = position,
		Size = size,
		Font = font or Enum.Font.Gotham,
		Text = text,
		TextColor3 = color or COLORS.text,
		TextSize = textSize or 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
	})
end

local function formatValue(value, step)
	if step and step < 0.01 then
		return string.format("%.3f", value)
	end
	return string.format("%.2f", value)
end

function TuningUIController.Start(playerGui, params, redline, profile)
	TuningUIController.Prepare(params, profile)
	local displayName = (profile and (profile.displayName or profile.id)) or "Vehicle"

	local screenGui = create("ScreenGui", playerGui, {
		Name = "VehicleAudioTuner",
		ResetOnSpawn = false,
		DisplayOrder = 30,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})

	local panel = create("Frame", screenGui, {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(900, 640),
		BackgroundColor3 = COLORS.background,
		BorderSizePixel = 0,
	})
	addCorner(panel, 12)
	addStroke(panel, COLORS.border, 1, 0.1)

	local scale = create("UIScale", panel, {Scale = 1})
	local camera = workspace.CurrentCamera
	if camera then
		local viewport = camera.ViewportSize
		scale.Scale = math.max(0.60, math.min(1, viewport.X / 980, viewport.Y / 700))
	end

	local header = create("Frame", panel, {
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, 58),
		BackgroundColor3 = COLORS.panel,
		BorderSizePixel = 0,
	})
	addCorner(header, 12)

	makeLabel(header, string.upper(displayName .. " AUDIO TUNER"), UDim2.fromOffset(20, 7), UDim2.fromOffset(420, 25), COLORS.text, 18, Enum.Font.GothamBold)
	makeLabel(header, "Changes affect the running sound immediately", UDim2.fromOffset(21, 31), UDim2.fromOffset(420, 18), COLORS.muted, 11)

	local closeButton = create("TextButton", header, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(34, 30),
		BackgroundColor3 = COLORS.panel3,
		BorderSizePixel = 0,
		Text = "×",
		TextColor3 = COLORS.text,
		TextSize = 21,
		Font = Enum.Font.GothamBold,
		AutoButtonColor = true,
	})
	addCorner(closeButton, 7)

	local resetButton = create("TextButton", header, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -58, 0.5, 0),
		Size = UDim2.fromOffset(90, 30),
		BackgroundColor3 = COLORS.panel3,
		BorderSizePixel = 0,
		Text = "RESET ALL",
		TextColor3 = COLORS.text,
		TextSize = 11,
		Font = Enum.Font.GothamBold,
		AutoButtonColor = true,
	})
	addCorner(resetButton, 7)

	local exportButton = create("TextButton", header, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -158, 0.5, 0),
		Size = UDim2.fromOffset(95, 30),
		BackgroundColor3 = COLORS.panel3,
		BorderSizePixel = 0,
		Text = "EXPORT",
		TextColor3 = COLORS.text,
		TextSize = 11,
		Font = Enum.Font.GothamBold,
		AutoButtonColor = true,
	})
	addCorner(exportButton, 7)

	local tabBar = create("Frame", panel, {
		Position = UDim2.fromOffset(14, 66),
		Size = UDim2.new(1, -28, 0, 36),
		BackgroundTransparency = 1,
	})
	local tabLayout = create("UIListLayout", tabBar, {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})

	local content = create("Frame", panel, {
		Position = UDim2.fromOffset(14, 110),
		Size = UDim2.new(1, -28, 1, -124),
		BackgroundTransparency = 1,
	})

	local openButton = create("TextButton", screenGui, {
		Name = "OpenTuner",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -16),
		Size = UDim2.fromOffset(170, 36),
		BackgroundColor3 = COLORS.panel,
		BorderSizePixel = 0,
		Text = string.upper(displayName .. " AUDIO TUNER [F7]"),
		TextColor3 = COLORS.text,
		TextSize = 11,
		Font = Enum.Font.GothamBold,
		Visible = false,
		AutoButtonColor = true,
	})
	addCorner(openButton, 8)
	addStroke(openButton, COLORS.accent, 1, 0.2)

	local pages = {}
	local currentTab = "curves"
	local activeControl = nil
	local currentCurveId = "enginePitch"
	local pointButtons = {}
	local pointLabels = {}
	local curveSegments = {}
	local selectedPoint = 1
	local controlsByKey = {}

	local function setOpen(isOpen)
		panel.Visible = isOpen
		openButton.Visible = not isOpen
	end

	local function setTab(tabName)
		currentTab = tabName
		for key, page in pairs(pages) do
			page.Visible = key == tabName
		end
		for _, child in ipairs(tabBar:GetChildren()) do
			if child:IsA("TextButton") then
				local active = child.Name == "Tab_" .. tabName
				child.BackgroundColor3 = active and COLORS.accent or COLORS.panel2
				child.TextColor3 = active and COLORS.background or COLORS.text
			end
		end
	end

	local function cloneDefaultCurves()
		for _, curve in pairs(CURVES) do
			params[curve.key] = clonePoints(activeCurveDefaults[curve.key] or curve.points)
		end
	end

	local function resetAll()
		for key, value in pairs(activeDefaults) do
			params[key] = value
		end
		cloneDefaultCurves()
		for _, update in pairs(controlsByKey) do
			update()
		end
	end

	local function getCurvePoints(curveId)
		local curve = CURVES[curveId]
		local points = params[curve.key]
		if type(points) ~= "table" or #points ~= #(activeCurveDefaults[curve.key] or curve.points) then
			points = clonePoints(activeCurveDefaults[curve.key] or curve.points)
			params[curve.key] = points
		end
		return points
	end

	local updateGraph
	local function buildCurvePage()
		local page = create("Frame", content, {
			Name = "CurvesPage",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Visible = false,
		})
		pages.curves = page

		makeLabel(page, "RPM CURVES", UDim2.fromOffset(4, 0), UDim2.fromOffset(180, 22), COLORS.muted, 11, Enum.Font.GothamBold)

		local curveButtons = create("Frame", page, {
			Position = UDim2.fromOffset(0, 28),
			Size = UDim2.new(1, 0, 0, 34),
			BackgroundTransparency = 1,
		})
		create("UIListLayout", curveButtons, {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 7),
			SortOrder = Enum.SortOrder.LayoutOrder,
		})

		local curveInfo = makeLabel(page, "", UDim2.fromOffset(4, 68), UDim2.new(1, -8, 0, 28), COLORS.text, 12)
		local instruction = makeLabel(page, "Drag a point up or down. Each point stays at its RPM marker.", UDim2.fromOffset(4, 96), UDim2.new(1, -8, 0, 20), COLORS.muted, 11)

		local graphFrame = create("Frame", page, {
			Position = UDim2.fromOffset(4, 124),
			Size = UDim2.new(1, -8, 1, -132),
			BackgroundColor3 = COLORS.panel,
			BorderSizePixel = 0,
		})
		addCorner(graphFrame, 9)
		addStroke(graphFrame, COLORS.border, 1, 0.25)

		local graph = create("Frame", graphFrame, {
			Position = UDim2.fromOffset(52, 18),
			Size = UDim2.new(1, -74, 1, -58),
			BackgroundColor3 = COLORS.panel2,
			BorderSizePixel = 0,
			ClipsDescendants = false,
		})
		addCorner(graph, 5)

		local yTop = makeLabel(graphFrame, "", UDim2.fromOffset(7, 12), UDim2.fromOffset(40, 18), COLORS.muted, 10)
		local yBottom = makeLabel(graphFrame, "", UDim2.new(0, 7, 1, -42), UDim2.fromOffset(40, 18), COLORS.muted, 10)
		local axisTitle = makeLabel(graphFrame, "MULTIPLIER / GAIN", UDim2.fromOffset(52, 0), UDim2.fromOffset(180, 15), COLORS.muted, 9)
		axisTitle.TextYAlignment = Enum.TextYAlignment.Top

		local xLabels = {}
		local function buildGrid()
			for index = 0, 4 do
				create("Frame", graph, {
					Position = UDim2.new(0, 0, index / 4, 0),
					Size = UDim2.new(1, 0, 0, 1),
					BackgroundColor3 = COLORS.border,
					BackgroundTransparency = 0.35,
					BorderSizePixel = 0,
				})
			end
			for index = 0, 5 do
				create("Frame", graph, {
					Position = UDim2.new(index / 5, 0, 0, 0),
					Size = UDim2.new(0, 1, 1, 0),
					BackgroundColor3 = COLORS.border,
					BackgroundTransparency = 0.48,
					BorderSizePixel = 0,
				})
				local label = makeLabel(graphFrame, "", UDim2.new(index / 5, 0, 1, -30), UDim2.fromOffset(70, 18), COLORS.muted, 9)
				label.AnchorPoint = Vector2.new(0.5, 0)
				table.insert(xLabels, label)
			end
		end
		buildGrid()

		local curveIds = {"enginePitch", "exhaustPitch", "engineLevel", "exhaustLevel", "rearFeed", "scream", "exhaustDetail"}
		for index, curveId in ipairs(curveIds) do
			local id = curveId
			local curve = CURVES[id]
			local button = create("TextButton", curveButtons, {
				Name = "Curve_" .. id,
				Size = UDim2.new(0, 115, 1, 0),
				BackgroundColor3 = COLORS.panel2,
				BorderSizePixel = 0,
				Text = curve.label,
				TextColor3 = COLORS.text,
				TextSize = 10,
				Font = Enum.Font.GothamBold,
				AutoButtonColor = true,
			})
			addCorner(button, 6)
			button.Activated:Connect(function()
				currentCurveId = id
				selectedPoint = 1
				updateGraph()
			end)
		end

		for index = 1, 6 do
			local segment = create("Frame", graph, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(1, 3),
				BackgroundColor3 = COLORS.accent,
				BorderSizePixel = 0,
				ZIndex = 2,
			})
			addCorner(segment, 2)
			curveSegments[index] = segment
		end

		for index = 1, 6 do
			local pointIndex = index
			local dot = create("TextButton", graph, {
				Name = "Point_" .. index,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(20, 20),
				BackgroundColor3 = COLORS.accent,
				BorderSizePixel = 0,
				Text = "",
				AutoButtonColor = false,
				ZIndex = 5,
			})
			addCorner(dot, 10)
			addStroke(dot, COLORS.background, 2, 0)
			pointButtons[index] = dot

			local label = create("TextLabel", graph, {
				Name = "PointValue_" .. index,
				AnchorPoint = Vector2.new(0.5, 1),
				Size = UDim2.fromOffset(66, 16),
				BackgroundColor3 = COLORS.panel3,
				BackgroundTransparency = 0.05,
				BorderSizePixel = 0,
				Text = "",
				TextColor3 = COLORS.text,
				TextSize = 10,
				Font = Enum.Font.GothamBold,
				ZIndex = 6,
			})
			addCorner(label, 4)
			pointLabels[index] = label

			dot.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch then
					activeControl = {kind = "point", index = pointIndex}
					selectedPoint = pointIndex
					updateGraph()
				end
			end)
		end

		updateGraph = function()
			local curve = CURVES[currentCurveId]
			local points = getCurvePoints(currentCurveId)
			curveInfo.Text = curve.label .. "  •  " .. curve.description
			yTop.Text = formatValue(curve.max) .. curve.unit
			yBottom.Text = formatValue(curve.min) .. curve.unit
			for index, label in ipairs(xLabels) do
				local rpmValue = math.floor((redline or 9000) * ((index - 1) / 5) / 100) * 100
				label.Text = tostring(rpmValue) .. " rpm"
				label.Position = UDim2.fromOffset(
					graph.Position.X.Offset + ((index - 1) / 5) * graph.AbsoluteSize.X,
					graphFrame.AbsoluteSize.Y - 24)
			end

			for index, dot in ipairs(pointButtons) do
				local point = points[index]
				if point then
					local yAlpha = math.clamp((point.y - curve.min) / (curve.max - curve.min), 0, 1)
					local px = point.x * graph.AbsoluteSize.X
					local py = (1 - yAlpha) * graph.AbsoluteSize.Y
					dot.Visible = true
					dot.Position = UDim2.fromOffset(px, py)
					dot.BackgroundColor3 = index == selectedPoint and COLORS.accent2 or curve.color
					local label = pointLabels[index]
					label.Visible = true
					label.Text = formatValue(point.y) .. curve.unit
					label.Position = UDim2.fromOffset(px, math.max(18, py - 12))
				else
					dot.Visible = false
					pointLabels[index].Visible = false
				end
			end

			for index, segment in ipairs(curveSegments) do
				local left = points[index]
				local right = points[index + 1]
				if left and right then
					local leftY = (left.y - curve.min) / (curve.max - curve.min)
					local rightY = (right.y - curve.min) / (curve.max - curve.min)
					local x0 = left.x * graph.AbsoluteSize.X
					local x1 = right.x * graph.AbsoluteSize.X
					local y0 = (1 - leftY) * graph.AbsoluteSize.Y
					local y1 = (1 - rightY) * graph.AbsoluteSize.Y
					local dx = x1 - x0
					local dy = y1 - y0
					segment.Visible = true
					segment.Position = UDim2.fromOffset((x0 + x1) * 0.5, (y0 + y1) * 0.5)
					segment.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy), 3)
					segment.Rotation = math.deg(math.atan2(dy, dx))
					segment.BackgroundColor3 = curve.color
				else
					segment.Visible = false
				end
			end

			for key, child in pairs(curveButtons:GetChildren()) do
				if child:IsA("TextButton") then
					local active = child.Name == "Curve_" .. currentCurveId
					child.BackgroundColor3 = active and COLORS.accent or COLORS.panel2
					child.TextColor3 = active and COLORS.background or COLORS.text
				end
			end
		end

		return updateGraph, graph, curveInfo
	end

	local _, graphObject = buildCurvePage()

	local function createSliderRow(parent, spec)
		local row = create("Frame", parent, {
			Size = UDim2.new(1, -8, 0, 60),
			BackgroundColor3 = COLORS.panel,
			BorderSizePixel = 0,
		})
		addCorner(row, 7)

		makeLabel(row, spec.label, UDim2.fromOffset(12, 4), UDim2.fromOffset(210, 22), COLORS.text, 12, Enum.Font.GothamBold)
		makeLabel(row, spec.note or "", UDim2.fromOffset(12, 29), UDim2.fromOffset(210, 22), COLORS.muted, 9)

		local track = create("TextButton", row, {
			Position = UDim2.fromOffset(230, 23),
			Size = UDim2.fromOffset(480, 14),
			BackgroundColor3 = COLORS.panel3,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
		})
		addCorner(track, 7)
		local fill = create("Frame", track, {
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = COLORS.accent,
			BorderSizePixel = 0,
			Active = false,
		})
		addCorner(fill, 7)
		local knob = create("Frame", track, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromOffset(14, 22),
			BackgroundColor3 = COLORS.text,
			BorderSizePixel = 0,
			Active = false,
		})
		addCorner(knob, 6)

		local valueBox = create("TextBox", row, {
			Position = UDim2.fromOffset(730, 13),
			Size = UDim2.fromOffset(100, 34),
			BackgroundColor3 = COLORS.panel2,
			BorderSizePixel = 0,
			Text = "",
			TextColor3 = COLORS.text,
			TextSize = 12,
			Font = Enum.Font.GothamBold,
			ClearTextOnFocus = false,
			PlaceholderText = "value",
		})
		addCorner(valueBox, 6)
		addStroke(valueBox, COLORS.border, 1, 0.4)

		local function setValue(value)
			value = math.clamp(value, spec.min, spec.max)
			if spec.step then
				value = math.floor(value / spec.step + 0.5) * spec.step
			end
			value = math.clamp(value, spec.min, spec.max)
			params[spec.key] = value
			local alpha = (value - spec.min) / (spec.max - spec.min)
			fill.Size = UDim2.fromScale(alpha, 1)
			knob.Position = UDim2.fromScale(alpha, 0.5)
			valueBox.Text = formatValue(value, spec.step)
		end

		local function updateFromPointer(input)
			local width = math.max(1, track.AbsoluteSize.X)
			local alpha = math.clamp((input.Position.X - track.AbsolutePosition.X) / width, 0, 1)
			setValue(spec.min + alpha * (spec.max - spec.min))
		end

		track.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				activeControl = {kind = "slider", update = updateFromPointer}
				updateFromPointer(input)
			end
		end)

		valueBox.FocusLost:Connect(function()
			local value = tonumber(valueBox.Text)
			if value then
				setValue(value)
			else
				setValue(tonumber(params[spec.key]) or spec.min)
			end
		end)

		setValue(tonumber(params[spec.key]) or spec.min)
		controlsByKey[spec.key] = function()
			setValue(tonumber(params[spec.key]) or spec.min)
		end
		return row
	end

	local function buildSliderPage(tabName, specs, titleText)
		local page = create("ScrollingFrame", content, {
			Name = tabName .. "Page",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 6,
			ScrollBarImageColor3 = COLORS.muted,
			CanvasSize = UDim2.fromOffset(0, #specs * 68 + 42),
			Visible = false,
		})
		pages[tabName] = page
		makeLabel(page, titleText, UDim2.fromOffset(4, 0), UDim2.new(1, -8, 0, 25), COLORS.muted, 11, Enum.Font.GothamBold)
		local list = create("Frame", page, {
			Position = UDim2.fromOffset(0, 30),
			Size = UDim2.new(1, -10, 0, #specs * 68),
			BackgroundTransparency = 1,
		})
		create("UIListLayout", list, {
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		})
		for _, spec in ipairs(specs) do
			createSliderRow(list, spec)
		end
	end

	buildSliderPage("mix", SLIDER_GROUPS.mix, "BUS LEVELS AND SPATIAL BLEND")
	buildSliderPage("tone", SLIDER_GROUPS.tone, "TONE SHAPING AND DYNAMICS")

	local function buildPresetPage()
		local page = create("Frame", content, {
			Name = "PresetsPage",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Visible = false,
		})
		pages.presets = page

		makeLabel(page, "QUICK STARTS", UDim2.fromOffset(4, 0), UDim2.fromOffset(220, 22), COLORS.muted, 11, Enum.Font.GothamBold)
		makeLabel(page, "These change the live controls. They do not overwrite your ModuleScripts.", UDim2.fromOffset(4, 25), UDim2.new(1, -8, 0, 22), COLORS.muted, 11)

		local function presetButton(text, y, callback)
			local button = create("TextButton", page, {
				Position = UDim2.fromOffset(4, y),
				Size = UDim2.fromOffset(245, 42),
				BackgroundColor3 = COLORS.panel2,
				BorderSizePixel = 0,
				Text = text,
				TextColor3 = COLORS.text,
				TextSize = 11,
				Font = Enum.Font.GothamBold,
				AutoButtonColor = true,
			})
			addCorner(button, 7)
			addStroke(button, COLORS.border, 1, 0.3)
			button.Activated:Connect(callback)
		end

		presetButton("PROFILE BASELINE  /  RESET", 60, function()
			resetAll()
		end)
		presetButton("HIGH-RPM ENGINE SCREAM", 112, function()
			params.engineScream = 0.22
			params.engineRawness = 1.35
			params.enginePitchCurve[4].y = 1.22
			params.enginePitchCurve[5].y = 1.32
			params.enginePitchCurve[6].y = 1.42
			params.engineScreamCurve[4].y = 1.3
			params.engineScreamCurve[5].y = 1.6
			for _, update in pairs(controlsByKey) do update() end
			if updateGraph then updateGraph() end
		end)
		presetButton("RAW REAR EXHAUST", 164, function()
			params.exhaustRaw = 0.85
			params.exhaustDetail = 1.35
			params.exhaustBusOutputGain = 1.05
			params.rearEngineFeedGain = 1.0
			params.rearEngineFeedCurve[5].y = 1.15
			params.rearEngineFeedCurve[6].y = 1.25
			for _, update in pairs(controlsByKey) do update() end
			if updateGraph then updateGraph() end
		end)

		makeLabel(page, "EXPORT / KEEP YOUR TUNE", UDim2.fromOffset(4, 232), UDim2.fromOffset(260, 22), COLORS.muted, 11, Enum.Font.GothamBold)
		makeLabel(page, "EXPORT prints replacement defaults and curves for VehicleAudioConfig. Copy them under the tuning table to keep the values after restarting.", UDim2.fromOffset(4, 258), UDim2.new(1, -8, 0, 42), COLORS.text, 11)
		makeLabel(page, "Runtime edits are local to this play session; they are not saved to Roblox DataStores or the place file.", UDim2.fromOffset(4, 306), UDim2.new(1, -8, 0, 36), COLORS.muted, 10)
	end

	buildPresetPage()

	local tabNames = {
		{key = "curves", label = "RPM CURVES"},
		{key = "mix", label = "MIX / ROUTING"},
		{key = "tone", label = "TONE / RAWNESS"},
		{key = "presets", label = "PRESETS / EXPORT"},
	}
	for index, tab in ipairs(tabNames) do
		local tabKey = tab.key
		local tabLabel = tab.label
		local button = create("TextButton", tabBar, {
			Name = "Tab_" .. tabKey,
			Size = UDim2.fromOffset(190, 32),
			BackgroundColor3 = COLORS.panel2,
			BorderSizePixel = 0,
			Text = tabLabel,
			TextColor3 = COLORS.text,
			TextSize = 10,
			Font = Enum.Font.GothamBold,
			AutoButtonColor = true,
			LayoutOrder = index,
		})
		addCorner(button, 6)
		button.Activated:Connect(function()
			setTab(tabKey)
			if tabKey == "curves" then
				task.defer(updateGraph)
			end
		end)
	end

	local function serialiseCurve(points)
		local rows = {}
		for _, point in ipairs(points) do
			table.insert(rows, string.format("{x=%.3f, y=%.4f}", point.x, point.y))
		end
		return "{" .. table.concat(rows, ", ") .. "}"
	end

	local function exportPreset()
		local lines = {
			"-- Tuning export for " .. displayName .. ".",
			"-- Replace the defaults and curves tables inside tuning in VehicleAudioConfig.",
			"defaults = {",
		}
		local scalarKeys = {}
		for key in pairs(activeDefaults) do table.insert(scalarKeys, key) end
		table.sort(scalarKeys)
		for _, key in ipairs(scalarKeys) do
			table.insert(lines, string.format("\t%s = %.5f,", key, tonumber(params[key]) or 0))
		end
		table.insert(lines, "},")
		table.insert(lines, "curves = {")
		local curveKeys = {"enginePitch", "exhaustPitch", "engineLevel", "exhaustLevel", "rearFeed", "scream", "exhaustDetail"}
		for _, id in ipairs(curveKeys) do
			local curve = CURVES[id]
			table.insert(lines, string.format("\t%s = %s,", curve.key, serialiseCurve(params[curve.key])))
		end
		table.insert(lines, "},")
		print("[VehicleAudio Tuner] Exported configuration values for " .. displayName .. ":\n" .. table.concat(lines, "\n"))
		setTab("presets")
	end

	resetButton.Activated:Connect(function()
		resetAll()
		if updateGraph then updateGraph() end
	end)
	exportButton.Activated:Connect(exportPreset)
	closeButton.Activated:Connect(function() setOpen(false) end)
	openButton.Activated:Connect(function() setOpen(true) end)

	local inputChangedConnection = UserInputService.InputChanged:Connect(function(input)
		if not activeControl then return end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement
			and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if activeControl.kind == "point" then
			local curve = CURVES[currentCurveId]
			local points = getCurvePoints(currentCurveId)
			local point = points[activeControl.index]
			if point and graphObject and graphObject.AbsoluteSize.Y > 0 then
				local alpha = 1 - (input.Position.Y - graphObject.AbsolutePosition.Y) / graphObject.AbsoluteSize.Y
				alpha = math.clamp(alpha, 0, 1)
				point.y = curve.min + alpha * (curve.max - curve.min)
				point.y = math.floor(point.y * 100 + 0.5) / 100
				selectedPoint = activeControl.index
				updateGraph()
			end
		elseif activeControl.kind == "slider" then
			activeControl.update(input)
		end
	end)

	local inputEndedConnection = UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			activeControl = nil
		end
	end)

	local inputBeganConnection = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end
		if input.KeyCode == Enum.KeyCode.F7 then
			setOpen(not panel.Visible)
		end
	end)

	setTab("curves")
	setOpen(true)

	-- Return cleanup immediately instead of yielding here. If the optional
	-- LocalScript is disabled, its owner can always unregister this UI cleanly.
	local destroyed = false
	local initialUpdateConnection
	initialUpdateConnection = RunService.RenderStepped:Connect(function()
		if initialUpdateConnection then
			initialUpdateConnection:Disconnect()
			initialUpdateConnection = nil
		end
		if not destroyed then
			updateGraph()
		end
	end)

	return function()
		if destroyed then return end
		destroyed = true
		if initialUpdateConnection then initialUpdateConnection:Disconnect() end
		if inputChangedConnection then inputChangedConnection:Disconnect() end
		if inputEndedConnection then inputEndedConnection:Disconnect() end
		if inputBeganConnection then inputBeganConnection:Disconnect() end
		if screenGui then screenGui:Destroy() end
	end
end

return TuningUIController
