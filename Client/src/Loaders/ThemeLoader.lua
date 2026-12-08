local Theme = require(script.Parent.Parent.Controllers.Theme)

return {
	Order = 4,
	Init = function(context)
		context.Theme = Theme.new(context.Background, context.Settings)
	end,
}
