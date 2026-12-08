-- Every setting the plugin has. Add a line here and it shows up in the Settings tab.
-- Type: "Number" (Min, Max, Decimals?), "Toggle", "Color" (Default is "#RRGGBB").
return {
	{ Key = "ApplyOnClick", Group = "Textures", Label = "Also apply a clicked texture to the selection", Type = "Toggle", Default = false },

	{ Key = "FlipbookFps", Group = "Flipbooks", Label = "Flipbook speed (frames per second)", Type = "Number", Default = 8, Min = 1, Max = 30 },

	{ Key = "AnimationSpeed", Group = "Interface", Label = "Animation speed (0 turns them off)", Type = "Number", Default = 1, Min = 0, Max = 3, Decimals = 2 },
	{ Key = "ConfirmDelete", Group = "Interface", Label = "Ask before deleting", Type = "Toggle", Default = true },
	{ Key = "StatusSeconds", Group = "Interface", Label = "Message duration (seconds)", Type = "Number", Default = 4, Min = 1, Max = 15 },

	{ Key = "ColorAccent", Group = "Colors", Label = "Accent (selected)", Type = "Color", Default = "#6E5ABE" },
	{ Key = "ColorDecoration", Group = "Colors", Label = "Halftone and glow", Type = "Color", Default = "#4D4DAD" },
	{ Key = "ColorBackground", Group = "Colors", Label = "Background", Type = "Color", Default = "#0C0C10" },
	{ Key = "ColorPanel", Group = "Colors", Label = "Panels and cards", Type = "Color", Default = "#191A21" },
	{ Key = "ColorButton", Group = "Colors", Label = "Buttons", Type = "Color", Default = "#30323F" },
	{ Key = "ColorText", Group = "Colors", Label = "Text", Type = "Color", Default = "#FFFFFF" },
}
