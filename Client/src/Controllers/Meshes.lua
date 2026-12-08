local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Selection = game:GetService("Selection")

local Api = require(script.Parent.Parent.Utills.Api)
local Build = require(script.Parent.Parent.Utills.Build)
local Motion = require(script.Parent.Parent.Utills.Motion)
local UIUtills = require(script.Parent.Parent.Utills.UI)
local MeshCodec = require(script.Parent.Parent.Utills.MeshCodec)
local MeshViewport = require(script.Parent.Parent.Utills.MeshViewport)

local CONFIRM_SECONDS = 3
local MAX_PAYLOAD = 11 * 1024 * 1024
local CARD_SIZE = Vector2.new(132, 160)
local PREVIEW_FADE = 0.2
local ERROR_COLOR = Color3.fromRGB(255, 120, 120)
local VIEW_BACKGROUND = Color3.fromRGB(14, 15, 20)
local STATUS_BACKGROUND = Color3.fromRGB(25, 26, 33)

local Meshes = {}
Meshes.__index = Meshes

-- helpers ----------------------------------------------------------------

local function formatBytes(bytes: number): string
	if bytes >= 1048576 then
		return `{math.floor(bytes / 104857.6) / 10} MB`
	end
	return `{math.max(1, math.floor(bytes / 102.4) / 10)} KB`
end

local function plural(count: number, noun: string): string
	return `{count} {noun}{count == 1 and "" or "s"}`
end

local function summary(mesh): string
	return `{mesh.kind} · {plural(mesh.parts, "part")}`
end

-- Drops anything already inside another selected instance, and the services.
local function selectedRoots(): { Instance }
	local selected = Selection:Get()
	local roots = {}
	for _, instance in selected do
		if instance.Parent == game or instance.Parent == nil then
			continue
		end
		local nested = false
		for _, other in selected do
			if other ~= instance and instance:IsDescendantOf(other) then
				nested = true
				break
			end
		end
		if not nested then
			table.insert(roots, instance)
		end
	end
	return roots
end

local function makeButton(text: string, color: Color3, props: { [string]: any }, parent: Instance): TextButton
	local button = Build.Make("TextButton", {
		Text = text,
		TextSize = 13,
		TextColor3 = Build.Text,
		FontFace = Build.Font,
		AutoButtonColor = false,
		BackgroundColor3 = color,
		BorderSizePixel = 0,
	}, nil)
	for property, value in props do
		button[property] = value
	end
	Build.Corner(button, 8)
	UIUtills.AddHover(button)
	button.Parent = parent
	return button
end

-- construction -----------------------------------------------------------

function Meshes.new(background: Frame, settings)
	local tab = background.Tabs.Meshes
	local self = setmetatable({
		Gui = background,
		Settings = settings,
		Accent = settings:Get("ColorAccent"),
		AskBeforeDelete = settings:Get("ConfirmDelete"),
		StatusSeconds = settings:Get("StatusSeconds"),
		Meshes = {},
		Cards = {},
		Cache = {},
		Busy = false,
		Loaded = false,
		LoadToken = 0,
		StatusToken = 0,
		Selected = nil,
		Preview = nil,
		ConfirmToken = 0,
		Connections = {},
	}, Meshes)

	self:BuildLayout(tab)
	self:BuildPreview(tab)
	self.Status = self:BuildStatus(tab)

	table.insert(self.Connections, self.StoreButton.MouseButton1Click:Connect(function()
		self:StoreSelection()
	end))
	table.insert(self.Connections, settings:Observe("ColorAccent", function(color)
		self.Accent = color
		UIUtills.SetBaseColor(self.StoreButton, color)
		UIUtills.SetBaseColor(self.InsertButton, color)
	end))
	return self
end

