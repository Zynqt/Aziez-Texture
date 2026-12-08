-- Slow, quiet motion behind the interface so it never feels like a flat panel:
-- a faint band of the accent color that glides across, and a few small dots that drift upward.
-- It sits behind every tab, follows the accent color, pauses while the window is closed or collapsed,
-- and stands still when the animation speed is 0.
local RunService = game:GetService("RunService")

local Build = require(script.Parent.Parent.Utills.Build)
local UIUtills = require(script.Parent.Parent.Utills.UI)

local CORNER = 12
local SHEEN = { Angle = 28, Opacity = 0.07, Seconds = 16, Travel = 0.9 }
local DOTS = { Count = 16, MinSize = 3, MaxSize = 7, Rise = { 0.01, 0.028 }, Sway = { 0.008, 0.022 }, Alpha = { 0.86, 0.95 } }
local DOT_TINT = 0.55 -- how far the dots are pulled from the accent toward white

local Ambient = {}
Ambient.__index = Ambient

local function createDot(layer: Frame, random: Random)
	local size = random:NextInteger(DOTS.MinSize, DOTS.MaxSize)
	local frame = Build.Make("Frame", {
		Name = "Dot",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = random:NextNumber(DOTS.Alpha[1], DOTS.Alpha[2]),
		BorderSizePixel = 0,
		ZIndex = -1,
	}, layer)
	Build.Corner(frame, size)
	return {
		Frame = frame,
		X = random:NextNumber(),
		Y = random:NextNumber(),
		Rise = random:NextNumber(DOTS.Rise[1], DOTS.Rise[2]),
		Sway = random:NextNumber(DOTS.Sway[1], DOTS.Sway[2]),
		Rate = random:NextNumber(0.4, 1.1),
		Phase = random:NextNumber(0, math.pi * 2),
	}
end

function Ambient.new(background: Frame, settings, window)
	local random = Random.new()
	local layer = Build.Make("Frame", {
		Name = "Ambient",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Active = false,
		ZIndex = -1, -- above the background image, below every tab
	}, background)
	Build.Corner(layer, CORNER)

	local sheen = Build.Make("Frame", {
		Name = "Sheen",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ZIndex = -1,
	}, layer)
	local gradient = Build.Make("UIGradient", {
		Rotation = SHEEN.Angle,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 1 - SHEEN.Opacity),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, sheen)

	local dots = {}
	for _ = 1, DOTS.Count do
		table.insert(dots, createDot(layer, random))
	end

	local self = setmetatable({
		Window = window,
		Layer = layer,
		Gradient = gradient,
		Dots = dots,
		Random = random,
		Time = 0,
		Enabled = true,
		Connections = {},
	}, Ambient)

	table.insert(self.Connections, settings:Observe("ColorAccent", function(color)
		gradient.Color = ColorSequence.new(color)
		for _, dot in dots do
			dot.Frame.BackgroundColor3 = color:Lerp(Color3.new(1, 1, 1), DOT_TINT)
		end
	end))
	table.insert(self.Connections, settings:Observe("AmbientMotion", function(enabled)
		self.Enabled = enabled
		layer.Visible = enabled
	end))
	table.insert(self.Connections, RunService.Heartbeat:Connect(function(dt)
		self:Step(dt)
	end))
	self:Place()
	return self
end

function Ambient:Place()
	local time = self.Time
	self.Gradient.Offset = Vector2.new(math.sin(time * 2 * math.pi / SHEEN.Seconds) * SHEEN.Travel, 0)
	for _, dot in self.Dots do
		local sway = math.sin(time * dot.Rate + dot.Phase) * dot.Sway
		dot.Frame.Position = UDim2.fromScale(dot.X + sway, dot.Y)
	end
end

function Ambient:Step(dt: number)
	local window = self.Window
	local duration = UIUtills.Duration(1)
	if not self.Enabled or not window.Enabled or window.Collapsed or duration == 0 then
		return
	end
	local step = dt / duration
	self.Time += step
	for _, dot in self.Dots do
		dot.Y -= dot.Rise * step
		if dot.Y < -0.05 then
			dot.Y = 1.05
			dot.X = self.Random:NextNumber()
		end
	end
	self:Place()
end

function Ambient:Destroy()
	for _, connection in self.Connections do
		if typeof(connection) == "RBXScriptConnection" then
			connection:Disconnect()
		else
			connection()
		end
	end
	self.Layer:Destroy()
end

return Ambient
