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

return Parse
