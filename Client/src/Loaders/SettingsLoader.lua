local HttpService = game:GetService("HttpService")

local Settings = require(script.Parent.Parent.Controllers.Settings)
local UIUtills = require(script.Parent.Parent.Utills.UI)

local STORAGE_KEY = "AziezSettings"

return {
	Order = 3,
	Init = function(context)
		local plugin = context.Plugin
		local store = {
			Load = function()
				local raw = plugin:GetSetting(STORAGE_KEY)
				if type(raw) ~= "string" then
					return nil
				end
				local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
				return ok and type(decoded) == "table" and decoded or nil
			end,
			Save = function(values)
				plugin:SetSetting(STORAGE_KEY, HttpService:JSONEncode(values))
			end,
		}

		context.Settings = Settings.new(context.Background, store, context.ColorPicker)
		context.Settings:Observe("AnimationSpeed", UIUtills.SetSpeed)
	end,
}
