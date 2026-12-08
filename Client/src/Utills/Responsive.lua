-- Lays the plugin UI out at one fixed size.
-- The window never scales the interface: cards, side bar buttons and settings rows keep their size at any
-- window size, and only the room around them changes (more cards per row, wider settings rows).
local Responsive = {}

local CARD = Vector2.new(88, 108)
local SIDEBAR_WIDTH = 44
local SIDEBAR_BUTTON = 34 -- side bar buttons are always square
local MARGIN = 9
local PAGE_RIGHT_GAP = 6
local CARD_NAMES = { FolderTemplate = true, Add = true, Card = true, Slot = true }

local CARD_SIZE = UDim2.fromOffset(CARD.X, CARD.Y)

local function layout(background: Instance)
	local side = background:FindFirstChild("SideTab")
	if side then
		side.Size = UDim2.new(0, SIDEBAR_WIDTH, 1, -16)
		for _, button in side:GetChildren() do
			if button:IsA("GuiButton") then
				button.Size = UDim2.fromOffset(SIDEBAR_BUTTON, SIDEBAR_BUTTON)
			end
		end
	end

	local tabs = background:FindFirstChild("Tabs")
	if not tabs then
		return
	end
	local left = MARGIN * 2 + SIDEBAR_WIDTH
	for _, page in tabs:GetChildren() do
		if page:IsA("GuiObject") then
			page.Position = UDim2.new(0, left, 0, MARGIN)
			page.Size = UDim2.new(1, -(left + PAGE_RIGHT_GAP), 1, -MARGIN * 2)
		end
	end
end

-- Sizes the cards of the Textures tab, now and as they are added later.
local function fixCards(window, background: Instance)
	local textures = background.Tabs:FindFirstChild("Textures")
	local page = textures and textures:FindFirstChild("1")
	local container = page and page:FindFirstChild("Container")
	if not container then
		return
	end
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") and CARD_NAMES[child.Name] then
			child.Size = CARD_SIZE
		end
	end
	window:Connect(container.ChildAdded, function(child)
		if child:IsA("GuiObject") and CARD_NAMES[child.Name] then
			child.Size = CARD_SIZE
		end
	end)
end

function Responsive.Fit(window, background: GuiObject)
	background.Size = UDim2.fromScale(1, 1)
	layout(background)
	fixCards(window, background)
end

return Responsive
