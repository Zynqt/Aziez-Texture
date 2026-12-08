-- Keeps the whole plugin UI readable at any window size.
-- The UI is designed for DESIGN pixels. One UIScale grows or shrinks everything together, so text,
-- buttons, cards and popups keep their proportions. Below MIN_SCALE it stops shrinking, so text never
-- gets too small to read; the layout (wrapping lists and fractions) then uses the space that is left.
local Responsive = {}

local DESIGN = Vector2.new(960, 540)
local MIN_SCALE = 0.8
local MAX_SCALE = 4

-- Designed sizes, in the UI's own units
local CARD = Vector2.new(88, 108)
local SIDEBAR_WIDTH = 38
local SIDEBAR_BUTTON = Vector2.new(26, 33)
local MARGIN = 9
local CARD_NAMES = { FolderTemplate = true, Add = true, Card = true, Slot = true }

function Responsive.ScaleFor(width: number, height: number): number
	return math.clamp(math.min(width / DESIGN.X, height / DESIGN.Y), MIN_SCALE, MAX_SCALE)
end

-- Below the design size the whole UI shrinks, which would make the side bar and cards tiny.
-- They grow back as the window gets smaller (so fewer cards fit in a row).
function Responsive.BoostFor(scale: number): number
	return math.clamp(1 + (1 - scale) * 2.25, 1, 1.45)
end

local function cardSize(boost: number): UDim2
	return UDim2.fromOffset(math.round(CARD.X * boost), math.round(CARD.Y * boost))
end

local function applyBoost(background: Instance, boost: number)
	local sideWidth = math.round(SIDEBAR_WIDTH * boost)
	local side = background:FindFirstChild("SideTab")
	if side then
		side.Size = UDim2.new(0, sideWidth, 1, -16)
		for _, button in side:GetChildren() do
			if button:IsA("GuiButton") then
				button.Size = UDim2.fromOffset(math.round(SIDEBAR_BUTTON.X * boost), math.round(SIDEBAR_BUTTON.Y * boost))
			end
		end
	end
	local tabs = background:FindFirstChild("Tabs")
	if not tabs then
		return
	end
	local left = MARGIN * 2 + sideWidth
	for _, page in tabs:GetChildren() do
		if page:IsA("GuiObject") then
			page.Position = UDim2.new(0, left, 0, MARGIN)
			page.Size = UDim2.new(1, -(left + 6), 1, -MARGIN * 2)
		end
	end
	local textures = tabs:FindFirstChild("Textures")
	local page = textures and textures:FindFirstChild("1")
	local container = page and page:FindFirstChild("Container")
	if container then
		for _, child in container:GetChildren() do
			if child:IsA("GuiObject") and CARD_NAMES[child.Name] then
				child.Size = cardSize(boost)
			end
		end
	end
end

-- Scales `background` to fit the window's content area, and keeps it fitting as the window changes.
-- background.Size becomes 1/scale of the content, so after the UIScale it exactly fills it.
function Responsive.Fit(window, background: GuiObject): UIScale
	local uiScale = Instance.new("UIScale")
	uiScale.Name = "ResponsiveScale"
	uiScale.Parent = background

	local content, root = window.Content, window.Root
	local boost = 1

	-- cards are added later; they get the current size
	local textures = background.Tabs:FindFirstChild("Textures")
	local page = textures and textures:FindFirstChild("1")
	local container = page and page:FindFirstChild("Container")
	if container then
		window:Connect(container.ChildAdded, function(child)
			if child:IsA("GuiObject") and CARD_NAMES[child.Name] then
				child.Size = cardSize(boost)
			end
		end)
	end

	local function update()
		if window.Collapsed then
			return -- the content is folding away; keep it looking the way it did
		end
		-- Root.Size is in plain pixels (its open animation uses a separate UIScale), the title bar sits above the content
		local size = root.Size
		local border = content.Position.X.Offset
		local width = size.X.Offset - border * 2
		local height = size.Y.Offset - content.Position.Y.Offset - border
		if width <= 0 or height <= 0 then
			return
		end
		local scale = Responsive.ScaleFor(width, height)
		uiScale.Scale = scale
		background.Size = UDim2.fromScale(1 / scale, 1 / scale)
		boost = Responsive.BoostFor(scale)
		applyBoost(background, boost)
	end

	window:Connect(root:GetPropertyChangedSignal("Size"), update)
	update()
	return uiScale
end

return Responsive
