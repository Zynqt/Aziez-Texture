-- A floating window drawn in CoreGui with the Aziez look. It stands in for Studio's dock widget:
-- drag it by the title bar, resize it from the right and bottom edges or the corner between them,
-- double-click the title to maximize,
-- collapse it to its title bar, or close it. Its place, size and open state are remembered.
local CoreGui = game:GetService("CoreGui")

local Build = require(script.Parent.Build)
local Motion = require(script.Parent.Motion)

local Quint, Quad, Sine = Enum.EasingStyle.Quint, Enum.EasingStyle.Quad, Enum.EasingStyle.Sine

local TITLE_HEIGHT = 26
local RADIUS = 12
local EDGE = 6 -- grab width of the resize edges
local CORNER = 16 -- grab size of the bottom-right resize corner
local KEEP_VISIBLE = 80 -- pixels of the title bar that always stay on screen
local MAX_MARGIN = 8 -- gap around a maximized window
local DOUBLE_CLICK = 0.35
local FRAME_COLOR = Color3.fromHex("#16161C")
local BUTTON_HOVER = Color3.fromHex("#30323F")
local CLOSE_HOVER = Color3.fromHex("#E5484D")
local STROKE_REST, STROKE_HOT = 0.92, 0.7
local SHADOW = { { Spread = 4, Alpha = 0.78 }, { Spread = 10, Alpha = 0.88 }, { Spread = 20, Alpha = 0.94 } }

export type Options = {
	Id: string, -- also names the saved settings
	Title: string,
	Icon: string?,
	Size: Vector2, -- content size, without the title bar
	MinSize: Vector2,
}

local Window = {}
Window.__index = Window

function Window.new(plugin: Plugin, options: Options)
	local event = Instance.new("BindableEvent")
	local self = setmetatable({
		Plugin = plugin,
		Options = options,
		Enabled = false,
		Collapsed = false,
		Maximized = false,
		Restore = nil, -- bounds to return to from maximized
		Bounds = nil, -- { X, Y, W, H } in pixels, H without the title bar
		Event = event,
		EnabledChanged = event.Event, -- fires with the new Enabled value
		Connections = {},
	}, Window)

	self:Build()
	self:BindTitleBar()
	self:BindResize()
	self:BindButtons()
	self.Bounds = self:LoadBounds()
	self:Apply(false)
	-- the viewport changed size: keep the window reachable
	self:Connect(self.Gui:GetPropertyChangedSignal("AbsoluteSize"), function()
		self:Apply(false)
	end)

	if plugin:GetSetting(options.Id .. "Open") == true then
		self:SetEnabled(true)
	end
	return self
end

function Window:Connect(signal: RBXScriptSignal, callback)
	table.insert(self.Connections, signal:Connect(callback))
end

-- building ---------------------------------------------------------------------

local function button(name: string, text: string, parent: Instance): TextButton
	local b = Build.Make("TextButton", {
		Name = name,
		AnchorPoint = Vector2.new(1, 0.5),
		Size = UDim2.fromOffset(24, 18),
		BackgroundColor3 = BUTTON_HOVER,
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = text,
		TextSize = 13,
		TextColor3 = Color3.new(1, 1, 1),
		TextTransparency = 0.55,
		FontFace = Build.Font,
		ZIndex = 3,
	}, parent)
	Build.Corner(b, 5)
	return b
end

