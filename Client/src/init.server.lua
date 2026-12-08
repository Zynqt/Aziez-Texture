local Loader = require(script.Parent.Utills.Loader)

-- The plugin API only exists once the Aziez model is saved as a local plugin.
if not plugin then
	warn("Aziez: not running as a plugin, right-click the Aziez model and choose Save as Local Plugin")
	return
end

Loader.Run(script.Parent.Loaders, {
	Plugin = plugin,
	Root = script.Parent,
})
