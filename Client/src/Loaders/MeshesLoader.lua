local Meshes = require(script.Parent.Parent.Controllers.Meshes)

local TAB_NAME = "Meshes"
local ICON = "rbxassetid://113694348615114"
-- Textures keeps slot 1 and Settings moves down, so the new tab sits between them.
local SIDE_ORDER = { Textures = 1, [TAB_NAME] = 2, Settings = 3 }

-- Adds the Meshes tab and its side button by cloning the Textures ones, so they share the look.
-- Runs before the Tabs loader, which picks up every frame and button it finds.
local function addTab(background: Frame)
	local frame = background.Tabs.Textures:Clone()
	frame.Name = TAB_NAME
	frame:ClearAllChildren()
	for _, decoration in background.Tabs.Textures:GetChildren() do
		if decoration:IsA("ImageLabel") then
			decoration:Clone().Parent = frame
		end
	end
	frame.Visible = false
	frame.Parent = background.Tabs

	local button = background.SideTab.Textures:Clone()
	button.Name = TAB_NAME
	button.Icon.Image = ICON
	button.Parent = background.SideTab
	for name, order in SIDE_ORDER do
		background.SideTab[name].LayoutOrder = order
	end
end

return {
	Order = 3.5,
	Init = function(context)
		addTab(context.Background)
		context.Meshes = Meshes.new(context.Background, context.Settings)
		context.Plugin.Unloading:Connect(function()
			context.Meshes:Destroy()
		end)
	end,
}
