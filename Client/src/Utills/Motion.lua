local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UIUtills = require(script.Parent.UI)

local Back = Enum.EasingStyle.Back
local Quint = Enum.EasingStyle.Quint
local Quad = Enum.EasingStyle.Quad
local Sine = Enum.EasingStyle.Sine
local Out = Enum.EasingDirection.Out

local Motion = {}

-- Tweens `instance` with every duration scaled by the Animation speed setting.
function Motion.Tween(
	instance: Instance,
	seconds: number,
	style: Enum.EasingStyle,
	goal: { [string]: any },
	direction: Enum.EasingDirection?,
	delay: number?
): Tween
	local info = TweenInfo.new(
		UIUtills.Duration(seconds),
		style,
		direction or Out,
		0,
		false,
		UIUtills.Duration(delay or 0)
	)
	local tween = TweenService:Create(instance, info, goal)
	tween:Play()
	return tween
end

-- Scaling ------------------------------------------------------------------

export type Scaler = {
	Set: (name: string, value: number) -> (),
	To: (name: string, goal: number, seconds: number, style: Enum.EasingStyle, direction: Enum.EasingDirection?, delay: number?) -> Tween,
}

local scalers: { [GuiObject]: Scaler } = setmetatable({}, { __mode = "k" })

-- One UIScale per object whose scale is the product of named factors (Hover, Press, Enter...),
-- so independent animations never fight over the same property.
function Motion.Scaler(target: GuiObject): Scaler
	local existing = scalers[target]
	if existing then
		return existing
	end

	local scale = Instance.new("UIScale")
	scale.Name = "MotionScale"
	local values: { [string]: NumberValue } = {}
	local running: { [string]: Tween } = {}

	local function apply()
		local product = 1
		for _, value in values do
			product *= value.Value
		end
		scale.Scale = math.max(product, 0.001)
	end

	local function factor(name: string): NumberValue
		local value = values[name]
		if not value then
			value = Instance.new("NumberValue")
			value.Name = name
			value.Value = 1
			value.Parent = scale
			value.Changed:Connect(apply)
			values[name] = value
		end
		return value
	end

	local scaler = {} :: Scaler
	function scaler.Set(name: string, value: number)
		if running[name] then
			running[name]:Cancel()
		end
		factor(name).Value = value
	end
	function scaler.To(name: string, goal: number, seconds: number, style: Enum.EasingStyle, direction: Enum.EasingDirection?, delay: number?): Tween
		if running[name] then
			running[name]:Cancel()
		end
		local tween = Motion.Tween(factor(name), seconds, style, { Value = goal }, direction, delay)
		running[name] = tween
		return tween
	end

	scale.Parent = target
	scalers[target] = scaler
	return scaler
end

-- The combined UIScale of `gui` and everything above it. On-screen pixels divided by this are the
-- offset units that `gui`'s children are laid out in.
function Motion.ScaleOf(gui: GuiObject): number
	local scale = 1
	local node: Instance? = gui
	while node do
		for _, child in node:GetChildren() do
			if child:IsA("UIScale") then
				scale *= child.Scale
			end
		end
		node = node.Parent
	end
	return math.max(scale, 0.001)
end

-- Moves the anchor to the center without moving the object, so it scales and rotates around its middle.
function Motion.Center(gui: GuiObject)
	local anchor = gui.AnchorPoint
	if anchor == Vector2.new(0.5, 0.5) then
		return
	end
	local size, position = gui.Size, gui.Position
	local shiftX, shiftY = 0.5 - anchor.X, 0.5 - anchor.Y
	gui.Position = UDim2.new(
		position.X.Scale + size.X.Scale * shiftX,
		position.X.Offset + size.X.Offset * shiftX,
		position.Y.Scale + size.Y.Scale * shiftY,
		position.Y.Offset + size.Y.Offset * shiftY
	)
	gui.AnchorPoint = Vector2.new(0.5, 0.5)
end

-- Spotlight -----------------------------------------------------------------

-- Lets a card scale without pushing its neighbors around: the layout positions a fixed
-- invisible slot, and the card (renamed "Face") floats inside it. The click target stays on the slot,
-- so the hover never flickers at the card's edges while the card moves.
function Motion.Slot(card: GuiObject): Frame
	local parent = card.Parent
	local button = card:FindFirstChild("Button")

	local slot = Instance.new("Frame")
	slot.Name = "Slot"
	slot.BackgroundTransparency = 1
	slot.BorderSizePixel = 0
	slot.Size = card.Size
	slot.LayoutOrder = card.LayoutOrder

	card.Name = "Face"
	card.LayoutOrder = 0
	card.Size = UDim2.fromScale(1, 1)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Parent = slot
	if button then
		button.Size = UDim2.fromScale(1, 1)
		button.Position = UDim2.new()
		button.Parent = slot
	end
	slot.Parent = parent
	return slot
end

local LIGHT_IMAGE = "rbxassetid://14524112040"

