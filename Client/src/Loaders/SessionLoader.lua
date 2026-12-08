local Loading = require(script.Parent.Parent.Animations.Loading)
local UIUtills = require(script.Parent.Parent.Utills.UI)
local Motion = require(script.Parent.Parent.Utills.Motion)

return {
	Order = 7,
	Init = function(context)
		local window, button, library = context.Window, context.Button, context.Library
		local background = context.Background
		local introPlayed = false

		local function playIntro()
			local restore = UIUtills.HideExcept(background, background.LoadingScreen)
			-- the library loads while the intro plays, so the intro lasts as long as the loading does
			Loading(background.LoadingScreen, function()
				restore()
				Motion.Intro(background)
				library:Navigate(library.CurrentFolder) -- replays the card entrance now that they are visible
			end, function()
				library:Refresh()
			end)
		end

		local function onEnabledChanged()
			button:SetActive(window.Enabled)
			if not window.Enabled then
				return
			end
			if introPlayed then
				library:Refresh()
				return
			end
			introPlayed = true
			playIntro()
		end

		window.EnabledChanged:Connect(onEnabledChanged)
		context.Plugin.Unloading:Connect(function()
			library:Destroy()
			window:Destroy()
		end)

		if window.Enabled then
			onEnabledChanged()
		end
	end,
}