function Meshes:BuildLayout(tab: Frame)
	local content = Build.Make("Frame", { Name = "Content", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, tab)

	local header = Build.Make("Frame", { Name = "Header", Size = UDim2.new(1, 0, 0, 56), BackgroundTransparency = 1 }, content)
	Build.Label("Meshes", 22, { Position = UDim2.fromOffset(18, 8), Size = UDim2.fromOffset(120, 28) }, header)
	self.Count = Build.Label("", 12, {
		Position = UDim2.fromOffset(18, 34),
		Size = UDim2.fromOffset(240, 16),
		TextTransparency = 0.45,
	}, header)
	self.StoreButton = makeButton("Store Selection", self.Accent, {
		Name = "Store",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -18, 0, 11),
		Size = UDim2.fromOffset(150, 34),
	}, header)

	local grid = Build.Make("ScrollingFrame", {
		Name = "Grid",
		Position = UDim2.fromOffset(0, 56),
		Size = UDim2.new(1, 0, 1, -56),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageTransparency = 0.6,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, content)
	Build.Make("UIPadding", {
		PaddingLeft = UDim.new(0, 18),
		PaddingRight = UDim.new(0, 14),
		PaddingTop = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 18),
	}, grid)
	Build.Make("UIGridLayout", {
		CellSize = UDim2.fromOffset(CARD_SIZE.X, CARD_SIZE.Y),
		CellPadding = UDim2.fromOffset(12, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)
	self.Grid = grid

	self.Empty = Build.Label("", 14, {
		Name = "Empty",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.new(0.7, 0, 0, 60),
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 0.35,
		Visible = false,
	}, content)
end

function Meshes:BuildStatus(tab: Frame): TextLabel
	local label = Build.Label("", 12, {
		Name = "Status",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -11),
		Size = UDim2.new(0.6, 0, 0, 27),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0.08,
		BackgroundColor3 = STATUS_BACKGROUND,
		Visible = false,
		ZIndex = 50,
	}, tab)
	Build.Corner(label, 8)
	Build.Make("UIPadding", {
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
		PaddingTop = UDim.new(0, 5),
		PaddingBottom = UDim.new(0, 5),
	}, label)
	return label
end

function Meshes:BuildPreview(tab: Frame)
	local overlay = Build.Make("Frame", {
		Name = "Preview",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Active = true,
		Visible = false,
		ZIndex = 20,
	}, tab)
	local panel = Build.Make("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -56, 1, -40),
		BackgroundColor3 = Build.Panel,
		BorderSizePixel = 0,
		Active = true,
		ZIndex = 21,
	}, overlay)
	Build.Corner(panel, 12)
	Build.Make("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.92 }, panel)

	local view = Build.Make("Frame", {
		Name = "View",
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.new(1, -250, 1, -24),
		BackgroundColor3 = VIEW_BACKGROUND,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 22,
	}, panel)
	Build.Corner(view, 10)
	Build.Label("Drag to rotate · Scroll to zoom", 11, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(1, 0, 0, 14),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 0.6,
		ZIndex = 24,
	}, view)

	local info = Build.Make("Frame", {
		Name = "Info",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.new(0, 214, 1, -24),
		BackgroundTransparency = 1,
		ZIndex = 22,
	}, panel)
	self.PreviewName = Build.Label("", 20, {
		Size = UDim2.new(1, 0, 0, 52),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 22,
	}, info)
	self.PreviewDetails = Build.Label("", 13, {
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(1, 0, 0, 90),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextTransparency = 0.35,
		ZIndex = 22,
	}, info)

	local function bottomButton(text: string, color: Color3, offset: number)
		return makeButton(text, color, {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, offset),
			Size = UDim2.new(1, 0, 0, 36),
			ZIndex = 22,
		}, info)
	end
	self.InsertButton = bottomButton("Insert into Workspace", self.Accent, -92)
	self.DeleteButton = bottomButton("Delete", Build.Button, -46)
	self.CloseButton = bottomButton("Close", Build.Button, 0)

	self.PreviewView, self.PreviewOverlay = view, overlay
	table.insert(self.Connections, self.CloseButton.MouseButton1Click:Connect(function()
		self:ClosePreview()
	end))
	table.insert(self.Connections, overlay.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			self:ClosePreview()
		end
	end))
	table.insert(self.Connections, self.InsertButton.MouseButton1Click:Connect(function()
		self:InsertSelected()
	end))
	table.insert(self.Connections, self.DeleteButton.MouseButton1Click:Connect(function()
		self:DeleteSelected()
	end))
end

-- status -----------------------------------------------------------------

function Meshes:SetStatus(text: string, isError: boolean?)
	self.StatusToken += 1
	local token = self.StatusToken
	self.Status.Text = text
	self.Status.TextColor3 = isError and ERROR_COLOR or Build.Text
	UIUtills.Show(self.Status, 0.2)
	task.delay(self.StatusSeconds, function()
		if token == self.StatusToken then
			UIUtills.Hide(self.Status, 0.2)
		end
	end)
end

function Meshes:SetEmpty(text: string?)
	self.Empty.Visible = text ~= nil
	self.Empty.Text = text or ""
end

-- data -------------------------------------------------------------------

