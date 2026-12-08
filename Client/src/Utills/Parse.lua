local Parse = {}

-- Accepts "#RRGGBB", "RRGGBB" or "R,G,B" (0-255).
function Parse.Color(text: string): Color3?
	local trimmed = text:match("^%s*(.-)%s*$")
	local hex = trimmed:match("^#?(%x%x%x%x%x%x)$")
	if hex then
		return Color3.fromHex(hex)
	end
	local r, g, b = trimmed:match("^(%d+)%s*,%s*(%d+)%s*,%s*(%d+)$")
	if r then
		return Color3.fromRGB(math.min(255, r), math.min(255, g), math.min(255, b))
	end
	return nil
end

-- Accepts "rbxassetid://123", an asset link, "id=123" or just the digits. Returns the digits.
function Parse.AssetId(text: string): string?
	return text:match("rbxassetid://(%d+)")
		or text:match("asset/(%d+)")
		or text:match("id=(%d+)")
		or text:match("^%s*(%d+)%s*$")
end

-- "4x4" gives 4, 4. With allowSingle, "1024" gives 1024, 1024.
function Parse.Grid(text: string, allowSingle: boolean): (number?, number?)
	local a, b = text:match("^%s*(%d+)%s*[xX*,]%s*(%d+)%s*$")
	if not a and allowSingle then
		a = text:match("^%s*(%d+)%s*$")
		b = a
	end
	if not a then
		return nil, nil
	end
	return tonumber(a), tonumber(b)
end

return Parse
