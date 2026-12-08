local Tabs = require(script.Parent.Parent.Controllers.Tabs)

local TEXTURES_TAB = "Textures"

return {
	Order = 6,
	Init = function(context)
		context.Tabs = Tabs.new(context.Background, context.Settings, function(tabName)
			context.ColorPicker:Close()
			-- The create popup belongs to the Textures tab.
			if tabName ~= TEXTURES_TAB then
				context.Library:SetPopupOpen(false)
			end
		end)
	end,
}