-- Fetches one model's encrypted data from the server and decrypts it. Cached after the first time.
function Meshes:LoadModel(id: string): ({ Instance }?, string?)
	if self.Cache[id] then
		return self.Cache[id], nil
	end
	local response, err = Api.GetMesh(id)
	if not response then
		return nil, err
	end
	local instances, reason = MeshCodec.Unpack(response.data)
	if not instances then
		return nil, reason
	end
	self.Cache[id] = instances
	return instances, nil
end

function Meshes:Refresh(): boolean
	local data, err = Api.GetMeshes()
	if not data then
		self.Meshes = {}
		self:Render()
		self:SetEmpty(err or "Could not load your meshes")
		self:SetStatus(err or "Could not load your meshes", true)
		return false
	end
	self.Loaded = true
	self.Meshes = data.meshes
	table.sort(self.Meshes, function(a, b)
		return a.created > b.created
	end)
	local alive = {}
	for _, mesh in self.Meshes do
		alive[mesh.id] = true
	end
	for id, instances in self.Cache do
		if not alive[id] then
			for _, instance in instances do
				instance:Destroy()
			end
			self.Cache[id] = nil
		end
	end
	self:Render()
	return true
end

-- cards ------------------------------------------------------------------

function Meshes:Render()
	self.LoadToken += 1
	local token = self.LoadToken
	for _, card in self.Cards do
		if card.Thumbnail then
			card.Thumbnail:Destroy()
		end
		card.Button:Destroy()
	end
	self.Cards = {}

	local totalBytes = 0
	for _, mesh in self.Meshes do
		totalBytes += mesh.stored
	end
	self.Count.Text = #self.Meshes == 0 and "" or `{plural(#self.Meshes, "model")} · {formatBytes(totalBytes)} stored`
	if #self.Meshes == 0 then
		self:SetEmpty(self.Loaded and "Nothing stored yet.\nSelect a model or MeshPart in the Explorer and press Store Selection." or nil)
		return
	end
	self:SetEmpty(nil)

	for index, mesh in self.Meshes do
		table.insert(self.Cards, self:BuildCard(mesh, index))
	end
	-- thumbnails decode one at a time so a big library never freezes Studio
	task.spawn(function()
		for _, card in self.Cards do
			if token ~= self.LoadToken then
				return
			end
			self:FillThumbnail(card)
			task.wait()
		end
	end)
end

