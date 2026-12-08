-- Small helpers for building UI in code with the plugin's designed look.
local Build = {}

Build.Font = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.SemiBold)
-- The designed colors, so Theme recognises built elements and can recolor them.
Build.Panel = Color3.fromHex("#191A21")
Build.Button = Color3.fromHex("#30323F")
Build.Text = Color3.new(1, 1, 1)

function Build.Make(className: string, props: { [string]: any }, parent: Instance?): any
	local instance = Instance.new(className)
	for property, value in props do
		instance[property] = value
	end
	instance.Parent = parent
	return instance
end

function Build.Corner(parent: Instance, radius: number?)
	Build.Make("UICorner", { CornerRadius = UDim.new(0, radius or 6) }, parent)
end

function Build.Label(text: string, textSize: number, props: { [string]: any }?, parent: Instance?): TextLabel
	local label = Build.Make("TextLabel", {
		BackgroundTransparency = 1,
		Text = text,
		TextSize = textSize,
		TextColor3 = Build.Text,
		FontFace = Build.Font,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, nil)
	for property, value in props or {} do
		label[property] = value
	end
	label.Parent = parent
	return label
end

return Build
