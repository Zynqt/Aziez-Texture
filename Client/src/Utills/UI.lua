local module = {}
module.__index = module

local TweenService = game:GetService("TweenService")

local TransparencySetting = {
	["Frame"] = "BackgroundTransparency",
	["TextLabel"] = "TextTransparency",
	["ImageLabel"] = "ImageTransparency"
}
function module.FadeOut(frame, Time)
	for _, v in ipairs(frame:GetDescendants()) do
		if not TransparencySetting[v.ClassName] then
			continue
		end
		
		TweenService:Create(
			v,
			TweenInfo.new(Time, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
			{
				[TransparencySetting[v.ClassName]] = 1
			}
		):Play()
	end
end

function module.FadeIn(frame, Time)
	for _, v in ipairs(frame:GetDescendants()) do
		if not TransparencySetting[v.ClassName] then
			continue
		end

		TweenService:Create(
			v,
			TweenInfo.new(Time, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
			{
				[TransparencySetting[v.ClassName]] = v:GetAttribute("OriginalTransparency") or 0
			}
		):Play()
	end
end

local speed = 1

-- 1 is normal, 2 is twice as fast, 0 turns fades and tweens into instant changes.
function module.SetSpeed(multiplier: number)
	speed = math.max(0, multiplier)
end

function module.Duration(seconds: number): number
	return speed > 0 and seconds / speed or 0
end

local ORIGINAL_PREFIX = "Orig_"
local BASE_COLOR = "BaseColor"
local HOVER_TIME = 0.12
local HOVER_LIGHTEN = 0.12

-- Latest Show/Hide call per frame, so an older Hide never hides a frame that was shown again.
local fadeTokens = setmetatable({}, { __mode = "k" })

local function fadeProps(instance: Instance): { string }
	local props = {}
	if instance:IsA("GuiObject") then
		table.insert(props, "BackgroundTransparency")
	end
	if instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox") then
		table.insert(props, "TextTransparency")
	end
	if instance:IsA("ImageLabel") or instance:IsA("ImageButton") then
		table.insert(props, "ImageTransparency")
	end
	if instance:IsA("UIStroke") then
		table.insert(props, "Transparency")
	end
	return props
end

local function forEachInstance(frame: Instance, callback: (Instance) -> ())
	callback(frame)
	for _, descendant in frame:GetDescendants() do
		callback(descendant)
	end
end

-- Remembers the current transparencies as the "fully shown" look. Safe to call repeatedly.
function module.Capture(frame: Instance)
	forEachInstance(frame, function(instance)
		for _, prop in fadeProps(instance) do
			local attribute = ORIGINAL_PREFIX .. prop
			if instance:GetAttribute(attribute) == nil then
				instance:SetAttribute(attribute, instance[prop])
			end
		end
	end)
end

-- Fades `frame` and everything inside it in to its captured look.
function module.Show(frame: GuiObject, time: number?, delay: number?)
	fadeTokens[frame] = (fadeTokens[frame] or 0) + 1
	module.Capture(frame)

	local fromHidden = not frame.Visible
	frame.Visible = true
	local info = TweenInfo.new(module.Duration(time or 0.25), Enum.EasingStyle.Sine, Enum.EasingDirection.Out, 0, false, module.Duration(delay or 0))
	forEachInstance(frame, function(instance)
		for _, prop in fadeProps(instance) do
			if fromHidden then
				instance[prop] = 1
			end
			TweenService:Create(instance, info, { [prop] = instance:GetAttribute(ORIGINAL_PREFIX .. prop) }):Play()
		end
	end)
end

-- Fades `frame` and everything inside it out, then sets Visible to false.
function module.Hide(frame: GuiObject, time: number?, onHidden: (() -> ())?)
	local duration = module.Duration(time or 0.2)
	fadeTokens[frame] = (fadeTokens[frame] or 0) + 1
	local token = fadeTokens[frame]
	module.Capture(frame)

	local info = TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
	forEachInstance(frame, function(instance)
		for _, prop in fadeProps(instance) do
			TweenService:Create(instance, info, { [prop] = 1 }):Play()
		end
	end)

	task.delay(duration, function()
		if fadeTokens[frame] ~= token then
			return
		end
		frame.Visible = false
		if onHidden then
			onHidden()
		end
	end)
end

local function tweenColor(target: GuiObject, color: Color3)
	TweenService:Create(target, TweenInfo.new(HOVER_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
		BackgroundColor3 = color,
	}):Play()
end

-- Lightens `target` (default: the button itself) while the mouse is over `button`.
function module.AddHover(button: GuiButton, target: GuiObject?)
	local subject = target or button
	if subject:GetAttribute(BASE_COLOR) == nil then
		subject:SetAttribute(BASE_COLOR, subject.BackgroundColor3)
	end
	button.MouseEnter:Connect(function()
		tweenColor(subject, subject:GetAttribute(BASE_COLOR):Lerp(Color3.new(1, 1, 1), HOVER_LIGHTEN))
	end)
	button.MouseLeave:Connect(function()
		tweenColor(subject, subject:GetAttribute(BASE_COLOR))
	end)
end

-- Changes the resting color that AddHover returns to, with a tween.
function module.SetBaseColor(target: GuiObject, color: Color3, instant: boolean?)
	target:SetAttribute(BASE_COLOR, color)
	if instant then
		target.BackgroundColor3 = color
	else
		tweenColor(target, color)
	end
end

-- Sets a transparency-like property and remembers it as the "fully shown" look,
-- so later Show/Hide fades return to it.
function module.SetLook(instance: Instance, property: string, value: number)
	instance:SetAttribute(ORIGINAL_PREFIX .. property, value)
	instance[property] = value
end

-- While the mouse is over `button`, `image` grows a little and `stroke` gets brighter.
function module.AddLift(button: GuiButton, image: GuiObject, stroke: UIStroke?)
	local size, position = image.Size, image.Position
	local grow = UDim2.fromScale(size.X.Scale * 0.06, size.Y.Scale * 0.06)
	local function tween(target: Instance, goal: { [string]: any })
		local info = TweenInfo.new(module.Duration(0.15), Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
		TweenService:Create(target, info, goal):Play()
	end
	button.MouseEnter:Connect(function()
		tween(image, { Size = size + grow, Position = position - UDim2.fromScale(grow.X.Scale / 2, grow.Y.Scale / 2) })
		if stroke then
			tween(stroke, { Transparency = 0.55 })
		end
	end)
	button.MouseLeave:Connect(function()
		tween(image, { Size = size, Position = position })
		if stroke then
			tween(stroke, { Transparency = stroke:GetAttribute(ORIGINAL_PREFIX .. "Transparency") or 0.9 })
		end
	end)
end

-- Hides every GuiObject under `frame` (including inside Folders) except `keep`.
-- Returns a function that restores each one's previous Visible value.
function module.HideExcept(frame: Instance, keep: GuiObject): () -> ()
	local previous = {}
	local function hide(container: Instance)
		for _, child in container:GetChildren() do
			if child == keep then
				continue
			end
			if child:IsA("GuiObject") then
				previous[child] = child.Visible
				child.Visible = false
			elseif child:IsA("Folder") then
				hide(child)
			end
		end
	end
	hide(frame)

	return function()
		for gui, visible in previous do
			gui.Visible = visible
		end
	end
end

return module
