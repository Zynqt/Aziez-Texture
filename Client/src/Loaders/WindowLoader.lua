local Build = require(script.Parent.Parent.Utills.Build)
local Window = require(script.Parent.Parent.Utills.Window)
local Responsive = require(script.Parent.Parent.Utills.Responsive)

local WINDOW_ID = "AziezWindow"
local CONTENT_SIZE = Vector2.new(960, 540)
local MIN_CONTENT_SIZE = Vector2.new(640, 400) -- below this the fixed-size popup and cards would not fit
local TOOLBAR_ICON = "rbxassetid://127667762830175"

return {
	Order = 1,
	Init = function(context)
		local ui = context.Root:FindFirstChild("UI_Aziez")
		assert(ui, "UI_Aziez must be inside the Aziez model")

		-- Our own window over the 3D view (CoreGui), in place of a Studio dock widget.
		local window = Window.new(context.Plugin, {
			Id = WINDOW_ID,
			Title = "Aziez",
			Icon = TOOLBAR_ICON,
			Size = CONTENT_SIZE,
			MinSize = MIN_CONTENT_SIZE,
		})

		local background = ui.Background:Clone()
		Build.Corner(background, 11) -- follows the window's rounded bottom corners
		-- squares the background's top corners off again under the title bar
		local topFill = Build.Make("Frame", {
			Name = "TopFill",
			Size = UDim2.new(1, 0, 0, 12),
			BorderSizePixel = 0,
			BackgroundColor3 = background.BackgroundColor3,
			ZIndex = 0,
		}, window.Content)
		background:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
			topFill.BackgroundColor3 = background.BackgroundColor3
		end)
		background.Parent = window.Content
		Responsive.Fit(window, background) -- fixed-size UI: a bigger window only adds room, never scales it

		local button = context.Plugin:CreateToolbar("Aziez"):CreateButton("Aziez", "Open the texture library", TOOLBAR_ICON)
		button.ClickableWhenViewportHidden = false -- the window lives over the 3D view
		button.Click:Connect(function()
			window:Toggle()
		end)

		context.Window = window
		context.Background = background
		context.Button = button
	end,
}
