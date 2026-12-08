local HttpService = game:GetService("HttpService")

local BASE_URL = "http://127.0.0.1:5749"
local OFFLINE_MESSAGE = "Can't reach the Aziez server. Start Server/server.py and allow HTTP requests."

local Api = {}

local function request(method: string, path: string, body: { [string]: any }?)
	local ok, response = pcall(function()
		return HttpService:RequestAsync({
			Url = BASE_URL .. path,
			Method = method,
			Headers = { ["Content-Type"] = "application/json" },
			Body = body and HttpService:JSONEncode(body) or nil,
		})
	end)
	if not ok then
		return nil, OFFLINE_MESSAGE
	end

	local decodedOk, decoded = pcall(HttpService.JSONDecode, HttpService, response.Body)
	if not response.Success then
		local detail = decodedOk and type(decoded) == "table" and decoded.detail
		return nil, type(detail) == "string" and detail or `Server error {response.StatusCode}`
	end
	return decodedOk and decoded or nil, nil
end

function Api.Ping()
	return request("GET", "/ping")
end

function Api.GetLibrary()
	return request("GET", "/library")
end

function Api.CreateFolder(fields: { name: string, parent: string?, color: string? })
	return request("POST", "/folders", fields)
end

function Api.DeleteFolder(id: string)
	return request("DELETE", `/folders/{id}`)
end

function Api.CreateTexture(fields: {
	name: string,
	assetId: string,
	folder: string?,
	flipbook: string?,
	resolution: string?,
})
	return request("POST", "/textures", fields)
end

-- Asks the server to put an asset id on the computer's clipboard (plugins cannot write to it).
function Api.CopyToClipboard(assetId: string)
	return request("POST", "/clipboard", { text = assetId })
end

function Api.DeleteTexture(id: string)
	return request("DELETE", `/textures/{id}`)
end

-- Stored models: the list holds only details, the encrypted data is fetched one model at a time.
function Api.GetMeshes()
	return request("GET", "/meshes")
end

function Api.GetMesh(id: string)
	return request("GET", `/meshes/{id}`)
end

function Api.SaveMesh(fields: { name: string, data: string, kind: string, parts: number, bytes: number })
	return request("POST", "/meshes", fields)
end

function Api.DeleteMesh(id: string)
	return request("DELETE", `/meshes/{id}`)
end

-- The plugin's settings, kept in ~/Aziez/settings.json next to the library.
function Api.GetSettings()
	return request("GET", "/settings")
end

function Api.SaveSettings(values: { [string]: any })
	return request("PUT", "/settings", { values = values })
end

return Api
