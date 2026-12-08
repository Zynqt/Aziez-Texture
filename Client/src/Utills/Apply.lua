local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Selection = game:GetService("Selection")

local FACES = Enum.NormalId:GetEnumItems()
local FACE_PREFIX = "AziezTexture_"

local Apply = {}

local function setPartFaces(part: BasePart, url: string)
	for _, face in FACES do
		local name = FACE_PREFIX .. face.Name
		local texture = part:FindFirstChild(name)
		if not texture then
			texture = Instance.new("Texture")
			texture.Name = name
			texture.Face = face
			texture.Parent = part
		end
		texture.Texture = url
	end
end

-- First match wins, so specific classes go before BasePart.
local TARGETS = {
	{
		Class = "MeshPart",
		Set = function(instance, url) instance.TextureID = url end,
		Get = function(instance) return instance.TextureID end,
	},
	{ Class = "BasePart", Set = setPartFaces },
	{
		Class = "Decal", -- also covers Texture
		Set = function(instance, url) instance.Texture = url end,
		Get = function(instance) return instance.Texture end,
	},
	{
		Class = "ImageLabel",
		Set = function(instance, url) instance.Image = url end,
		Get = function(instance) return instance.Image end,
	},
	{
		Class = "ImageButton",
		Set = function(instance, url) instance.Image = url end,
		Get = function(instance) return instance.Image end,
	},
	{
		Class = "SurfaceAppearance",
		Set = function(instance, url) instance.ColorMap = url end,
		Get = function(instance) return instance.ColorMap end,
	},
}

local function findTarget(instance: Instance)
	for _, target in TARGETS do
		if instance:IsA(target.Class) then
			return target
		end
	end
	return nil
end

function Apply.ToSelection(assetId: string): number
	local url = `rbxassetid://{assetId}`
	local recording = ChangeHistoryService:TryBeginRecording("Aziez: apply texture")
	local count = 0
	for _, instance in Selection:Get() do
		local target = findTarget(instance)
		if target then
			target.Set(instance, url)
			count += 1
		end
	end
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end
	return count
end

-- Returns the name and asset id of the first selected object that holds a texture.
function Apply.ReadSelection(): (string?, string?)
	for _, instance in Selection:Get() do
		local target = findTarget(instance)
		local value = target and target.Get and target.Get(instance)
		local id = value and tostring(value):match("%d+")
		if id then
			return instance.Name, id
		end
	end
	return nil, nil
end

return Apply
