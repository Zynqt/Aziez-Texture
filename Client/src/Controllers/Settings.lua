local TweenService = game:GetService("TweenService")

local Parse = require(script.Parent.Parent.Utills.Parse)
local Build = require(script.Parent.Parent.Utills.Build)
local UIUtills = require(script.Parent.Parent.Utills.UI)
local Motion = require(script.Parent.Parent.Utills.Motion)
local Schema = require(script.Parent.Parent.Config.SettingsSchema)

local ROW_HEIGHT = 40
local MAX_TEXT = 120
local CONTROL_HEIGHT = 28
-- Built with the designed colors, so Theme recognises these elements and can recolor them.
local FONT, PANEL, BUTTON, TEXT = Build.Font, Build.Panel, Build.Button, Build.Text

local Settings = {}
Settings.__index = Settings

-- values --------------------------------------------------------------------

local COERCE = {
	Number = function(entry, value)
		if type(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
			return nil
		end
		local scale = 10 ^ (entry.Decimals or 0)
		return math.clamp(math.round(value * scale) / scale, entry.Min, entry.Max)
	end,
	Toggle = function(_, value)
		if type(value) == "boolean" then
			return value
		end
		return nil
	end,
	Text = function(_, value)
		if type(value) ~= "string" then
			return nil
		end
		return (value:match("^%s*(.-)%s*$")):sub(1, MAX_TEXT)
	end,
	Color = function(_, value)
		if typeof(value) == "Color3" then
			return value
		end
		if type(value) == "string" then
			return Parse.Color(value)
		end
		return nil
	end,
}

local function coerce(entry, value): any?
	return COERCE[entry.Type](entry, value)
end

local function serialize(value: any): any
	if typeof(value) == "Color3" then
		return "#" .. value:ToHex():upper()
	end
	return value
end

-- store: { Load: () -> { [string]: any }?, Save: ({ [string]: any }) -> () }
function Settings.new(background: Frame, store, picker)
	local self = setmetatable({
		Store = store,
		Picker = picker,
		Entries = {},
		Defaults = {},
		Values = {},
		Observers = {},
	}, Settings)

	local saved = store.Load() or {}
	for _, entry in Schema do
		self.Entries[entry.Key] = entry
		self.Defaults[entry.Key] = coerce(entry, entry.Default)
		local value = coerce(entry, saved[entry.Key])
		self.Values[entry.Key] = if value ~= nil then value else self.Defaults[entry.Key]
		self.Observers[entry.Key] = {}
	end

	self:BuildUi(background.Tabs.Settings)
	return self
end

function Settings:Get(key: string): any
	assert(self.Entries[key], `Unknown setting {key}`)
	return self.Values[key]
end

function Settings:IsDefault(key: string): boolean
	return self:Get(key) == self.Defaults[key]
end

-- Returns false when `value` is not valid for the setting (numbers are clamped, not rejected).
function Settings:Set(key: string, value: any): boolean
	local entry = self.Entries[key]
	assert(entry, `Unknown setting {key}`)
	local coerced = coerce(entry, value)
	if coerced == nil then
		return false
	end
	if coerced == self.Values[key] then
		return true
	end

	self.Values[key] = coerced
	self:Save()
	for _, callback in self.Observers[key] do
		callback(coerced)
	end
	return true
end

-- Calls `callback` now and on every change. Returns a function that stops it.
function Settings:Observe(key: string, callback: (any) -> ()): () -> ()
	assert(self.Entries[key], `Unknown setting {key}`)
	table.insert(self.Observers[key], callback)
	callback(self.Values[key])
	return function()
		table.remove(self.Observers[key], table.find(self.Observers[key], callback))
	end
end

function Settings:Reset()
	for key, default in self.Defaults do
		self:Set(key, default)
	end
end

function Settings:Save()
	local plain = {}
	for key, value in self.Values do
		plain[key] = serialize(value)
	end
	self.Store.Save(plain)
end

-- interface -----------------------------------------------------------------

local make, addCorner, createLabel = Build.Make, Build.Corner, Build.Label

local function createControl(className: string, rightOffset: number, width: number, row: Instance)
	local control = make(className, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, rightOffset, 0.5, 0),
		Size = UDim2.fromOffset(width, CONTROL_HEIGHT),
		BackgroundColor3 = BUTTON,
		TextColor3 = TEXT,
		FontFace = FONT,
		TextSize = 14,
	}, nil)
	addCorner(control)
	control.Parent = row
	return control
end

local function colorText(color: Color3): string
	return "#" .. color:ToHex():upper()
end

