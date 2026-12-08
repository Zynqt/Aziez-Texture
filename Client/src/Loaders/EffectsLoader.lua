local Backdrop = require(script.Parent.Parent.Controllers.Backdrop)
local Ambient = require(script.Parent.Parent.Controllers.Ambient)

return {
	Order = 4.5, -- after the settings and the theme, before the library fills the tabs
	Init = function(context)
		context.Backdrop = Backdrop.new(context.Background, context.Settings, context.Window)
		context.Ambient = Ambient.new(context.Background, context.Settings, context.Window)
		context.Plugin.Unloading:Connect(function()
			context.Backdrop:Destroy()
			context.Ambient:Destroy()
		end)
	end,
}