function Window:Build()
	local options = self.Options
	local gui = Build.Make("ScreenGui", {
		Name = options.Id,
		DisplayOrder = 50,
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, nil)

	-- Root carries the window's place and size; it is centered so the open animation scales from the middle.
	local root = Build.Make("Frame", {
		Name = "Root",
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Visible = false,
	}, gui)

	-- soft shadow: rounded layers, each larger and fainter, a little lower than the window
	for _, layer in SHADOW do
		local s = layer.Spread
		local shadow = Build.Make("Frame", {
			Name = "Shadow",
			Position = UDim2.fromOffset(-s, -s + math.round(s * 0.6)),
			Size = UDim2.new(1, s * 2, 1, s * 2),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = layer.Alpha,
			BorderSizePixel = 0,
		}, root)
		Build.Corner(shadow, RADIUS + s)
	end

	local frame = Build.Make("Frame", {
		Name = "Window",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = FRAME_COLOR,
		BorderSizePixel = 0,
		Active = true, -- clicks on the window never reach the 3D view behind it
	}, root)
	Build.Corner(frame, RADIUS)
	local stroke = Build.Make("UIStroke", {
		Color = Color3.new(1, 1, 1),
		Transparency = STROKE_REST,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, frame)

	local titleBar = Build.Make("Frame", {
		Name = "TitleBar",
		Size = UDim2.new(1, 0, 0, TITLE_HEIGHT),
		BackgroundTransparency = 1,
		Active = true,
		ZIndex = 2,
	}, frame)
	if options.Icon then
		Build.Make("ImageLabel", {
			Name = "Icon",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 12, 0.5, 0),
			Size = UDim2.fromOffset(12, 12),
			BackgroundTransparency = 1,
			Image = options.Icon,
			ImageTransparency = 0.45,
			ZIndex = 2,
		}, titleBar)
	end
	Build.Label(options.Title, 11, {
		Name = "Title",
		Position = UDim2.fromOffset(options.Icon and 30 or 12, 0),
		Size = UDim2.new(1, -110, 1, 0),
		TextTransparency = 0.45,
		ZIndex = 2,
	}, titleBar)
	local drag = Build.Make("TextButton", {
		Name = "Drag",
		Size = UDim2.new(1, -70, 1, 0), -- stops short of the collapse and close buttons
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		ZIndex = 3,
	}, titleBar)
	local close = button("Close", "×", titleBar)
	close.Position = UDim2.new(1, -7, 0.5, 0)
	close.TextSize = 15
	local collapse = button("Collapse", "–", titleBar)
	collapse.Position = UDim2.new(1, -35, 0.5, 0)

	-- the content sits inside the 1px border, under the title bar
	local content = Build.Make("Frame", {
		Name = "Content",
		Position = UDim2.fromOffset(1, TITLE_HEIGHT),
		Size = UDim2.new(1, -2, 1, -TITLE_HEIGHT - 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
	}, frame)

	-- covers the screen while dragging or resizing, so the mouse is followed everywhere
	local capture = Build.Make("Frame", {
		Name = "Capture",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Active = true,
		Visible = false,
		ZIndex = 100,
	}, gui)

	gui.Parent = CoreGui
	self.Gui, self.Root, self.Frame, self.Stroke = gui, root, frame, stroke
	self.TitleBar, self.DragHandle, self.CloseButton, self.CollapseButton = titleBar, drag, close, collapse
	self.Content, self.CaptureFrame = content, capture
	self.Scale = Motion.Scaler(root)
end

-- geometry ---------------------------------------------------------------------

function Window:Viewport(): Vector2
	return self.Gui.AbsoluteSize
end

function Window:LoadBounds()
	local saved = self.Plugin:GetSetting(self.Options.Id .. "Bounds")
	local size = self.Options.Size
	if type(saved) == "table" and type(saved.X) == "number" and type(saved.Y) == "number"
		and type(saved.W) == "number" and type(saved.H) == "number" then
		return { X = saved.X, Y = saved.Y, W = saved.W, H = saved.H }
	end
	local view = self:Viewport()
	return {
		X = math.floor((view.X - size.X) / 2),
		Y = math.floor((view.Y - size.Y - TITLE_HEIGHT) / 2),
		W = size.X,
		H = size.Y,
	}
end

function Window:SaveBounds()
	local b = self.Maximized and self.Restore or self.Bounds
	self.Plugin:SetSetting(self.Options.Id .. "Bounds", { X = b.X, Y = b.Y, W = b.W, H = b.H })
end

-- Keeps the size above the minimum and inside the viewport, and the title bar reachable.
function Window:Clamp(b)
	local view = self:Viewport()
	local min = self.Options.MinSize
	if view.X < 100 or view.Y < 100 then
		return b -- the 3D view is hidden; keep the bounds as they are
	end
	local w = math.clamp(b.W, min.X, math.max(min.X, view.X))
	local h = math.clamp(b.H, min.Y, math.max(min.Y, view.Y - TITLE_HEIGHT))
	return {
		X = math.clamp(b.X, KEEP_VISIBLE - w, math.max(0, view.X - KEEP_VISIBLE)),
		Y = math.clamp(b.Y, 0, math.max(0, view.Y - TITLE_HEIGHT)),
		W = w,
		H = h,
	}
end

-- Puts the window where self.Bounds says, sliding there when `animated`.
function Window:Apply(animated: boolean)
	self.Bounds = self:Clamp(self.Bounds)
	local b = self.Bounds
	local height = (self.Collapsed and 0 or b.H) + TITLE_HEIGHT
	local goal = {
		Position = UDim2.fromOffset(b.X + b.W / 2, b.Y + height / 2),
		Size = UDim2.fromOffset(b.W, height),
	}
	if animated then
		Motion.Tween(self.Root, 0.35, Quint, goal)
	else
		self.Root.Position, self.Root.Size = goal.Position, goal.Size
	end
end

-- input ------------------------------------------------------------------------

-- Follows the mouse until the button that started `input` is released.
function Window:Follow(input: InputObject, onMove: (Vector2) -> (), onEnd: () -> ())
	local capture = self.CaptureFrame
	capture.Visible = true
	local moved, changed, released
	local function finish()
		if not capture.Visible then
			return
		end
		capture.Visible = false
		moved:Disconnect()
		changed:Disconnect()
		released:Disconnect()
		onEnd()
	end
	moved = capture.InputChanged:Connect(function(move)
		if move.UserInputType == Enum.UserInputType.MouseMovement then
			onMove(Vector2.new(move.Position.X, move.Position.Y))
		end
	end)
	changed = input.Changed:Connect(function()
		if input.UserInputState == Enum.UserInputState.End then
			finish()
		end
	end)
	-- backup: a release over the capture frame also ends it
	released = capture.InputEnded:Connect(function(up)
		if up.UserInputType == Enum.UserInputType.MouseButton1 then
			finish()
		end
	end)
end

function Window:BindTitleBar()
	local lastClick = 0
	self:Connect(self.DragHandle.InputBegan, function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		local now = os.clock()
		if now - lastClick < DOUBLE_CLICK then
			lastClick = 0
			self:SetMaximized(not self.Maximized)
			return
		end
		lastClick = now

		local start = Vector2.new(input.Position.X, input.Position.Y)
		local from = table.clone(self.Bounds)
		local grabbed = (start.X - from.X) / from.W -- where on the title bar it was grabbed
		local dragging = false
		self:Follow(input, function(mouse)
			local delta = mouse - start
			if not dragging and delta.Magnitude < 4 then
				return
			end
			dragging = true
			if self.Maximized then
				-- a maximized window just moves from here and keeps its size (no jump back to the old size)
				self.Maximized = false
			end
			self.Bounds = { X = from.X + delta.X, Y = from.Y + delta.Y, W = from.W, H = from.H }
			self:Apply(false)
		end, function()
			if dragging then
				self:SaveBounds()
			end
		end)
	end)
end

-- Invisible grips on the right edge, the bottom edge and the bottom-right corner; `dir` says which sides move.
function Window:BindResize()
	local grips = Build.Make("Folder", { Name = "Resize" }, self.Root)
	for _, dir in { Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		local corner = dir.X ~= 0 and dir.Y ~= 0
		local size = corner and CORNER or EDGE
		local function axis(d: number, isY: boolean): (UDim, UDim)
			if d == 0 then
				local start = isY and TITLE_HEIGHT or 0
				return UDim.new(0, start), UDim.new(1, -start - CORNER / 2)
			end
			return UDim.new(d < 0 and 0 or 1, -size / 2), UDim.new(0, size)
		end
		local px, sx = axis(dir.X, false)
		local py, sy = axis(dir.Y, true)
		local grip = Build.Make("Frame", {
			Name = `Grip{dir.X}{dir.Y}`,
			Position = UDim2.new(px, py),
			Size = UDim2.new(sx, sy),
			BackgroundTransparency = 1,
			Active = true,
			ZIndex = 10,
		}, grips)

		local resizing = false
		self:Connect(grip.MouseEnter, function()
			if not self.Collapsed or dir.Y == 0 then
				Motion.Tween(self.Stroke, 0.15, Sine, { Transparency = STROKE_HOT })
			end
		end)
		self:Connect(grip.MouseLeave, function()
			if not resizing then
				Motion.Tween(self.Stroke, 0.25, Sine, { Transparency = STROKE_REST })
			end
		end)
		self:Connect(grip.InputBegan, function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
				return
			end
			if self.Collapsed and dir.Y ~= 0 then
				return
			end
			resizing = true
			self.Maximized = false
			local start = Vector2.new(input.Position.X, input.Position.Y)
			local from = table.clone(self.Bounds)
			local min = self.Options.MinSize
			self:Follow(input, function(mouse)
				local delta = mouse - start
				local b = table.clone(from)
				if dir.X ~= 0 then
					b.W = math.max(min.X, from.W + delta.X)
				end
				if dir.Y ~= 0 then
					b.H = math.max(min.Y, from.H + delta.Y)
				end
				self.Bounds = b
				self:Apply(false)
			end, function()
				resizing = false
				Motion.Tween(self.Stroke, 0.25, Sine, { Transparency = STROKE_REST })
				self:SaveBounds()
			end)
		end)
	end
end

function Window:BindButtons()
	for _, b in { self.CollapseButton, self.CloseButton } do
		local hover = b == self.CloseButton and CLOSE_HOVER or BUTTON_HOVER
		self:Connect(b.MouseEnter, function()
			b.BackgroundColor3 = hover
			Motion.Tween(b, 0.12, Sine, { BackgroundTransparency = 0, TextTransparency = 0 })
		end)
		self:Connect(b.MouseLeave, function()
			Motion.Tween(b, 0.2, Sine, { BackgroundTransparency = 1, TextTransparency = 0.55 })
		end)
	end
	self:Connect(self.CloseButton.MouseButton1Click, function()
		self:SetEnabled(false)
	end)
	self:Connect(self.CollapseButton.MouseButton1Click, function()
		self:SetCollapsed(not self.Collapsed)
	end)
end

-- state ------------------------------------------------------------------------

function Window:SetMaximized(maximized: boolean)
	if maximized == self.Maximized then
		return
	end
	if maximized then
		self.Restore = table.clone(self.Bounds)
		self.Collapsed = false
		self.Content.Visible = true
		local view = self:Viewport()
		self.Bounds = {
			X = MAX_MARGIN,
			Y = MAX_MARGIN,
			W = view.X - MAX_MARGIN * 2,
			H = view.Y - MAX_MARGIN * 2 - TITLE_HEIGHT,
		}
	else
		self.Bounds = self.Restore or self.Bounds
	end
	self.Maximized = maximized
	self:Apply(true)
end

-- Folds the window up to its title bar, or opens it again.
function Window:SetCollapsed(collapsed: boolean)
	if collapsed == self.Collapsed then
		return
	end
	self.Collapsed = collapsed
	self.CollapseButton.Text = collapsed and "+" or "–"
	if not collapsed then
		self.Content.Visible = true
	end
	self:Apply(true)
	if collapsed then
		task.delay(0.2, function()
			if self.Collapsed then
				self.Content.Visible = false
			end
		end)
	end
end

function Window:SetEnabled(enabled: boolean)
	if enabled == self.Enabled then
		return
	end
	self.Enabled = enabled
	self.Plugin:SetSetting(self.Options.Id .. "Open", enabled)
	if enabled then
		self:Apply(false)
		self.Root.Visible = true
		self.Scale.Set("Open", 0.96)
		self.Scale.To("Open", 1, 0.35, Quint)
	else
		self.Scale.To("Open", 0.96, 0.15, Quad).Completed:Once(function()
			if not self.Enabled then
				self.Root.Visible = false
			end
		end)
	end
	self.Event:Fire(enabled)
end

function Window:Toggle()
	self:SetEnabled(not self.Enabled)
end

function Window:Destroy()
	for _, connection in self.Connections do
		connection:Disconnect()
	end
	self.Event:Destroy()
	self.Gui:Destroy()
end

return Window
