local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Api = require(script.Parent.Parent.Utills.Api)
local Apply = require(script.Parent.Parent.Utills.Apply)
local UIUtills = require(script.Parent.Parent.Utills.UI)
local Parse = require(script.Parent.Parent.Utills.Parse)
local Build = require(script.Parent.Parent.Utills.Build)
local Motion = require(script.Parent.Parent.Utills.Motion)
local FolderIcon = require(script.Parent.Parent.Utills.FolderIcon)

local CONFIRM_SECONDS = 3
local ORDER = { Back = 2, Folder = 10, Texture = 100000 }
local FADE = { Popup = 0.25, Option = 0.2, Card = 0.25, Status = 0.2, Stagger = 0.03, MaxStagger = 12 }
local CRUMB_DIM = 0.45
local SEARCH_DELAY = 0.15
local ERROR_COLOR = Color3.fromRGB(255, 120, 120)
local TEXT_COLOR = Color3.new(1, 1, 1)
local EMPTY_ICON = "rbxassetid://89066909633452"
local OFFLINE_ICON = "rbxassetid://124083495810388"
local STATUS_BACKGROUND = Color3.fromRGB(25, 26, 33)

local Library = {}
Library.__index = Library

-- helpers ---------------------------------------------------------------

local function trim(text: string): string
	return (text:match("^%s*(.-)%s*$"))
end

local function parseAssetId(text: string): string?
	return text:match("rbxassetid://(%d+)")
		or text:match("asset/(%d+)")
		or text:match("id=(%d+)")
		or text:match("^(%d+)$")
end

local function parseColor(text: string): string?
	local color = Parse.Color(text)
	return color and "#" .. color:ToHex():upper() or nil
end

local function parseGrid(text: string, allowSingle: boolean): (number?, number?)
	local a, b = text:match("^(%d+)%s*[xX*,]%s*(%d+)$")
	if not a and allowSingle then
		a = text:match("^(%d+)$")
		b = a
	end
	if not a then
		return nil, nil
	end
	return tonumber(a), tonumber(b)
end

local function inFolder(items: { any }, key: string, folderId: string?): { any }
	local result = {}
	for _, item in items do
		if item[key] == folderId then
			table.insert(result, item)
		end
	end
	table.sort(result, function(a, b)
		return a.name:lower() < b.name:lower()
	end)
	return result
end

local function findById(items: { any }, id: string): any?
	for _, item in items do
		if item.id == id then
			return item
		end
	end
	return nil
end

local function matching(items: { any }, query: string): { any }
	local result = {}
	for _, item in items do
		if item.name:lower():find(query, 1, true) then
			table.insert(result, item)
		end
	end
	table.sort(result, function(a, b)
		return a.name:lower() < b.name:lower()
	end)
	return result
end

local function plural(count: number, noun: string): string
	return `{count} {noun}{count == 1 and "" or "s"}`
end

local function showFrame(entry)
	local frameWidth = entry.Width / entry.Columns
	local frameHeight = entry.Height / entry.Rows
	local index = entry.Frame % (entry.Columns * entry.Rows)
	entry.Image.ImageRectSize = Vector2.new(frameWidth, frameHeight)
	entry.Image.ImageRectOffset =
		Vector2.new((index % entry.Columns) * frameWidth, math.floor(index / entry.Columns) * frameHeight)
end

