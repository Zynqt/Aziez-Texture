local ColorPicker = require(script.Parent.Parent.Controllers.ColorPicker)

return {
	Order = 2,
	Init = function(context)
		context.ColorPicker = ColorPicker.new(context.Background)
	end,
}
