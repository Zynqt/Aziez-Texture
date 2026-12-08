local Build = require(script.Parent.Parent.Utills.Build)
local Parse = require(script.Parent.Parent.Utills.Parse)
local UIUtills = require(script.Parent.Parent.Utills.UI)

local FADE_SECONDS = 0.2
local HUE_STEPS = 6
local EMPTY_COLOR = Color3.fromRGB(70, 72, 86)
local SWATCH_SIZE = 20
local make = Build.Make

local ColorPicker = {}
ColorPicker.__index = ColorPicker

local function hex(color: Color3): string
	return "#" .. color:ToHex():upper()
end

local function hueSequence(): ColorSequence
	local keypoints = {}
	for step = 0, HUE_STEPS do
		table.insert(keypoints, ColorSequenceKeypoint.new(step / HUE_STEPS, Color3.fromHSV(step / HUE_STEPS, 1, 1)))
	end
	return ColorSequence.new(keypoints)
end

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function isMove(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
end

-- A transparent button over `parent` that receives the mouse presses.
local function createHit(parent: Instance): TextButton
	return make("TextButton", {
		Name = "Hit",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
	}, parent)
end

local function createKnob(size: Vector2, cornerRadius: UDim, parent: Instance): Frame
	local knob = make("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundTransparency = 1,
	}, parent)
	make("UICorner", { CornerRadius = cornerRadius }, knob)
	make("UIStroke", { Color = Build.Text, Thickness = 2 }, knob)
	return knob
end

local function createButton(text: string, position: Vector2, width: number, parent: Instance): TextButton
	local button = make("TextButton", {
		Name = text,
		Position = UDim2.fromOffset(position.X, position.Y),
		Size = UDim2.fromOffset(width, 28),
		BackgroundColor3 = Build.Button,
		Text = text,
		TextColor3 = Build.Text,
		FontFace = Build.Font,
		TextSize = 16,
		AutoButtonColor = false,
	}, nil)
	Build.Corner(button)
	UIUtills.AddHover(button)
	button.Parent = parent
	return button
end