-- A soft round light inside `face`, clipped to its bounds, that the hover moves under the mouse.
local function createLight(face: GuiObject): ImageLabel
	local clip = Instance.new("Frame")
	clip.Name = "Spotlight"
	clip.Active = false
	clip.BackgroundTransparency = 1
	clip.BorderSizePixel = 0
	clip.ClipsDescendants = true
	clip.Size = UDim2.fromScale(1, 1)
	clip.ZIndex = 20

	local light = Instance.new("ImageLabel")
	light.Name = "Light"
	light.Active = false
	light.AnchorPoint = Vector2.new(0.5, 0.5)
	light.BackgroundTransparency = 1
	light.Image = LIGHT_IMAGE
	light.ImageColor3 = Color3.new(1, 1, 1)
	light.ImageTransparency = 1
	light.ZIndex = 20
	light.Parent = clip

	clip.Parent = face
	return light
end

export type SpotlightOptions = {
	Scale: number?, -- size while hovered
	PressScale: number?, -- size while the button is held down
	Pull: number?, -- pixels the face leans toward the mouse
	Reach: number?, -- how much the edge nearest the mouse stretches out to it (0.06 = 6%)
	Rotation: number?, -- degrees the face turns so the corner nearest the mouse reaches it
	Light: number?, -- brightness of the light under the mouse, 0 turns it off
	Layers: { [GuiObject]: number }?, -- children that follow further (depth > 1) or less (< 1) than the face
	Stroke: UIStroke?, -- border that brightens on hover
}

-- While the mouse is over `button`, `face` reaches for it: it leans toward the cursor, the edge
-- nearest the cursor stretches out to meet it, the nearest corner turns toward it, layered children
-- follow at their own depth, and a soft light sits under the cursor. `face` must have its anchor in the center.
function Motion.AddSpotlight(button: GuiButton, face: GuiObject, options: SpotlightOptions?)
	local config = options or {}
	local hoverScale = config.Scale or 1.04
	local pressScale = config.PressScale or 0.95
	local pull = config.Pull or 7
	local reach = config.Reach or 0.06
	local maxRotation = config.Rotation or 4
	local brightness = config.Light or 0.14
	local stroke = config.Stroke
	local strokeRest = stroke and stroke.Transparency

	local scaler = Motion.Scaler(face)
	local light = brightness > 0 and createLight(face) or nil
	local restPosition, restSize = face.Position, face.Size
	local layers = {}
	for layer, depth in config.Layers or {} do
		layers[layer] = { Rest = layer.Position, Depth = depth }
	end

	-- DX and DY run from -1 to 1 across the face; Glow fades the light in and out.
	local pose = { DX = 0, DY = 0, Glow = 0 }
	local goal = { DX = 0, DY = 0, Glow = 0 }
	local hovering = false
	local connection: RBXScriptConnection?
	local size = Vector2.zero -- the button's size at rest, measured on hover

	local function render()
		local dx, dy = pose.DX, pose.DY
		local stretchX, stretchY = 1 + reach * math.abs(dx), 1 + reach * math.abs(dy)
		-- shift by half the stretch so the far edge stays put and only the near edge reaches out
		local shiftX = dx * pull + math.sign(dx) * size.X * (stretchX - 1) / 2
		local shiftY = dy * pull + math.sign(dy) * size.Y * (stretchY - 1) / 2
		face.Size = UDim2.new(restSize.X.Scale * stretchX, restSize.X.Offset * stretchX, restSize.Y.Scale * stretchY, restSize.Y.Offset * stretchY)
		face.Position = restPosition + UDim2.fromOffset(shiftX, shiftY)
		face.Rotation = -dx * dy * maxRotation
		for layer, info in layers do
			local extra = info.Depth - 1
			layer.Position = info.Rest + UDim2.fromOffset(dx * pull * extra, dy * pull * extra)
		end
		if light then
			light.Position = UDim2.fromScale((dx + 1) / 2, (dy + 1) / 2)
			light.ImageTransparency = 1 - brightness * pose.Glow
		end
	end

	local function stop()
		if connection then
			connection:Disconnect()
			connection = nil
		end
	end

	local function settle(dt: number)
		local alpha = 1 - math.exp(-dt * 14)
		local moving = false
		for key, target in goal do
			local delta = target - pose[key]
			pose[key] += delta * alpha
			if math.abs(delta) > 0.002 then
				moving = true
			end
		end
		render()
		if not moving and not hovering then
			stop()
		end
	end

	local function start()
		if not connection then
			connection = RunService.Heartbeat:Connect(settle)
		end
	end

	-- x and y are the mouse position in the same space as AbsolutePosition.
	local function aim(x: number, y: number)
		local center = button.AbsolutePosition + button.AbsoluteSize / 2
		goal.DX = math.clamp((x - center.X) / math.max(size.X / 2, 1), -1, 1)
		goal.DY = math.clamp((y - center.Y) / math.max(size.Y / 2, 1), -1, 1)
	end

	local function enter(x: number, y: number)
		if UIUtills.Duration(1) == 0 then
			return
		end
		hovering = true
		if math.abs(pose.DX) + math.abs(pose.DY) < 0.05 then
			size = button.AbsoluteSize
		end
		aim(x, y)
		if light then
			local diameter = math.min(size.X, size.Y) * 1.8
			diameter /= Motion.ScaleOf(button) -- size is on-screen pixels, the light is sized in scaled units
			light.Size = UDim2.fromOffset(diameter, diameter)
		end
		goal.Glow = 1
		scaler.To("Hover", hoverScale, 0.35, Quint)
		start()
		if stroke then
			Motion.Tween(stroke, 0.2, Sine, { Transparency = 0.55 })
		end
	end
	local function leave()
		hovering = false
		goal.DX, goal.DY, goal.Glow = 0, 0, 0
		scaler.To("Hover", 1, 0.45, Back)
		scaler.To("Press", 1, 0.3, Quint)
		if stroke then
			Motion.Tween(stroke, 0.3, Sine, { Transparency = stroke:GetAttribute("Orig_Transparency") or strokeRest })
		end
		start()
	end
	button.MouseEnter:Connect(enter)
	button.MouseLeave:Connect(leave)
	button.MouseMoved:Connect(function(x: number, y: number)
		if hovering then
			aim(x, y)
		end
	end)
	button.MouseButton1Down:Connect(function()
		scaler.To("Press", pressScale, 0.1, Quad)
	end)
	button.MouseButton1Up:Connect(function()
		scaler.To("Press", 1, 0.4, Back)
	end)
	face.Destroying:Connect(function()
		hovering = false
		stop()
	end)

	return { Enter = enter, Leave = leave, Aim = aim, Pose = pose }
