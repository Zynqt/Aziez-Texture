-- The layered folder icon (designed in Figma, file "Aziez – Folder Icon"): a back panel, a dark
-- inside and a tilted front flap with the item count. Back and front are grayscale so ImageColor3 tints them.

local FolderIcon = {}

local LAYERS = {
	Back = "rbxassetid://116086235485073",
	Inside = "rbxassetid://113303627418460",
	Front = "rbxassetid://106768157376531",
}
local COUNT_COLOR = Color3.fromRGB(41, 33, 64)
local COUNT_FONT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.ExtraBold, Enum.FontStyle.Italic)

FolderIcon.Image = LAYERS.Back

local function layer(icon: ImageLabel, name: string, image: string, depth: number): ImageLabel
	local label = Instance.new("ImageLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Image = image
	label.ScaleType = Enum.ScaleType.Fit
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(1, 1)
	label.ZIndex = icon.ZIndex + depth
	label.Parent = icon
	return label
end

local function createCount(front: ImageLabel): TextLabel
	local count = Instance.new("TextLabel")
	count.Name = "Count"
	count.BackgroundTransparency = 1
	count.AnchorPoint = Vector2.new(0.5, 0.5)
	count.Position = UDim2.fromScale(0.5, 0.63)
	count.Size = UDim2.fromScale(0.5, 0.2)
	count.Rotation = -2 -- follows the slant of the flap
	count.FontFace = COUNT_FONT
	count.TextColor3 = COUNT_COLOR
	count.TextScaled = true
	count.Text = ""
	count.ZIndex = front.ZIndex + 1
	count.Parent = front
	return count
end

-- Turns `icon` into the layered folder and returns the front flap (so it can be given its own depth).
-- The front follows the icon's ImageColor3, and every layer follows its ImageTransparency.
function FolderIcon.Apply(icon: ImageLabel, count: number?): ImageLabel
	icon.Image = LAYERS.Back
	icon.ScaleType = Enum.ScaleType.Fit
	local inside = layer(icon, "Inside", LAYERS.Inside, 1)
	local front = layer(icon, "Front", LAYERS.Front, 2)
	local label = createCount(front)

	local function sync()
		front.ImageColor3 = icon.ImageColor3
		front.ImageTransparency = icon.ImageTransparency
		inside.ImageTransparency = icon.ImageTransparency
		label.TextTransparency = icon.ImageTransparency
	end
	icon:GetPropertyChangedSignal("ImageColor3"):Connect(sync)
	icon:GetPropertyChangedSignal("ImageTransparency"):Connect(sync)
	sync()
	FolderIcon.SetCount(icon, count)
	return front
end

function FolderIcon.SetCount(icon: ImageLabel, count: number?)
	local front = icon:FindFirstChild("Front")
	local label = front and front:FindFirstChild("Count")
	if label then
		label.Text = count and tostring(count) or ""
	end
end

return FolderIcon
