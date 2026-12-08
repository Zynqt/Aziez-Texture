local HttpService = game:GetService("HttpService")

local Api = require(script.Parent.Parent.Utills.Api)
local Settings = require(script.Parent.Parent.Controllers.Settings)
local UIUtills = require(script.Parent.Parent.Utills.UI)

local STORAGE_KEY = "AziezSettings"
local UNSYNCED_KEY = "AziezSettingsUnsynced"
local SAVE_DELAY = 0.4 -- changes within this time go to the file in one write

-- Settings live in ~/Aziez/settings.json, next to the library, through the local server.
-- Studio's own plugin storage keeps a copy: it is used while the server is off, and it is written to the
-- file once the server is back, so a change is never lost.
local function createStore(plugin: Plugin)
	local pending: { [string]: any }? = nil
	local queued = false

	local function readCopy(): { [string]: any }?
		local raw = plugin:GetSetting(STORAGE_KEY)
		if type(raw) ~= "string" then
			return nil
		end
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
		return ok and type(decoded) == "table" and decoded or nil
	end

	local function writeFile(values: { [string]: any })
		local _, err = Api.SaveSettings(values)
		plugin:SetSetting(UNSYNCED_KEY, err ~= nil)
		if err then
			warn(`Aziez: settings were kept inside Studio only, not in your Aziez folder: {err}`)
		end
	end

	local function flush()
		queued = false
		local values = pending
		pending = nil
		if values then
			writeFile(values)
		end
	end

	return {
		Load = function()
			local copy = readCopy()
			local response = Api.GetSettings()
			if not response then
				return copy -- server off
			end
			if response.exists and plugin:GetSetting(UNSYNCED_KEY) ~= true then
				return response.values -- the file on this PC is the source of truth
			end
			if copy then
				writeFile(copy) -- first run with the server, or changes made while it was off
				return copy
			end
			return response.exists and response.values or nil
		end,

		Save = function(values)
			plugin:SetSetting(STORAGE_KEY, HttpService:JSONEncode(values))
			plugin:SetSetting(UNSYNCED_KEY, true) -- until the file confirms
			pending = values
			if not queued then
				queued = true
				task.delay(SAVE_DELAY, flush)
			end
		end,

		Flush = flush,
	}
end

return {
	Order = 3,
	Init = function(context)
		local store = createStore(context.Plugin)
		context.Settings = Settings.new(context.Background, store, context.ColorPicker)
		context.Settings:Observe("AnimationSpeed", UIUtills.SetSpeed)
		context.Plugin.Unloading:Connect(store.Flush)
	end,
}
