local Loader = {}

local function loadModules(folder: Instance)
	local entries = {}
	for _, child in folder:GetChildren() do
		if not child:IsA("ModuleScript") then
			continue
		end
		local ok, loaded = pcall(require, child)
		if ok and type(loaded) == "table" then
			table.insert(entries, { Name = child.Name, Module = loaded })
		else
			warn(`Aziez: could not require loader {child.Name}: {loaded}`)
		end
	end

	table.sort(entries, function(a, b)
		local orderA, orderB = a.Module.Order or math.huge, b.Module.Order or math.huge
		if orderA ~= orderB then
			return orderA < orderB
		end
		return a.Name < b.Name
	end)
	return entries
end

-- Requires every ModuleScript in `folder` and calls its Init(context), lowest Order first.
-- Loaders share `context`, so later ones can use what earlier ones added.
-- Stops at the first failure because later loaders depend on earlier ones.
function Loader.Run(folder: Instance, context: { [string]: any }): boolean
	for _, entry in loadModules(folder) do
		if type(entry.Module.Init) ~= "function" then
			warn(`Aziez: loader {entry.Name} has no Init function`)
			return false
		end
		local ok, err = xpcall(entry.Module.Init, debug.traceback, context)
		if not ok then
			warn(`Aziez: loader {entry.Name} failed: {err}`)
			return false
		end
	end
	return true
end

return Loader
