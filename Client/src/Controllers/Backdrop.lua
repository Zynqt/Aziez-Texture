-- The picture behind the whole interface. It comes from the "Background image" settings:
-- an asset id, how see-through it is, and optionally a flipbook sheet that plays at the flipbook speed.
local RunService = game:GetService("RunService")

local Build = require(script.Parent.Parent.Utills.Build)
local Parse = require(script.Parent.Parent.Utills.Parse)

local CORNER = 12
local KEYS = {
	"BackgroundImage",
	"BackgroundImageTransparency",
	"BackgroundFlipbook",
	"BackgroundFlipbookGrid",
	"BackgroundFlipbookSize",
}

local Backdrop = {}
Backdrop.__index = Backdrop

function Backdrop.new(background: Frame, settings, window)
	local image = Build.Make("ImageLabel", {
		Name = "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Crop,
		Active = false,
		ImageTransparency = 1, -- shown through transparency, the intro screen owns Visible
		ZIndex = -2, -- behind the ambient effects and every tab
	}, background)
	Build.Corner(image, CORNER)

	local self = setmetatable({
		Image = image,
		Settings = settings,
		Window = window,
		Sheet = nil, -- { Columns, Rows, Width, Height } while a flipbook plays
		Frame = 0,
		Elapsed = 0,
		RefreshQueued = false,
		Connections = {},
	}, Backdrop)

	for _, key in KEYS do
		table.insert(self.Connections, settings:Observe(key, function()
			self:QueueRefresh()
		end))
	end
	table.insert(self.Connections, RunService.Heartbeat:Connect(function(dt)
		self:Step(dt)
	end))
	return self
end

-- Several settings change together (Reset, first load), so rebuild once.
function Backdrop:QueueRefresh()
	if self.RefreshQueued then
		return
	end
	self.RefreshQueued = true
	task.defer(function()
		self.RefreshQueued = false
		self:Refresh()
	end)
end

function Backdrop:Refresh()
	local settings, image = self.Settings, self.Image
	self.Sheet = nil
	image.ImageRectSize, image.ImageRectOffset = Vector2.zero, Vector2.zero

	local assetId = Parse.AssetId(settings:Get("BackgroundImage"))
	if not assetId then
		image.Image = ""
		image.ImageTransparency = 1
		return
	end
	image.Image = `rbxassetid://{assetId}`
	image.ImageTransparency = settings:Get("BackgroundImageTransparency")

	if not settings:Get("BackgroundFlipbook") then
		return
	end
	local columns, rows = Parse.Grid(settings:Get("BackgroundFlipbookGrid"), false)
	local width, height = Parse.Grid(settings:Get("BackgroundFlipbookSize"), true)
	if columns and width and columns > 0 and rows > 0 and width > 0 and height > 0 then
		self.Sheet = { Columns = columns, Rows = rows, Width = width, Height = height }
		self.Frame, self.Elapsed = 0, 0
		self:ShowFrame()
	end
end

function Backdrop:ShowFrame()
	local sheet = self.Sheet
	local frameWidth, frameHeight = sheet.Width / sheet.Columns, sheet.Height / sheet.Rows
	local index = self.Frame % (sheet.Columns * sheet.Rows)
	self.Image.ImageRectSize = Vector2.new(frameWidth, frameHeight)
	self.Image.ImageRectOffset = Vector2.new((index % sheet.Columns) * frameWidth, math.floor(index / sheet.Columns) * frameHeight)
end

function Backdrop:Step(dt: number)
	if not self.Sheet or not self.Window.Enabled then
		return
	end
	local interval = 1 / self.Settings:Get("FlipbookFps")
	self.Elapsed += dt
	if self.Elapsed < interval then
		return
	end
	self.Frame += math.floor(self.Elapsed / interval)
	self.Elapsed %= interval
	self:ShowFrame()
end

function Backdrop:Destroy()
	for _, connection in self.Connections do
		if typeof(connection) == "RBXScriptConnection" then
			connection:Disconnect()
		else
			connection()
		end
	end
	self.Image:Destroy()
end

return Backdrop