local BUILDERS = {
	Number = function(self, row, entry)
		local box = createControl("TextBox", -12, 100, row)
		box.Name = "Value"
		box.ClearTextOnFocus = false
		box.FocusLost:Connect(function()
			local number = tonumber(box.Text)
			if number then
				self:Set(entry.Key, number)
			end
			box.Text = tostring(self.Values[entry.Key])
		end)
		self:Observe(entry.Key, function(value)
			box.Text = tostring(value)
		end)
	end,

	Text = function(self, row, entry)
		local box = createControl("TextBox", -12, 190, row)
		box.Name = "Value"
		box.ClearTextOnFocus = false
		box.TextXAlignment = Enum.TextXAlignment.Left
		box.TextTruncate = Enum.TextTruncate.AtEnd
		box.PlaceholderText = entry.Placeholder or ""
		box.PlaceholderColor3 = Color3.fromRGB(125, 127, 140)
		make("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9) }, box)
		box.FocusLost:Connect(function()
			self:Set(entry.Key, box.Text)
			box.Text = self.Values[entry.Key]
		end)
		self:Observe(entry.Key, function(value)
			box.Text = value
		end)
	end,

	Toggle = function(self, row, entry)
		local button = createControl("TextButton", -12, 70, row)
		button.Name = "Toggle"
		button.AutoButtonColor = false
		button:SetAttribute("ThemeLocked", true) -- painted here with the accent, not by Theme
		Motion.AddButtonSpotlight(button)
		button.MouseButton1Click:Connect(function()
			self:Set(entry.Key, not self.Values[entry.Key])
		end)

		local function paint()
			local on = self.Values[entry.Key]
			button.Text = on and "On" or "Off"
			TweenService:Create(button, TweenInfo.new(UIUtills.Duration(0.15)), {
				BackgroundColor3 = on and self.Values.ColorAccent or self.Values.ColorButton,
			}):Play()
		end
		for _, key in { entry.Key, "ColorAccent", "ColorButton" } do
			self:Observe(key, paint)
		end
	end,

	Color = function(self, row, entry)
		local box = createControl("TextBox", -12, 130, row)
		box.Name = "Value"
		box.ClearTextOnFocus = false
		-- a small swatch of the current color, left of the hex code
		make("UIPadding", { PaddingLeft = UDim.new(0, 16) }, box)
		local swatch = make("Frame", {
			Name = "Swatch",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
			Size = UDim2.fromOffset(12, 12),
			BorderSizePixel = 0,
		}, box)
		swatch:SetAttribute("ThemeLocked", true) -- shows the setting's own color, never a theme color
		addCorner(swatch, 3)
		box.FocusLost:Connect(function()
			local color = Parse.Color(box.Text)
			if color then
				self:Set(entry.Key, color)
			end
			box.Text = colorText(self.Values[entry.Key])
		end)
		self.Picker:Attach(box, function(color)
			self:Set(entry.Key, color)
		end)
		self:Observe(entry.Key, function(color)
			box.Text = colorText(color)
			swatch.BackgroundColor3 = color
		end)
	end,
}

function Settings:CreateRow(parent: Instance, entry, order: number)
	local row = make("Frame", {
		Name = entry.Key,
		LayoutOrder = order,
		Size = UDim2.new(1, -12, 0, ROW_HEIGHT),
		BackgroundColor3 = PANEL,
	}, nil)
	addCorner(row)
	local label = createLabel(entry.Label, 14, {
		Name = "Label",
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(0.55, -12, 1, 0),
		TextWrapped = true,
	}, row)
	BUILDERS[entry.Type](self, row, entry)
	-- the label takes all the room the control leaves, and wraps instead of cutting the text off
	local control = row:FindFirstChild("Value") or row:FindFirstChild("Toggle")
	if control then
		label.Size = UDim2.new(1, -(12 + 12 + 8 + control.Size.X.Offset), 1, 0)
	end
	row.Parent = parent
end

function Settings:BuildUi(tab: Frame)
	local content = make("ScrollingFrame", {
		Name = "Content",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, nil)
	make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, content)
	-- fixed gaps: a bigger window makes the rows wider, never taller or looser
	make("UIPadding", {
		PaddingLeft = UDim.new(0, 18),
		PaddingRight = UDim.new(0, 12),
		PaddingTop = UDim.new(0, 14),
		PaddingBottom = UDim.new(0, 14),
	}, content)

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	createLabel("Settings", 26, { Name = "Title", LayoutOrder = nextOrder(), Size = UDim2.new(1, -12, 0, 40) }, content)

	local lastGroup
	for _, entry in Schema do
		if entry.Group ~= lastGroup then
			lastGroup = entry.Group
			createLabel(entry.Group, 16, {
				Name = `{entry.Group}Header`,
				LayoutOrder = nextOrder(),
				Size = UDim2.new(1, -12, 0, 28),
			}, content)
		end
		self:CreateRow(content, entry, nextOrder())
	end

	local reset = make("TextButton", {
		Name = "Reset",
		LayoutOrder = nextOrder(),
		Size = UDim2.fromOffset(170, 32),
		BackgroundColor3 = BUTTON,
		Text = "Reset to defaults",
		TextColor3 = TEXT,
		FontFace = FONT,
		TextSize = 14,
	}, nil)
	addCorner(reset)
	reset.MouseButton1Click:Connect(function()
		self:Reset()
	end)
	UIUtills.AddHover(reset)
	Motion.AddButtonSpotlight(reset)
	reset.Parent = content

	content.Parent = tab
end

return Settings