end

-- A plain button that reaches for the mouse as itself.
function Motion.AddButtonSpotlight(button: GuiButton)
	Motion.Center(button)
	return Motion.AddSpotlight(button, button, { Scale = 1.03, PressScale = 0.94, Pull = 3, Reach = 0.04, Rotation = 2, Light = 0.18 })
end

-- A quick pop to confirm something happened, like a copy.
function Motion.Pulse(gui: GuiObject)
	local scaler = Motion.Scaler(gui)
	scaler.To("Pulse", 1.14, 0.1, Quad).Completed:Once(function()
		scaler.To("Pulse", 1, 0.55, Back)
	end)
end

-- Entrances -----------------------------------------------------------------

-- Pops `subject` in from a smaller size with an overshoot.
function Motion.PopIn(subject: GuiObject, from: number?, delay: number?)
	local scaler = Motion.Scaler(subject)
	if UIUtills.Duration(1) == 0 then
		scaler.Set("Enter", 1)
		return
	end
	scaler.Set("Enter", from or 0.6)
	scaler.To("Enter", 1, 0.55, Back, Out, delay)
end

local function restPosition(gui: GuiObject): UDim2
	local rest = gui:GetAttribute("RestPosition")
	if rest == nil then
		rest = gui.Position
		gui:SetAttribute("RestPosition", rest)
	end
	return rest
end

-- Slides `gui` to where it was designed, starting `from` pixels away.
function Motion.SlideIn(gui: GuiObject, from: Vector2, seconds: number?, delay: number?)
	local rest = restPosition(gui)
	if UIUtills.Duration(1) == 0 then
		gui.Position = rest
		return
	end
	gui.Position = rest + UDim2.fromOffset(from.X, from.Y)
	Motion.Tween(gui, seconds or 0.5, Quint, { Position = rest }, Out, delay)
end

-- Slides `gui` `to` pixels away from where it was designed.
function Motion.SlideOut(gui: GuiObject, to: Vector2, seconds: number?)
	Motion.Tween(gui, seconds or 0.2, Quad, { Position = restPosition(gui) + UDim2.fromOffset(to.X, to.Y) })
end

-- Gentle up and down drift. Call again after changing the animation speed.
local floats: { [GuiObject]: Tween } = setmetatable({}, { __mode = "k" })

function Motion.StopFloat(gui: GuiObject)
	local running = floats[gui]
	if running then
		running:Cancel()
		floats[gui] = nil
	end
end

function Motion.Float(gui: GuiObject, amplitude: number, period: number)
	Motion.StopFloat(gui)
	local rest = restPosition(gui)
	gui.Position = rest
	local seconds = UIUtills.Duration(period)
	if seconds == 0 then
		return
	end
	local info = TweenInfo.new(seconds, Sine, Enum.EasingDirection.InOut, -1, true)
	local tween = TweenService:Create(gui, info, { Position = rest - UDim2.fromOffset(0, amplitude) })
	floats[gui] = tween
	tween:Play()
end

-- What plays once when the plugin opens: the side bar glides in and its icons pop one by one.
function Motion.Intro(background: GuiObject)
	local sideTab = background:FindFirstChild("SideTab")
	if not sideTab then
		return
	end
	Motion.SlideIn(sideTab, Vector2.new(-44, 0), 0.9)
	local index = 0
	for _, button in sideTab:GetChildren() do
		local icon = button:IsA("GuiButton") and button:FindFirstChild("Icon")
		if icon then
			index += 1
			Motion.PopIn(icon, 0.1, 0.15 + index * 0.1)
		end
	end
end

return Motion
