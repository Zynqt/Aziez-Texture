local TweenService = game:GetService("TweenService")

local UIUtills = require(script.Parent.Parent.Utills.UI)

local TWEEN_SECONDS = 0.25

-- The designed colors, and which setting recolors them.
local BACKGROUND_ROLES = {
	["#0C0C10"] = "ColorBackground",
	["#191A21"] = "ColorPanel",
	["#30323F"] = "ColorButton",
	["#242731"] = "ColorButton",
}
local TEXT_ROLES = { ["#FFFFFF"] = "ColorText" }
local IMAGE_ROLES = { ["#4D4DAD"] = "ColorDecoration" }
local COLOR_KEYS = { "ColorBackground", "ColorPanel", "ColorButton", "ColorText", "ColorDecoration" }

-- What to recolor: attribute names for the role and the designed color, and the property.
local TARGETS = {
	{ Role = "ThemeBackground", Original = "ThemeBackgroundOrig", Property = "BackgroundColor3" },
	{ Role = "ThemeText", Original = "ThemeTextOrig", Property = "TextColor3" },
	{ Role = "ThemeImage", Original = "ThemeImageOrig", Property = "ImageColor3" },
}

local Theme = {}
Theme.__index = Theme

local function hex(color: Color3): string
	return "#" .. color:ToHex():upper()
end

local function tag(instance: Instance, roleAttribute: string, originalAttribute: string, roles, color: Color3)
	local key = roles[hex(color)]
	if key then
		instance:SetAttribute(roleAttribute, key)
		instance:SetAttribute(originalAttribute, color)
	end
end

-- Marks every themable element once. Clones (cards) copy the marks.
local function tagAll(root: Instance)
	local function tagInstance(instance: Instance)
		if instance:GetAttribute("ThemeLocked") then
			return
		end
		if instance:IsA("GuiObject") and instance.BackgroundTransparency < 1 then
			tag(instance, "ThemeBackground", "ThemeBackgroundOrig", BACKGROUND_ROLES, instance.BackgroundColor3)
		end
		if instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox") then
			tag(instance, "ThemeText", "ThemeTextOrig", TEXT_ROLES, instance.TextColor3)
		end
		if instance:IsA("ImageLabel") or instance:IsA("ImageButton") then
			tag(instance, "ThemeImage", "ThemeImageOrig", IMAGE_ROLES, instance.ImageColor3)
		end
	end
	tagInstance(root)
	for _, descendant in root:GetDescendants() do
		tagInstance(descendant)
	end
end

function Theme.new(root: GuiObject, settings)
	local self = setmetatable({
		Root = root,
		Settings = settings,
		Pending = false,
		Ready = false,
	}, Theme)

	tagAll(root)
	self:Apply(false)

	for _, key in COLOR_KEYS do
		settings:Observe(key, function()
			if self.Ready then
				self:Schedule()
			end
		end)
	end
	self.Ready = true
	return self
end

-- Several settings can change in one frame (Reset), so recolor once.
function Theme:Schedule()
	if self.Pending then
		return
	end
	self.Pending = true
	task.defer(function()
		self.Pending = false
		self:Apply(true)
	end)
end

function Theme:Resolve(key: string, original: Color3): Color3
	return self.Settings:IsDefault(key) and original or self.Settings:Get(key)
end

local function setColor(instance: Instance, property: string, color: Color3, animated: boolean)
	if property == "BackgroundColor3" and instance:GetAttribute("BaseColor") ~= nil then
		UIUtills.SetBaseColor(instance, color, not animated) -- keeps hover returning to the new color
	elseif animated then
		local info = TweenInfo.new(UIUtills.Duration(TWEEN_SECONDS), Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
		TweenService:Create(instance, info, { [property] = color }):Play()
	else
		instance[property] = color
	end
end

function Theme:ApplyTo(instance: Instance, animated: boolean)
	if instance:GetAttribute("ThemeLocked") then
		return
	end
	for _, target in TARGETS do
		local key = instance:GetAttribute(target.Role)
		if key then
			setColor(instance, target.Property, self:Resolve(key, instance:GetAttribute(target.Original)), animated)
		end
	end
end

function Theme:Apply(animated: boolean)
	self:ApplyTo(self.Root, animated)
	for _, descendant in self.Root:GetDescendants() do
		self:ApplyTo(descendant, animated)
	end
end

return Theme
