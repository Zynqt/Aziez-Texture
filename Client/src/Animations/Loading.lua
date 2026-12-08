-- The intro shown while the plugin opens. It stays up only as long as the real work takes
-- (with a short minimum so the name can be read), shows a calm progress bar instead of a spinner,
-- and every motion is critically damped: no overshoot, nothing that bounces on its own.

local RunService = game:GetService("RunService")

local UIUtills = require(script.Parent.Parent.Utills.UI)
local Motion = require(script.Parent.Parent.Utills.Motion)
local Build = require(script.Parent.Parent.Utills.Build)

local Quint = Enum.EasingStyle.Quint
local Sine = Enum.EasingStyle.Sine

local MIN_SECONDS = 1.4 -- long enough to read the name, short enough not to feel like waiting
local MAX_SECONDS = 10 -- stop waiting on the work and show the plugin anyway
local SWEEP_SECONDS = 1.2 -- one pass of the highlight across the bar
local BREATHE_SECONDS = 2.8 -- one slow pulse of the glow
local SETTLE_RATE = 7 -- how fast the glow follows its target, per second

local TITLE_REST = UDim2.new(0.5, 0, 0.5, -10)
local TITLE_RISE = UDim2.fromOffset(0, 10)
local BAR = { Width = 0.12, Height = 3, Offset = 26, Track = 0.9, Sweep = 0.4 }
local ACCENT = Color3.fromRGB(196, 178, 255)
local GLOW = { Rest = 0.5, Pulse = 0.08, ExitScale = 1.25 }
local HALFTONE_REST = 0.6

local function createBar(frame: Frame): (Frame, Frame, Frame)
	local track = Build.Make("Frame", {
		Name = "Progress",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, BAR.Offset),
		Size = UDim2.new(BAR.Width, 0, 0, BAR.Height),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 3,
	}, frame)
	Build.Corner(track, BAR.Height)

	local sweep = Build.Make("Frame", {
		Name = "Sweep",
		Size = UDim2.fromScale(BAR.Sweep, 1),
		BackgroundColor3 = ACCENT,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 4,
	}, track)
	Build.Make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, sweep)

	local fill = Build.Make("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = ACCENT,
		BorderSizePixel = 0,
		ZIndex = 5,
	}, track)
	Build.Corner(fill, BAR.Height)
	return track, sweep, fill
end

-- 0 -> 1, slow at both ends, so the highlight eases into and out of each pass.
local function easeInOut(alpha: number): number
	return (1 - math.cos(math.pi * alpha)) / 2
end

-- Plays the intro on `frame`. `work` runs alongside it and the intro ends once it returns;
-- `onFinished` runs after the intro has faded away.
return function(frame: Frame, onFinished: (() -> ())?, work: (() -> ())?)
	local title, glow, spinner = frame.Title, frame.Glow, frame.Loading
	local halftones = { frame.Halftone1, frame.Halftone2 }

	local workDone = work == nil
	if work then
		task.spawn(function()
			work()
			workDone = true
		end)
	end

	local alive = true
	local connection: RBXScriptConnection?
	local track, sweep, fill

	local function cleanup()
		alive = false
		if connection then
			connection:Disconnect()
			connection = nil
		end
		if track then
			track:Destroy()
		end
	end
	frame.Destroying:Connect(cleanup)

	local function finish()
		if not alive then
			return
		end
		cleanup()
		frame.Visible = false
		title.Position = TITLE_REST
		Motion.Scaler(glow).Set("Exit", 1)
		if onFinished then
			onFinished()
		end
	end

	spinner.Visible = false
	frame.Visible = true
	title.Position = TITLE_REST
	title.TextTransparency = 1
	glow.ImageTransparency = 1
	for _, halftone in halftones do
		halftone.ImageTransparency = 1
	end

	-- Animation speed 0 means no motion: wait for the work, then go straight to the plugin.
	if UIUtills.Duration(1) == 0 then
		while not workDone do
			task.wait()
		end
		finish()
		return
	end

	track, sweep, fill = createBar(frame)

	-- enter: the name settles up into place while it sharpens in, nothing overshoots
	title.Position = TITLE_REST + TITLE_RISE
	Motion.Scaler(title).Set("Enter", 0.94)
	Motion.Scaler(title).To("Enter", 1, 0.7, Quint)
	Motion.Tween(title, 0.7, Quint, { TextTransparency = 0, Position = TITLE_REST })
	Motion.Tween(track, 0.4, Sine, { BackgroundTransparency = BAR.Track }, nil, 0.3)
	Motion.Tween(sweep, 0.4, Sine, { BackgroundTransparency = 0 }, nil, 0.3)
	for _, halftone in halftones do
		Motion.Tween(halftone, 1.2, Sine, { ImageTransparency = HALFTONE_REST })
	end

	local elapsed, presence, presenceGoal = 0, 0, 1
	local exiting = false

	local function exit()
		presenceGoal = 0
		Motion.Scaler(glow).To("Exit", GLOW.ExitScale, 0.6, Quint)
		Motion.Tween(title, 0.45, Quint, { TextTransparency = 1, Position = TITLE_REST - TITLE_RISE })
		Motion.Tween(track, 0.3, Sine, { BackgroundTransparency = 1 })
		Motion.Tween(fill, 0.3, Sine, { BackgroundTransparency = 1 })
		for _, halftone in halftones do
			Motion.Tween(halftone, 0.45, Sine, { ImageTransparency = 1 })
		end
		task.delay(UIUtills.Duration(0.55), finish)
	end

	-- done: the highlight gives way to a bar that fills to the end, then everything leaves together
	local function complete()
		exiting = true
		Motion.Tween(sweep, 0.2, Sine, { BackgroundTransparency = 1 })
		Motion.Tween(fill, 0.45, Quint, { Size = UDim2.fromScale(1, 1) })
		task.delay(UIUtills.Duration(0.5), function()
			if alive then
				exit()
			end
		end)
	end

	connection = RunService.Heartbeat:Connect(function(dt: number)
		local step = dt / math.max(UIUtills.Duration(1), 0.001)
		elapsed += step

		presence += (presenceGoal - presence) * (1 - math.exp(-step * SETTLE_RATE))
		local pulse = math.sin(elapsed * 2 * math.pi / BREATHE_SECONDS) * GLOW.Pulse
		glow.ImageTransparency = 1 - presence * (1 - GLOW.Rest + pulse)

		if not exiting then
			local pass = easeInOut((elapsed % SWEEP_SECONDS) / SWEEP_SECONDS)
			sweep.Position = UDim2.fromScale(-BAR.Sweep + (1 + BAR.Sweep) * pass, 0)
			if (workDone and elapsed >= MIN_SECONDS) or elapsed >= MAX_SECONDS then
				complete()
			end
		end
	end)
end