function ColorPicker.new(background: Frame)
	local panel = make("Frame", {
		Name = "ColorPicker",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(252, 292),
		BackgroundColor3 = Build.Panel,
		Visible = false,
	}, nil)
	Build.Corner(panel, 8)
	make("UIStroke", { Color = Build.Text, Transparency = 0.85, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, panel)
	Build.Label("Pick a color", 18, { Name = "Title", Position = UDim2.fromOffset(12, 10), Size = UDim2.fromOffset(228, 22) }, panel)

	-- saturation (left to right) and value (top to bottom) square
	local square = make("Frame", {
		Name = "Square",
		Position = UDim2.fromOffset(12, 40),
		Size = UDim2.fromOffset(228, 140),
		BackgroundColor3 = Color3.new(1, 0, 0),
	}, panel)
	Build.Corner(square)
	local white = make("Frame", { Name = "White", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1) }, square)
	make("UIGradient", { Transparency = NumberSequence.new(0, 1) }, white)
	Build.Corner(white)
	local black = make("Frame", { Name = "Black", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0) }, square)
	make("UIGradient", { Transparency = NumberSequence.new(1, 0), Rotation = 90 }, black)
	Build.Corner(black)
	local squareHit = createHit(square)
	local squareKnob = createKnob(Vector2.new(14, 14), UDim.new(1, 0), square)

	-- hue bar
	local hueBar = make("Frame", {
		Name = "HueBar",
		Position = UDim2.fromOffset(12, 188),
		Size = UDim2.fromOffset(228, 16),
		BackgroundColor3 = Color3.new(1, 1, 1),
	}, panel)
	make("UIGradient", { Color = hueSequence() }, hueBar)
	Build.Corner(hueBar)
	local hueHit = createHit(hueBar)
	local hueKnob = createKnob(Vector2.new(6, 22), UDim.new(0, 3), hueBar)

	-- preview and hex
	local preview = make("Frame", {
		Name = "Preview",
		Position = UDim2.fromOffset(12, 216),
		Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = Color3.new(1, 0, 0),
	}, panel)
	Build.Corner(preview)
	make("UIStroke", { Color = Build.Text, Transparency = 0.75, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, preview)
	local hexBox = make("TextBox", {
		Name = "Hex",
		Position = UDim2.fromOffset(48, 216),
		Size = UDim2.fromOffset(192, 28),
		BackgroundColor3 = Build.Button,
		TextColor3 = Build.Text,
		FontFace = Build.Font,
		TextSize = 16,
		ClearTextOnFocus = false,
		Text = "",
	}, nil)
	Build.Corner(hexBox)
	hexBox.Parent = panel

	local cancel = createButton("Cancel", Vector2.new(12, 252), 108, panel)
	local ok = createButton("OK", Vector2.new(132, 252), 108, panel)

	-- Covers the whole window while dragging, so the drag keeps working outside the square.
	local catcher = make("TextButton", {
		Name = "ColorPickerCatcher",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Active = true,
		Visible = false,
	}, nil)

	for _, dynamic in { square, hueBar, preview } do
		dynamic:SetAttribute("ThemeLocked", true) -- their colors are data, not theme
	end
	UIUtills.Capture(panel)
	-- Last children of the background, so they draw above everything else without ZIndex tricks.
	panel.Parent = background
	catcher.Parent = background

	local self = setmetatable({
		Panel = panel,
		Square = square,
		SquareKnob = squareKnob,
		HueBar = hueBar,
		HueKnob = hueKnob,
		Preview = preview,
		Hex = hexBox,
		Catcher = catcher,
		H = 0,
		S = 1,
		V = 1,
		Exact = nil, -- the color as given, until the user changes it (HSV round trips can be off by one)
		Options = nil,
		IsOpen = false,
		Dragging = nil,
	}, ColorPicker)

	self:Bind(squareHit, hueHit, cancel, ok)
	self:Render()
	return self
end

function ColorPicker:Bind(squareHit: TextButton, hueHit: TextButton, cancel: TextButton, ok: TextButton)
	local function pressOn(mode: string)
		return function(input: InputObject)
			if isPress(input) then
				self:StartDrag(mode, input.Position)
			end
		end
	end
	squareHit.InputBegan:Connect(pressOn("square"))
	hueHit.InputBegan:Connect(pressOn("hue"))

	self.Catcher.InputChanged:Connect(function(input)
		if self.Dragging and isMove(input) then
			self:Drag(input.Position)
		end
	end)
	self.Catcher.InputEnded:Connect(function(input)
		if isPress(input) then
			self:StopDrag()
		end
	end)
	self.Catcher.MouseLeave:Connect(function()
		self:StopDrag()
	end)

	self.Hex.FocusLost:Connect(function()
		local color = Parse.Color(self.Hex.Text)
		if color then
			self:SetColor(color)
		else
			self:Render()
		end
	end)
	cancel.MouseButton1Click:Connect(function()
		self:Close()
	end)
	ok.MouseButton1Click:Connect(function()
		self:Commit()
	end)
end

-- colour -------------------------------------------------------------------

function ColorPicker:GetColor(): Color3
	return self.Exact or Color3.fromHSV(self.H, self.S, self.V)
end

function ColorPicker:SetColor(color: Color3)
	local h, s, v = color:ToHSV()
	self.H = s > 0 and h or self.H -- grey has no hue, keep the last one
	self.S, self.V = s, v
	self.Exact = color
	self:Render()
end

-- Normalised 0-1 position of `position` inside `frame`.
local function within(frame: GuiObject, position: Vector3): (number, number)
	local x = (position.X - frame.AbsolutePosition.X) / math.max(frame.AbsoluteSize.X, 1)
	local y = (position.Y - frame.AbsolutePosition.Y) / math.max(frame.AbsoluteSize.Y, 1)
	return math.clamp(x, 0, 1), math.clamp(y, 0, 1)
end

function ColorPicker:StartDrag(mode: string, position: Vector3)
	self.Dragging = mode
	self.Catcher.Visible = true
	self:Drag(position)
end

function ColorPicker:StopDrag()
	self.Dragging = nil
	self.Catcher.Visible = false
end

function ColorPicker:Drag(position: Vector3)
	if self.Dragging == "square" then
		local x, y = within(self.Square, position)
		self.S, self.V = x, 1 - y
	elseif self.Dragging == "hue" then
		self.H = (within(self.HueBar, position))
	else
		return
	end
	self.Exact = nil
	self:Render()
end

function ColorPicker:Render()
	local color = self:GetColor()
	self.Square.BackgroundColor3 = Color3.fromHSV(self.H, 1, 1)
	self.SquareKnob.Position = UDim2.fromScale(self.S, 1 - self.V)
	self.HueKnob.Position = UDim2.fromScale(self.H, 0.5)
	self.Preview.BackgroundColor3 = color
	if not self.Hex:IsFocused() then
		self.Hex.Text = hex(color)
	end
end

-- open / close ---------------------------------------------------------------

-- options: Color (starting color) and OnPick (called with the color when OK is pressed).
function ColorPicker:Open(options: { Color: Color3, OnPick: (Color3) -> () })
	self.Options = options
	self:SetColor(options.Color)
	if not self.IsOpen then
		self.IsOpen = true
		UIUtills.Show(self.Panel, FADE_SECONDS)
	end
end

function ColorPicker:Close()
	if not self.IsOpen then
		return
	end
	self.IsOpen = false
	self.Options = nil
	self:StopDrag()
	UIUtills.Hide(self.Panel, FADE_SECONDS)
end

function ColorPicker:Commit()
	local options = self.Options
	local color = self:GetColor()
	self:Close()
	if options then
		options.OnPick(color)
	end
end

-- Puts a clickable swatch inside `box` that opens the picker on the box's current color.
-- Picking writes the hex into the box, then calls `onPick` (if given).
function ColorPicker:Attach(box: TextBox, onPick: ((Color3) -> ())?)
	local padding = box:FindFirstChildOfClass("UIPadding")
		or make("UIPadding", { PaddingRight = UDim.new(0, SWATCH_SIZE + 12) }, box)

	local swatch = make("TextButton", {
		Name = "PickColor",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, padding.PaddingRight.Offset - 6, 0.5, 0), -- padding also shifts children
		Size = UDim2.fromOffset(SWATCH_SIZE, SWATCH_SIZE),
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = EMPTY_COLOR,
	}, nil)
	swatch:SetAttribute("ThemeLocked", true)
	Build.Corner(swatch, 4)
	make("UIStroke", { Color = Build.Text, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, swatch)
	swatch.Parent = box

	local function sync()
		swatch.BackgroundColor3 = Parse.Color(box.Text) or EMPTY_COLOR
	end
	box:GetPropertyChangedSignal("Text"):Connect(sync)
	sync()

	swatch.MouseButton1Click:Connect(function()
		self:OpenFor(box, onPick)
	end)
end

-- Opens the picker on the color written in `box`; OK writes the hex back and calls `onPick`.
function ColorPicker:OpenFor(box: TextBox, onPick: ((Color3) -> ())?)
	self:Open({
		Color = Parse.Color(box.Text) or Color3.new(1, 1, 1),
		OnPick = function(color)
			box.Text = hex(color)
			if onPick then
				onPick(color)
			end
		end,
	})
end

return ColorPicker
