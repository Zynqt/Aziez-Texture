local Library = require(script.Parent.Parent.Controllers.Library)

return {
	Order = 5,
	Init = function(context)
		context.Library = Library.new(context.Background, context.Settings, context.ColorPicker)
	end,
}