function Meshes:BuildCard(mesh, index: number)
	local button = Build.Make("TextButton", {
		Name = mesh.id,
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Build.Button,
		BorderSizePixel = 0,
		LayoutOrder = index,
	}, self.Grid)
	Build.Corner(button, 10)
	UIUtills.AddHover(button)

	local holder = Build.Make("Frame", {
		Name = "Holder",
		Position = UDim2.fromOffset(6, 6),
		Size = UDim2.new(1, -12, 0, CARD_SIZE.X - 12),
		BackgroundColor3 = VIEW_BACKGROUND,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, button)
	Build.Corner(holder, 8)
	local placeholder = Build.Label("···", 18, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 0.6,
	}, holder)

	Build.Label(mesh.name, 12, {
		Position = UDim2.fromOffset(8, CARD_SIZE.X - 4),
		Size = UDim2.new(1, -16, 0, 16),
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, button)
	Build.Label(summary(mesh), 10, {
		Position = UDim2.fromOffset(8, CARD_SIZE.X + 12),
		Size = UDim2.new(1, -16, 0, 14),
		TextTransparency = 0.5,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, button)

	button.MouseButton1Click:Connect(function()
		self:OpenPreview(mesh)
	end)
	return { Mesh = mesh, Button = button, Holder = holder, Placeholder = placeholder }
end

function Meshes:FillThumbnail(card)
	local instances, err = self:LoadModel(card.Mesh.id)
	if not card.Button.Parent then
		return
	end
	if not instances then
		card.Placeholder.Text = "!"
		card.Placeholder.TextColor3 = ERROR_COLOR
		card.Button:SetAttribute("LoadError", err)
		return
	end
	card.Placeholder:Destroy()
	card.Thumbnail = MeshViewport.new(card.Holder, instances, false)
end

-- preview ----------------------------------------------------------------

function Meshes:OpenPreview(mesh)
	local instances, err = self:LoadModel(mesh.id)
	if not instances then
		self:SetStatus(err or "Could not open this model", true)
		return
	end
	self:DisposePreview()
	self.Selected = mesh
	self.Preview = MeshViewport.new(self.PreviewView, instances, true)
	self.PreviewName.Text = mesh.name
	self.PreviewDetails.Text = `{summary(mesh)}\nStored: {formatBytes(mesh.stored)}\nOriginal: {formatBytes(mesh.bytes)}\nAdded: {os.date("%b %d, %Y", mesh.created)}`
	self:ResetDelete()
	UIUtills.Show(self.PreviewOverlay, PREVIEW_FADE)
end

function Meshes:DisposePreview()
	if self.Preview then
		self.Preview:Destroy()
		self.Preview = nil
	end
end

function Meshes:ClosePreview()
	self.Selected = nil
	self:ResetDelete()
	UIUtills.Hide(self.PreviewOverlay, PREVIEW_FADE, function()
		if not self.Selected then
			self:DisposePreview()
		end
	end)
end

-- actions ----------------------------------------------------------------

function Meshes:StoreSelection()
	if self.Busy then
		return
	end
	local roots = selectedRoots()
	if #roots == 0 then
		self:SetStatus("Select a model or MeshPart in the Explorer first", true)
		return
	end

	self.Busy = true
	self.StoreButton.Text = "Encrypting…"
	local ok, result, size = pcall(MeshCodec.Pack, roots)
	if not ok then
		self:FinishStore(`Could not read the selection: {result}`, true)
		return
	end
	if #result > MAX_PAYLOAD then
		self:FinishStore("That model is too large to store (over 8 MB compressed)", true)
		return
	end

	local name = #roots == 1 and roots[1].Name or `{roots[1].Name} +{#roots - 1}`
	local kind, parts = MeshCodec.Describe(roots)
	self.StoreButton.Text = "Uploading…"
	local mesh, err = Api.SaveMesh({ name = name, data = result, kind = kind, parts = parts, bytes = size })
	if not mesh then
		self:FinishStore(err or "The server refused the model", true)
		return
	end
	self:FinishStore(`Stored "{mesh.name}" ({formatBytes(mesh.stored)} encrypted)`)
	Motion.Pulse(self.StoreButton)
	self:Refresh()
end

function Meshes:FinishStore(message: string, isError: boolean?)
	self.Busy = false
	self.StoreButton.Text = "Store Selection"
	self:SetStatus(message, isError)
end

function Meshes:InsertSelected()
	local mesh = self.Selected
	local instances = mesh and self:LoadModel(mesh.id)
	if not instances then
		return
	end

	local recording = ChangeHistoryService:TryBeginRecording("Insert stored model")
	local container
	if #instances == 1 then
		container = instances[1]:Clone()
	else
		container = Instance.new("Model")
		container.Name = mesh.name
		for _, instance in instances do
			instance:Clone().Parent = container
		end
	end

	local camera = workspace.CurrentCamera
	if camera and container:IsA("PVInstance") then
		local extent = container:IsA("Model") and container:GetExtentsSize().Magnitude or container.Size.Magnitude
		local distance = math.clamp(extent * 1.2, 8, 80)
		container:PivotTo(CFrame.new(camera.CFrame.Position + camera.CFrame.LookVector * distance))
	end
	container.Parent = workspace
	Selection:Set({ container })
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end

	Motion.Pulse(self.InsertButton)
	self:SetStatus(`Inserted "{mesh.name}" in front of the camera`)
end

function Meshes:ResetDelete()
	self.ConfirmToken += 1
	self.DeleteButton.Text = "Delete"
end

function Meshes:DeleteSelected()
	local mesh = self.Selected
	if not mesh then
		return
	end
	if self.AskBeforeDelete and self.DeleteButton.Text == "Delete" then
		self.DeleteButton.Text = "Click again to delete"
		local token = self.ConfirmToken + 1
		self.ConfirmToken = token
		task.delay(CONFIRM_SECONDS, function()
			if token == self.ConfirmToken then
				self:ResetDelete()
			end
		end)
		return
	end

	local _, err = Api.DeleteMesh(mesh.id)
	if err then
		self:SetStatus(err, true)
		return
	end
	self:ClosePreview()
	self:SetStatus(`Deleted "{mesh.name}"`)
	self:Refresh()
end

function Meshes:Destroy()
	self.LoadToken += 1
	for _, connection in self.Connections do
		if typeof(connection) == "RBXScriptConnection" then
			connection:Disconnect()
		elseif type(connection) == "function" then
			connection()
		end
	end
	self:DisposePreview()
end

return Meshes
