-- Every setting the plugin has. Add a line here and it shows up in the Settings tab.
-- Type: "Number" (Min, Max, Decimals?), "Toggle", "Text" (Placeholder?), "Color" (Default is "#RRGGBB").
return {
	{ Key = "ApplyOnClick", Group = "Textures", Label = "Also apply a clicked texture to the selection", Type = "Toggle", Default = false },

	{ Key = "FlipbookFps", Group = "Flipbooks", Label = "Flipbook speed (frames per second)", Type = "Number", Default = 8, Min = 1, Max = 30 },

	{ Key = "AnimationSpeed", Group = "Interface", Label = "Animation speed (0 turns them off)", Type = "Number", Default = 1, Min = 0, Max = 3, Decimals = 2 },
	{ Key = "ConfirmDelete", Group = "Interface", Label = "Ask before deleting", Type = "Toggle", Default = true },
	{ Key = "StatusSeconds", Group = "Interface", Label = "Message duration (seconds)", Type = "Number", Default = 4, Min = 1, Max = 15 },

	{ Key = "AmbientMotion", Group = "Effects", Label = "Moving background effects", Type = "Toggle", Default = true },

	{ Key = "BackgroundImage", Group = "Background image", Label = "Image (asset id, empty for none)", Type = "Text", Default = "", Placeholder = "rbxassetid://..." },
	{ Key = "BackgroundImageTransparency", Group = "Background image", Label = "Image transparency (0 solid, 1 invisible)", Type = "Number", Default = 0.6, Min = 0, Max = 1, Decimals = 2 },
	{ Key = "BackgroundFlipbook", Group = "Background image", Label = "The image is a flipbook", Type = "Toggle", Default = false },
	{ Key = "BackgroundFlipbookGrid", Group = "Background image", Label = "Flipbook grid (columns x rows)", Type = "Text", Default = "4x4", Placeholder = "4x4" },
	{ Key = "BackgroundFlipbookSize", Group = "Background image", Label = "Flipbook sheet size in pixels", Type = "Text", Default = "1024x1024", Placeholder = "1024x1024" },

	{ Key = "ColorAccent", Group = "Colors", Label = "Accent (selected)", Type = "Color", Default = "#6E5ABE" },
	{ Key = "ColorBackground", Group = "Colors", Label = "Background", Type = "Color", Default = "#0C0C10" },
	{ Key = "ColorPanel", Group = "Colors", Label = "Panels and cards", Type = "Color", Default = "#191A21" },
	{ Key = "ColorButton", Group = "Colors", Label = "Buttons", Type = "Color", Default = "#30323F" },
	{ Key = "ColorText", Group = "Colors", Label = "Text", Type = "Color", Default = "#FFFFFF" },
}
