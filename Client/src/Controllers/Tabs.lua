local TweenService = game:GetService("TweenService")

local UIUtills = require(script.Parent.Parent.Utills.UI)
local Motion = require(script.Parent.Parent.Utills.Motion)

local DEFAULT_TAB = "None"
local FADE_OUT = 0.2
local FADE_IN = 0.3
local SELECTED_TRANSPARENCY = 0.55
local INDICATOR_WIDTH = 3
local INDICATOR_HEIGHT = 26
local SELECTED_ICON_SCALE = 1.14

local Tabs = {}
Tabs.__index = Tabs

-- Every frame in background.Tabs is a tab. A SideTab button named after a tab opens it.
function Tabs.new(background: Frame, settings, onChanged: ((tabName: string) -> ())?)
	local self = setmetatable({
		Frames = {},
		Buttons = {},
		Current = nil,
		Accent = settings:Get("ColorAccent"),
		OnChanged = onChanged,
		Background = background,
		Indicator = background:FindFirstChild("Indicator"),
		Icons = {},
	}, Tabs)

	for _, frame in background.Tabs:GetChildren() do
		if frame:IsA("GuiObject") then
			self.Frames[frame.Name] = frame
			UIUtills.Capture(frame)
		end
	end
	assert(self.Frames[DEFAULT_TAB], `Tabs needs a "{DEFAULT_TAB}" frame`)

	for _, button in background.SideTab:GetChildren() do
		if button:IsA("GuiButton") and self.Frames[button.Name] then
			self.Buttons[button.Name] = button
			button:SetAttribute("RestTransparency", button.BackgroundTransparency)
			button:SetAttribute("RestColor", button.BackgroundColor3)
			UIUtills.AddHover(button)
			local icon = button:FindFirstChild("Icon")
			if icon then
				Motion.AddSpotlight(button, icon, { Scale = 1.15, PressScale = 0.88, Pull = 3, Reach = 0, Rotation = 10, Light = 0 })
				self.Icons[button.Name] = Motion.Scaler(icon)
			end
			button.MouseButton1Click:Connect(function()
				self:Toggle(button.Name)
			end)
		end
	end

	self:Select(DEFAULT_TAB, true)
	settings:Observe("ColorAccent", function(color)
		self.Accent = color
		self:PaintButtons(false)
	end)
	if self.Indicator then
		-- The buttons move when the window is resized, so follow them.
		background:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			self:MoveIndicator(true)
		end)
		local responsive = background:FindFirstChild("ResponsiveScale")
		if responsive then
			responsive:GetPropertyChangedSignal("Scale"):Connect(function()
				task.defer(self.MoveIndicator, self, true)
			end)
		end
	end
	return self
end

-- Clicking the open tab's button goes back to the default tab.
function Tabs:Toggle(name: string)
	self:Select(self.Current == name and DEFAULT_TAB or name)
end

-- Slides the accent bar next to the open tab's button, stretching a little while it travels.
function Tabs:MoveIndicator(instant: boolean)
	local indicator = self.Indicator
	if not indicator then
		return
	end
	local rest = UDim2.fromOffset(INDICATOR_WIDTH, INDICATOR_HEIGHT)
	local button = self.Buttons[self.Current]
	if not button then
		if instant then
			indicator.Size, indicator.BackgroundTransparency = UDim2.fromOffset(INDICATOR_WIDTH, 0), 1
		else
			Motion.Tween(indicator, 0.3, Enum.EasingStyle.Quint, {
				Size = UDim2.fromOffset(INDICATOR_WIDTH, 0),
				BackgroundTransparency = 1,
			})
		end
		return
	end

	-- on-screen pixels -> the Background's own (scaled) units
	local scale = Motion.ScaleOf(self.Background)
	local origin = self.Background.AbsolutePosition
	local center = (button.AbsolutePosition + button.AbsoluteSize / 2 - origin) / scale
	local goal = UDim2.fromOffset((button.AbsolutePosition.X - origin.X) / scale - 7, center.Y)
	indicator.BackgroundColor3 = self.Accent

	local collapsed = indicator.BackgroundTransparency > 0.99 or indicator.Size.Y.Offset < 1
	if instant or UIUtills.Duration(1) == 0 then
		indicator.Position, indicator.Size, indicator.BackgroundTransparency = goal, rest, 0
	elseif collapsed then
		indicator.Position = goal
		Motion.Tween(indicator, 0.45, Enum.EasingStyle.Back, { Size = rest, BackgroundTransparency = 0 })
	else
		local travel = math.abs(goal.Y.Offset - indicator.Position.Y.Offset)
		Motion.Tween(indicator, 0.5, Enum.EasingStyle.Quint, { Position = goal })
		local stretch = Motion.Tween(indicator, 0.16, Enum.EasingStyle.Quad, {
			Size = UDim2.fromOffset(INDICATOR_WIDTH, INDICATOR_HEIGHT + math.min(travel * 0.6, 40)),
		})
		stretch.Completed:Once(function()
			Motion.Tween(indicator, 0.4, Enum.EasingStyle.Back, { Size = rest })
		end)
	end
end

function Tabs:PaintButtons(instant: boolean)
	for name, button in self.Buttons do
		local selected = name == self.Current
		local transparency = selected and SELECTED_TRANSPARENCY or button:GetAttribute("RestTransparency")
		UIUtills.SetBaseColor(button, selected and self.Accent or button:GetAttribute("RestColor"), instant)
		local icon = self.Icons[name]
		if icon then
			if instant then
				icon.Set("Select", selected and SELECTED_ICON_SCALE or 1)
			elseif selected then
				-- Pop up past the final size, then settle.
				local pop = icon.To("Select", SELECTED_ICON_SCALE + 0.2, 0.12, Enum.EasingStyle.Quad)
				pop.Completed:Once(function()
					icon.To("Select", SELECTED_ICON_SCALE, 0.5, Enum.EasingStyle.Back)
				end)
			else
				icon.To("Select", 1, 0.3, Enum.EasingStyle.Quint)
			end
		end
		if instant then
			button.BackgroundTransparency = transparency
		else
			local info = TweenInfo.new(UIUtills.Duration(0.2), Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
			TweenService:Create(button, info, { BackgroundTransparency = transparency }):Play()
		end
	end
end

-- `instant` is only for the first setup, later changes always fade.
function Tabs:Select(name: string, instant: boolean?)
	assert(self.Frames[name], `Unknown tab {name}`)
	if name == self.Current then
		return
	end
	local previous = self.Current
	self.Current = name

	for tabName, frame in self.Frames do
		if instant then
			frame.Visible = tabName == name
		elseif tabName == name then
			UIUtills.Show(frame, FADE_IN)
			Motion.SlideIn(frame, Vector2.new(0, 18), 0.55)
		elseif tabName == previous then
			UIUtills.Hide(frame, FADE_OUT)
			Motion.SlideOut(frame, Vector2.new(0, -10), FADE_OUT)
		end
	end
	self:PaintButtons(instant == true)
	self:MoveIndicator(instant == true)

	if self.OnChanged and not instant then
		self.OnChanged(name)
	end
end

return Tabs
