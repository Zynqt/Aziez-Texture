-- Shows instances inside a ViewportFrame with an auto-fitted camera.
-- Still thumbnails cost nothing per frame; the preview orbits on its own and can be dragged and zoomed.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local FIELD_OF_VIEW = 40
local FIT_MARGIN = 1.25
local SPIN_SPEED = 0.6
local DRAG_SPEED = 0.01
local PITCH_LIMIT = math.rad(80)
local ZOOM_STEP = 0.9
local MIN_ZOOM, MAX_ZOOM = 0.3, 4
local THUMB_YAW, THUMB_PITCH = math.rad(35), math.rad(-22)

local MeshViewport = {}
MeshViewport.__index = MeshViewport

-- Wraps loose instances in one Model so they share a single bounding box.
local function gather(instances: { Instance }): Model
	local model = Instance.new("Model")
	model.Name = "Preview"
	for _, instance in instances do
		instance:Clone().Parent = model
	end
	return model
end

-- Only 3D content is shown, scripts and sounds are dead weight inside a viewport.
local function strip(model: Model)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") or descendant:IsA("Sound") then
			descendant:Destroy()
		end
	end
end

-- parent: the GuiObject that will hold the ViewportFrame.
function MeshViewport.new(parent: GuiObject, instances: { Instance }, interactive: boolean?)
	local frame = Instance.new("ViewportFrame")
	frame.Name = "Viewport"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.fromRGB(150, 150, 160)
	frame.LightColor = Color3.fromRGB(255, 250, 240)
	frame.LightDirection = Vector3.new(-0.4, -1, -0.6)
	frame.Parent = parent

	local model = gather(instances)
	strip(model)
	model.Parent = frame

	local camera = Instance.new("Camera")
	camera.FieldOfView = FIELD_OF_VIEW
	camera.Parent = frame
	frame.CurrentCamera = camera

	local center, size = model:GetBoundingBox()
	local radius = math.max(size.Magnitude / 2, 0.05)
	local fitDistance = radius / math.sin(math.rad(FIELD_OF_VIEW) / 2) * FIT_MARGIN

	local self = setmetatable({
		Frame = frame,
		Model = model,
		Camera = camera,
		Center = center.Position,
		FitDistance = fitDistance,
		Yaw = THUMB_YAW,
		Pitch = THUMB_PITCH,
		Zoom = 1,
		Connections = {},
	}, MeshViewport)

	self:Update()
	if interactive then
		self:BindInput()
	end
	return self
end

function MeshViewport:Update()
	local rotation = CFrame.fromOrientation(self.Pitch, self.Yaw, 0)
	local distance = self.FitDistance * self.Zoom
	self.Camera.CFrame = CFrame.lookAt(self.Center + rotation:VectorToWorldSpace(Vector3.new(0, 0, distance)), self.Center)
end

function MeshViewport:BindInput()
	local frame = self.Frame
	local dragging = false
	local resumeAt = 0

	table.insert(self.Connections, frame.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
		end
	end))
	table.insert(self.Connections, UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = false
			resumeAt = os.clock() + 1.5
		end
	end))
	table.insert(self.Connections, UserInputService.InputChanged:Connect(function(input)
		if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			self.Yaw -= input.Delta.X * DRAG_SPEED
			self.Pitch = math.clamp(self.Pitch - input.Delta.Y * DRAG_SPEED, -PITCH_LIMIT, PITCH_LIMIT)
			self:Update()
		end
	end))
	table.insert(self.Connections, frame.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			local factor = input.Position.Z > 0 and ZOOM_STEP or 1 / ZOOM_STEP
			self.Zoom = math.clamp(self.Zoom * factor, MIN_ZOOM, MAX_ZOOM)
			self:Update()
		end
	end))
	-- spins until grabbed, and drifts again shortly after letting go
	table.insert(self.Connections, RunService.RenderStepped:Connect(function(dt)
		if dragging or os.clock() < resumeAt or not frame.Visible then
			return
		end
		self.Yaw += dt * SPIN_SPEED
		self:Update()
	end))
end

function MeshViewport:Destroy()
	for _, connection in self.Connections do
		connection:Disconnect()
	end
	self.Frame:Destroy()
end

return MeshViewport