local function createStatusLabel(parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = "Status"
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.new(0.5, 0, 1, -11)
	label.Size = UDim2.new(0.6, 0, 0, 27)
	label.AutomaticSize = Enum.AutomaticSize.Y -- a long message wraps onto more lines instead of running out of the box
	label.TextWrapped = true
	label.BackgroundColor3 = STATUS_BACKGROUND
	label.BackgroundTransparency = 0.08
	label.FontFace = Build.Font
	label.TextSize = 12
	label.TextColor3 = TEXT_COLOR
	label.Visible = false
	label.ZIndex = 50

	Build.Corner(label, 8)
	Build.Make("UIPadding", {
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
		PaddingTop = UDim.new(0, 5),
		PaddingBottom = UDim.new(0, 5),
	}, label)
	Build.Make("UIStroke", {
		Color = Color3.new(1, 1, 1),
		Transparency = 0.94,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, label)

	label.Parent = parent
	return label
end

-- construction -----------------------------------------------------------

function Library.new(background: Frame, settings, picker)
	local container = background.Tabs.Textures["1"].Container
	local popup = background.Popups.Create

	local self = setmetatable({
		Gui = background,
		Container = container,
		Header = container.Header,
		Breadcrumb = container.Header.Breadcrumb,
		CrumbTemplate = container.Header.Breadcrumb.CrumbTemplate,
		SeparatorTemplate = container.Header.Breadcrumb.SeparatorTemplate,
		Count = container.Header.Count,
		Search = container.Header.Search,
		EmptyState = container.EmptyState,
		FolderTemplate = container.FolderTemplate,
		AddCard = container.Add,
		Popup = popup,
		PopupOpen = false,
		PopupType = nil,
		Settings = settings,
		Picker = picker,
		SelectedColor = settings:Get("ColorAccent"),
		TypeButtonColor = settings:Get("ColorButton"),
		FlipbookInterval = 1 / settings:Get("FlipbookFps"),
		StatusSeconds = settings:Get("StatusSeconds"),
		AskBeforeDelete = settings:Get("ConfirmDelete"),
		ApplyOnClick = settings:Get("ApplyOnClick"),
		Status = createStatusLabel(background),
		StatusToken = 0,
		Data = { folders = {}, textures = {} },
		CurrentFolder = nil,
		Query = "",
		Loaded = false,
		Offline = false,
		EmptyShown = false,
		SearchToken = 0,
		Rendered = {},
		Previous = {},
		AnimatedCount = 0,
		Flipbooks = {},
		FlipbookElapsed = 0,
		Connections = {},
	}, Library)

	-- Remember the designed look first, so fades always return to it.
	UIUtills.Capture(popup)
	UIUtills.Capture(self.FolderTemplate)
	UIUtills.Capture(self.AddCard)
	UIUtills.Capture(self.Header)
	UIUtills.Capture(self.EmptyState)
	popup.FolderTypeButton:SetAttribute("ThemeLocked", true) -- colored here with the accent
	popup.TextureTypeButton:SetAttribute("ThemeLocked", true)

	-- a long path keeps its last crumbs in view and never runs under the search box
	local crumbLayout = self.Breadcrumb:FindFirstChildOfClass("UIListLayout")
	self.Breadcrumb.ClipsDescendants = true
	local function alignCrumbs()
		local overflow = crumbLayout.AbsoluteContentSize.X > self.Breadcrumb.AbsoluteSize.X
		crumbLayout.HorizontalAlignment = overflow and Enum.HorizontalAlignment.Right or Enum.HorizontalAlignment.Left
	end
	self:Connect(crumbLayout:GetPropertyChangedSignal("AbsoluteContentSize"), alignCrumbs)
	self:Connect(self.Breadcrumb:GetPropertyChangedSignal("AbsoluteSize"), alignCrumbs)

	popup.Visible = false
	self.FolderTemplate.Visible = false
	self.AddCard.LayoutOrder = 1
	self.AddButton = Motion.Slot(self.AddCard).Button
	picker:Attach(popup.Types.Folder.FolderColor)
	self:Bind()
	self:BindPopupFields()
	self:SetPopupType("Folder", true)
	self:ObserveSettings()
	return self
end

function Library:Connect(signal: RBXScriptSignal, callback)
	table.insert(self.Connections, signal:Connect(callback))
end

function Library:Bind()
	local popup = self.Popup
	UIUtills.AddHover(self.AddButton, self.AddCard)
	Motion.Center(self.AddCard.Image)
	Motion.AddSpotlight(self.AddButton, self.AddCard, {
		Stroke = self.AddCard:FindFirstChildOfClass("UIStroke"),
		Layers = { [self.AddCard.Image] = 1.8 },
	})
	for _, button in {
		self.Popup.Close,
		self.Popup.Types.Folder.CreateButton,
		self.Popup.Types.Texture.CreateButton,
		self.EmptyState.Action,
	} do
		Motion.AddButtonSpotlight(button)
	end
	-- The two type buttons sit on top of a sliding pill, so they only brighten their text.
	for _, name in { "Folder", "Texture" } do
		local button = popup[`{name}TypeButton`]
		self:Connect(button.MouseEnter, function()
			Motion.Tween(button, 0.15, Enum.EasingStyle.Sine, { TextTransparency = 0 })
		end)
		self:Connect(button.MouseLeave, function()
			Motion.Tween(button, 0.25, Enum.EasingStyle.Sine, {
				TextTransparency = button:GetAttribute("Orig_TextTransparency") or 0,
			})
		end)
	end
	UIUtills.AddHover(popup.Close)
	self:Connect(popup.Close.MouseButton1Click, function()
		self:SetPopupOpen(false)
	end)
	self:BindSearchMotion()
	UIUtills.AddHover(self.EmptyState.Action)
	UIUtills.AddHover(self.Gui.SideTab.Textures)
	UIUtills.AddHover(popup.Types.Folder.CreateButton)
	UIUtills.AddHover(popup.Types.Texture.CreateButton)

	self:Connect(self.AddButton.MouseButton1Click, function()
		self:SetPopupOpen(not self.PopupOpen)
	end)
	self:Connect(popup.FolderTypeButton.MouseButton1Click, function()
		self:SetPopupType("Folder")
	end)
	self:Connect(popup.TextureTypeButton.MouseButton1Click, function()
		self:SetPopupType("Texture")
	end)
	self:Connect(popup.Types.Folder.CreateButton.MouseButton1Click, function()
		self:SubmitFolder()
	end)
	self:Connect(popup.Types.Texture.CreateButton.MouseButton1Click, function()
		self:SubmitTexture()
	end)
	self:Connect(RunService.Heartbeat, function(dt)
		self:StepFlipbooks(dt)
	end)
	self:Connect(self.Search:GetPropertyChangedSignal("Text"), function()
		self.SearchToken += 1
		local token = self.SearchToken
		task.delay(SEARCH_DELAY, function()
			if token == self.SearchToken then
				self:SetQuery(self.Search.Text)
			end
		end)
	end)
	self:Connect(self.EmptyState.Action.MouseButton1Click, function()
		self:Refresh()
	end)
end

function Library:Destroy()
	for _, connection in self.Connections do
		connection:Disconnect()
	end
	self.Gui:Destroy()
end

-- status -----------------------------------------------------------------

function Library:SetStatus(text: string, isError: boolean?)
	self.StatusToken += 1
	local token = self.StatusToken
	self.Status.Text = text
	self.Status.TextColor3 = isError and ERROR_COLOR or TEXT_COLOR
	UIUtills.Show(self.Status, FADE.Status)
	task.delay(self.StatusSeconds, function()
		if token == self.StatusToken then
			UIUtills.Hide(self.Status, FADE.Status)
		end
	end)
end

-- data -------------------------------------------------------------------

function Library:Refresh(): boolean
	local data, err = Api.GetLibrary()
	if not data then
		self.Offline = true
		self:SetStatus(err or "Could not load the library", true)
		self:Render()
		return false
	end
	self.Offline = false
	self.Loaded = true
	self.Data = data
	if self.CurrentFolder and not findById(data.folders, self.CurrentFolder) then
		self.CurrentFolder = nil
		self.Rendered = {}
	end
	self:Render()
	return true
end

-- Runs an Api call, reports failures, and reloads the library on success.
function Library:Mutate(call, ...): boolean
	local result, err = call(...)
	if not result then
		self:SetStatus(err or "Request failed", true)
		return false
	end
	return self:Refresh()
end

function Library:Navigate(folderId: string?)
	self.CurrentFolder = folderId
	self.Query = ""
	self.Search.Text = ""
	self.Rendered = {} -- every card of the new folder animates in
	self:Render()
end

-- rendering --------------------------------------------------------------

function Library:ClearCards()
	table.clear(self.Flipbooks)
	for _, child in self.Container:GetChildren() do
		if child.Name == "Card" then
			child:Destroy()
		end
	end
end

-- spec: Key, Name, Image, Order, OnClick, OnDelete?, Dim?, Thumbnail?, Badge?, Folder?, Count?
-- Only cards that were not on screen before fade in, one after another.
function Library:CreateCard(spec)
	local card = self.FolderTemplate:Clone()
	card.Name = "Card"
	card.LayoutOrder = spec.Order
	card.FolderName.Text = spec.Name
	card.Image.Image = spec.Image
	local layers = { [card.Image] = 1.5 }
	if spec.Folder then
		layers[FolderIcon.Apply(card.Image, spec.Count)] = 1.6 -- the front flap floats in front of the back
	end
	if spec.Thumbnail then
		card.Image.Size = UDim2.fromScale(0.873, 0.58) -- leaves room for the name underneath
		card.Image.ScaleType = Enum.ScaleType.Crop
		card.Image.ImageColor3 = TEXT_COLOR -- the folder template is purple, a texture must show its own colors
		Build.Corner(card.Image, 6)
		card.FolderName.Position = UDim2.fromScale(0.045, 0.66)
	end
	if spec.Badge then
		card.Badge.Text = spec.Badge
		card.Badge.Visible = true
	end
	if spec.Dim then
		card.Image:SetAttribute("Orig_ImageTransparency", spec.Dim)
		card.Image.ImageTransparency = spec.Dim
	end
	local slot = Motion.Slot(card)
	slot.Name = "Card"
	local button = slot.Button
	button.MouseButton1Click:Connect(spec.OnClick)
	if spec.OnDelete then
		button.MouseButton2Click:Connect(function()
			self:ConfirmDelete(card, spec.OnDelete)
		end)
	end
	UIUtills.AddHover(button, card)
	Motion.Center(card.Image)
	Motion.AddSpotlight(button, card, { Stroke = card:FindFirstChildOfClass("UIStroke"), Layers = layers })
	slot.Parent = self.Container

	self.Rendered[spec.Key] = true
	if self.Previous[spec.Key] then
		card.Visible = true
	else
		local delay = math.min(self.AnimatedCount, FADE.MaxStagger) * FADE.Stagger
		self.AnimatedCount += 1
		UIUtills.Show(card, FADE.Card, delay)
		Motion.PopIn(card.Image, 0.55, delay)
		Motion.SlideIn(card.FolderName, Vector2.new(0, 10), 0.6, delay + 0.05)
	end
	return card
end

function Library:ConfirmDelete(card: Frame, onConfirm)
	if not self.AskBeforeDelete then
		onConfirm()
		return
	end
	local confirmUntil = card:GetAttribute("ConfirmUntil")
	if confirmUntil and os.clock() < confirmUntil then
		onConfirm()
		return
	end

	local label = card.FolderName
	local original = label.Text
	card:SetAttribute("ConfirmUntil", os.clock() + CONFIRM_SECONDS)
	label.Text = "Right-click again to delete"
	task.delay(CONFIRM_SECONDS, function()
		if card.Parent then
			label.Text = original
			card:SetAttribute("ConfirmUntil", nil)
		end
	end)
end

function Library:SetQuery(text: string)
	local query = trim(text):lower()
	if query == self.Query then
		return
	end
	self.Query = query
	self:Render()
end

-- What the grid shows: search results from everywhere, or the contents of the current folder.
function Library:Listing()
	local data = self.Data
	if self.Offline then
		return {}, {}, nil
	end
	if self.Query ~= "" then
		return matching(data.folders, self.Query), matching(data.textures, self.Query), nil
	end
	local current = self.CurrentFolder and findById(data.folders, self.CurrentFolder)
	return inFolder(data.folders, "parent", self.CurrentFolder), inFolder(data.textures, "folder", self.CurrentFolder), current
end

local function fadeText(label: TextLabel, transparency: number)
	local info = TweenInfo.new(UIUtills.Duration(0.15), Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
	TweenService:Create(label, info, { TextTransparency = transparency }):Play()
end

function Library:AddCrumb(order: number, text: string, onClick: (() -> ())?)
	local crumb = self.CrumbTemplate:Clone()
	crumb.Name = "Crumb"
	crumb.LayoutOrder = order
	crumb.Text = text
	crumb.Visible = true
	UIUtills.SetLook(crumb, "TextTransparency", onClick and CRUMB_DIM or 0)
	if onClick then
		crumb.MouseButton1Click:Connect(onClick)
		crumb.MouseEnter:Connect(function()
			fadeText(crumb, 0)
		end)
		crumb.MouseLeave:Connect(function()
			fadeText(crumb, CRUMB_DIM)
		end)
	end
	crumb.Parent = self.Breadcrumb
end

function Library:AddSeparator(order: number)
	local separator = self.SeparatorTemplate:Clone()
	separator.Name = "Separator"
	separator.LayoutOrder = order
	separator.Visible = true
	separator.Parent = self.Breadcrumb
end

-- Textures / Folder / Subfolder, every part but the last one is a link.
function Library:RenderBreadcrumb(current)
	for _, child in self.Breadcrumb:GetChildren() do
		if child.Name == "Crumb" or child.Name == "Separator" then
			child:Destroy()
		end
	end

	if self.Query ~= "" then
		self:AddCrumb(1, "Search results", nil)
		return
	end

	local path = {}
	local folder = current
	while folder and #path < 50 do
		table.insert(path, 1, folder)
		folder = folder.parent and findById(self.Data.folders, folder.parent)
	end

	local order = 1
	self:AddCrumb(order, "Textures", #path > 0 and function()
		self:Navigate(nil)
	end or nil)
	for index, step in path do
		self:AddSeparator(order + 1)
		order += 2
		self:AddCrumb(order, step.name, index < #path and function()
			self:Navigate(step.id)
		end or nil)
	end
end

function Library:RenderCount(folderCount: number, textureCount: number)
	if self.Offline then
		self.Count.Text = "Offline"
	elseif self.Query ~= "" then
		self.Count.Text = plural(folderCount + textureCount, "result")
	else
		self.Count.Text = `{plural(folderCount, "folder")} · {plural(textureCount, "texture")}`
	end
end

function Library:UpdateEmptyState(shownCount: number)
	local title, subtitle
	if self.Offline then
		title, subtitle = "Can't reach the server", "Start the Aziez server (python Server/server.py), then retry."
	elseif self.Loaded and shownCount == 0 then
		if self.Query ~= "" then
			title, subtitle = "No matches", `Nothing is named "{self.Query}".`
		else
			title, subtitle = "Nothing here yet", "Click Add to create a folder or save a texture."
		end
	end

	local state = self.EmptyState
	local wanted = title ~= nil
	if wanted then
		state.Title.Text = title
		state.Subtitle.Text = subtitle
		state.Action.Visible = self.Offline
		state.Icon.Image = self.Offline and OFFLINE_ICON or EMPTY_ICON
		state.Icon.ImageColor3 = self.Offline and ERROR_COLOR or TEXT_COLOR
	end
	if wanted == self.EmptyShown then
		return
	end
	self.EmptyShown = wanted
	if wanted then
		UIUtills.Show(state, FADE.Card)
		Motion.PopIn(state.Icon, 0.5)
		Motion.Float(state.Icon, 5, 2.4)
	else
		UIUtills.Hide(state, FADE.Status)
		Motion.StopFloat(state.Icon)
	end
end

function Library:Render()
	self:ClearCards()
	self.Previous, self.Rendered, self.AnimatedCount = self.Rendered, {}, 0

	local folders, textures, current = self:Listing()
	self:RenderBreadcrumb(current)
	self:RenderCount(#folders, #textures)

	local folderImage = FolderIcon.Image
	if current then
		self:CreateCard({
			Key = "back",
			Name = "Back",
			Image = folderImage,
			Folder = true,
			Order = ORDER.Back,
			Dim = 0.5,
			OnClick = function()
				self:Navigate(current.parent)
			end,
		})
	end

	for index, folder in folders do
		local card = self:CreateCard({
			Key = `folder:{folder.id}`,
			Name = folder.name,
			Image = folderImage,
			Folder = true,
			Count = #inFolder(self.Data.folders, "parent", folder.id) + #inFolder(self.Data.textures, "folder", folder.id),
			Order = ORDER.Folder + index,
			OnClick = function()
				self:Navigate(folder.id)
			end,
			OnDelete = function()
				self:Mutate(Api.DeleteFolder, folder.id)
			end,
		})
		if folder.color then
			card.Image.ImageColor3 = Color3.fromHex(folder.color)
		end
	end

	for index, texture in textures do
		self:CreateTextureCard(texture, ORDER.Texture + index)
	end

	self:UpdateEmptyState(#folders + #textures)
end

function Library:CreateTextureCard(texture, order: number)
	local card
	card = self:CreateCard({
		Key = `texture:{texture.id}`,
		Name = texture.name,
		Image = `rbxassetid://{texture.assetId}`,
		Order = order,
		Thumbnail = true,
		Badge = texture.flipbook and "FLIP" or nil,
		OnClick = function()
			self:ClickTexture(texture, card)
		end,
		OnDelete = function()
			self:Mutate(Api.DeleteTexture, texture.id)
		end,
	})

	local columns, rows = parseGrid(texture.flipbook or "", false)
	local width, height = parseGrid(texture.resolution or "", true)
	if columns and width then
		local entry = {
			Image = card.Image,
			Columns = columns,
			Rows = rows,
			Width = width,
			Height = height,
			Frame = 0,
		}
		showFrame(entry)
		table.insert(self.Flipbooks, entry)
	end
end

function Library:StepFlipbooks(dt: number)
	if #self.Flipbooks == 0 then
		return
	end
	self.FlipbookElapsed += dt
	if self.FlipbookElapsed < self.FlipbookInterval then
		return
	end
	self.FlipbookElapsed = 0
	for _, entry in self.Flipbooks do
		entry.Frame += 1
		showFrame(entry)
	end
end

-- Asks the server to put the texture's id on the clipboard.
function Library:CopyTexture(texture, card: GuiObject): boolean
	local result, err = Api.CopyToClipboard(texture.assetId)
	if not result then
		-- A server from before this feature answers "Not Found".
		self:SetStatus(err == "Not Found" and "Restart the Aziez server to update it, then try again" or err or "Could not copy", true)
		return false
	end
	self:SetStatus(`Copied {texture.assetId} to the clipboard`)
	Motion.Pulse(card)
	return true
end

-- Clicking a texture copies its id, and optionally applies it to whatever is selected.
function Library:ClickTexture(texture, card: GuiObject)
	local copied = self:CopyTexture(texture, card)
	if not self.ApplyOnClick then
		return
	end
	local count = Apply.ToSelection(texture.assetId)
	if count > 0 then
		self:SetStatus(
			copied and `Copied {texture.assetId} and applied it to {count} object(s)`
				or `Applied "{texture.name}" to {count} object(s)`
		)
	end
end

-- create popup -----------------------------------------------------------

-- The search box widens while it has focus and its icon lights up.
function Library:BindSearchMotion()
	local search = self.Search
	local icon = search:FindFirstChild("Icon")
	local stroke = search:FindFirstChildOfClass("UIStroke")
	local restSize = search.Size
	local restStroke = stroke and stroke.Transparency
	search.Focused:Connect(function()
		Motion.Tween(search, 0.5, Enum.EasingStyle.Quint, { Size = restSize + UDim2.fromOffset(60, 0) })
		if icon then
			Motion.Tween(icon, 0.3, Enum.EasingStyle.Quint, { ImageTransparency = 0 })
			Motion.Scaler(icon).To("Focus", 1.2, 0.4, Enum.EasingStyle.Back)
		end
		if stroke then
			Motion.Tween(stroke, 0.3, Enum.EasingStyle.Sine, { Transparency = 0.3 })
		end
	end)
	search.FocusLost:Connect(function()
		Motion.Tween(search, 0.5, Enum.EasingStyle.Quint, { Size = restSize })
		if icon then
			Motion.Tween(icon, 0.3, Enum.EasingStyle.Quint, { ImageTransparency = icon:GetAttribute("Orig_ImageTransparency") or 0.45 })
			Motion.Scaler(icon).To("Focus", 1, 0.4, Enum.EasingStyle.Quint)
		end
		if stroke then
			Motion.Tween(stroke, 0.3, Enum.EasingStyle.Sine, { Transparency = restStroke })
		end
	end)
end

function Library:SetPopupOpen(open: boolean)
	if self.PopupOpen == open then
		return
	end
	self.PopupOpen = open
	if open then
		UIUtills.Show(self.Popup, FADE.Popup)
		Motion.SlideIn(self.Popup, Vector2.new(0, 28), 0.55)
		Motion.Tween(self.AddCard.Image, 0.5, Enum.EasingStyle.Back, { Rotation = 45 })
		if self.PopupType == "Texture" then
			self:PrefillFromSelection()
		end
	else
		self.Picker:Close()
		UIUtills.Hide(self.Popup, FADE.Popup)
		Motion.SlideOut(self.Popup, Vector2.new(0, 12), FADE.Popup)
		Motion.Tween(self.AddCard.Image, 0.45, Enum.EasingStyle.Back, { Rotation = 0 })
	end
end

-- The option frames cross-fade; `instant` is only for the first setup.
function Library:SetPopupType(typeName: string, instant: boolean?)
	if self.PopupType == typeName then
		return
	end
	self.PopupType = typeName

	for _, name in { "Folder", "Texture" } do
		local active = name == typeName
		local frame = self.Popup.Types[name]
		if instant then
			frame.Visible = active
		elseif active then
			UIUtills.Show(frame, FADE.Option)
			Motion.SlideIn(frame, Vector2.new(typeName == "Texture" and 22 or -22, 0), 0.5)
		else
			UIUtills.Hide(frame, FADE.Option)
			Motion.SlideOut(frame, Vector2.new(typeName == "Texture" and -22 or 22, 0), FADE.Option)
		end
	end
	self:UpdateTypeButtons(instant)

	if typeName == "Texture" and not instant then
		self:PrefillFromSelection()
	end
end

-- The accent pill slides under the chosen type, and the action buttons wear the accent.
function Library:UpdateTypeButtons(instant: boolean?)
	local popup = self.Popup
	local pill = popup.TypeTrack.Pill
	local position = UDim2.new(self.PopupType == "Texture" and 0.5 or 0, 3, 0, 3)
	if instant then
		pill.Position = position
		pill.BackgroundColor3 = self.SelectedColor
	else
		Motion.Tween(pill, 0.55, Enum.EasingStyle.Back, { Position = position })
		Motion.Tween(pill, 0.3, Enum.EasingStyle.Sine, { BackgroundColor3 = self.SelectedColor })
	end
	for _, name in { "Folder", "Texture" } do
		local button = popup[`{name}TypeButton`]
		local transparency = name == self.PopupType and 0 or 0.45
		button:SetAttribute("Orig_TextTransparency", transparency) -- what fades return to
		if instant then
			button.TextTransparency = transparency
		else
			Motion.Tween(button, 0.25, Enum.EasingStyle.Sine, { TextTransparency = transparency })
		end
	end
	for _, create in { popup.Types.Folder.CreateButton, popup.Types.Texture.CreateButton } do
		UIUtills.SetBaseColor(create, self.SelectedColor, instant)
	end
end

-- Inputs light up their border while focused, and the previews follow what is typed.
function Library:BindPopupFields()
	local folder, texture = self.Popup.Types.Folder, self.Popup.Types.Texture
	local template = self.FolderTemplate.Image
	local folderPreview, texturePreview = folder.Preview, texture.Preview

	FolderIcon.Apply(folderPreview.Icon)
	folderPreview.Icon.ImageColor3 = template.ImageColor3
	local function paintFolder()
		local name = trim(folder.FolderName.Text)
		folderPreview.Title.Text = name ~= "" and name or "Folder name"
		local color = Parse.Color(trim(folder.FolderColor.Text)) or template.ImageColor3
		Motion.Tween(folderPreview.Icon, 0.25, Enum.EasingStyle.Sine, { ImageColor3 = color })
	end
	local function paintTexture()
		local name = trim(texture.TextureName.Text)
		local assetId = parseAssetId(trim(texture.TextureId.Text))
		texturePreview.Title.Text = name ~= "" and name or "Texture name"
		texturePreview.Thumb.Image = assetId and `rbxassetid://{assetId}` or ""
		texturePreview.Sub.Text = assetId and `Asset {assetId}` or "Paste an asset id to preview it"
	end
	for _, box in { folder.FolderName, folder.FolderColor } do
		self:Connect(box:GetPropertyChangedSignal("Text"), paintFolder)
	end
	for _, box in { texture.TextureName, texture.TextureId } do
		self:Connect(box:GetPropertyChangedSignal("Text"), paintTexture)
	end

	for _, fields in { folder, texture } do
		for _, box in fields:GetChildren() do
			if box:IsA("TextBox") then
				local border = box:FindFirstChildOfClass("UIStroke")
				self:Connect(box.Focused, function()
					Motion.Tween(border, 0.25, Enum.EasingStyle.Sine, { Color = self.SelectedColor, Transparency = 0.15 })
				end)
				self:Connect(box.FocusLost, function()
					Motion.Tween(border, 0.3, Enum.EasingStyle.Sine, {
						Color = Color3.new(1, 1, 1),
						Transparency = border:GetAttribute("Orig_Transparency") or 0.92,
					})
				end)
			end
		end
	end
end

function Library:ObserveSettings()
	local settings = self.Settings
	settings:Observe("FlipbookFps", function(fps)
		self.FlipbookInterval = 1 / fps
	end)
	settings:Observe("StatusSeconds", function(seconds)
		self.StatusSeconds = seconds
	end)
	settings:Observe("ConfirmDelete", function(enabled)
		self.AskBeforeDelete = enabled
	end)
	settings:Observe("ApplyOnClick", function(enabled)
		self.ApplyOnClick = enabled
	end)
	settings:Observe("ColorAccent", function(color)
		self.SelectedColor = color
		self:UpdateTypeButtons()
	end)
	settings:Observe("ColorButton", function(color)
		self.TypeButtonColor = color
		self:UpdateTypeButtons()
	end)
end

function Library:PrefillFromSelection()
	local fields = self.Popup.Types.Texture
	if fields.TextureName.Text ~= "" or fields.TextureId.Text ~= "" then
		return
	end
	local name, assetId = Apply.ReadSelection()
	if assetId then
		fields.TextureName.Text = name
		fields.TextureId.Text = assetId
	end
end

function Library:FinishCreate(fields: Instance)
	for _, child in fields:GetChildren() do
		if child:IsA("TextBox") then
			child.Text = ""
		end
	end
	self:SetPopupOpen(false)
end

function Library:SubmitFolder()
	local fields = self.Popup.Types.Folder
	local name = trim(fields.FolderName.Text)
	if name == "" then
		self:SetStatus("Give the folder a name", true)
		return
	end

	local colorText = trim(fields.FolderColor.Text)
	local color = colorText ~= "" and parseColor(colorText) or nil
	if colorText ~= "" and not color then
		self:SetStatus("Color must look like #FF8800 or 255,136,0", true)
		return
	end

	if self:Mutate(Api.CreateFolder, { name = name, parent = self.CurrentFolder, color = color }) then
		self:FinishCreate(fields)
	end
end

function Library:SubmitTexture()
	local fields = self.Popup.Types.Texture
	local assetId = parseAssetId(trim(fields.TextureId.Text))
	if not assetId then
		self:SetStatus("TextureId must be an asset id or rbxassetid:// link", true)
		return
	end

	local flipbookText = trim(fields.Flipbook.Text)
	local resolutionText = trim(fields.Resulution.Text)
	local flipbook, resolution
	if flipbookText ~= "" then
		local columns, rows = parseGrid(flipbookText, false)
		local width, height = parseGrid(resolutionText, true)
		if not columns then
			self:SetStatus("Flipbook must look like 4x4 (columns x rows)", true)
			return
		end
		if not width then
			self:SetStatus("A flipbook needs a resolution like 1024 or 1024x512", true)
			return
		end
		flipbook, resolution = `{columns}x{rows}`, `{width}x{height}`
	end

	local result = self:Mutate(Api.CreateTexture, {
		name = trim(fields.TextureName.Text),
		assetId = assetId,
		folder = self.CurrentFolder,
		flipbook = flipbook,
		resolution = resolution,
	})
	if result then
		self:FinishCreate(fields)
	end
end

return Library
