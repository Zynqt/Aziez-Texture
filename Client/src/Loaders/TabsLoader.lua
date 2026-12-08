local Tabs = require(script.Parent.Parent.Controllers.Tabs)

local TEXTURES_TAB = "Textures"
local MESHES_TAB = "Meshes"

return {
	Order = 6,
	Init = function(context)
		context.Tabs = Tabs.new(context.Background, context.Settings, function(tabName)
			context.ColorPicker:Close()
			-- The create popup belongs to the Textures tab.
			if tabName ~= TEXTURES_TAB then
				context.Library:SetPopupOpen(false)
			end
			if tabName == MESHES_TAB then
				task.spawn(context.Meshes.Refresh, context.Meshes)
			else
				context.Meshes:ClosePreview()
			end
		end)
	end,
}
