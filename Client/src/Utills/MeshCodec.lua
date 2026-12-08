-- Turns instances into one compact, encrypted base64 string and back.
-- Pipeline: serialize (rbxm) -> Zstd -> stream cipher -> header -> base64.
-- The cipher keeps stored models unreadable on disk and detects corruption. The key ships inside the
-- plugin, so treat it as obfuscation, not protection against someone who has the plugin.
local SerializationService = game:GetService("SerializationService")
local EncodingService = game:GetService("EncodingService")

local MAGIC = "AZM1"
local KEY = "Aziez/Meshes/v1"
local COMPRESSION = Enum.CompressionAlgorithm.Zstd
local COMPRESSION_LEVEL = 9
-- magic (4) + nonce (8) + checksum of the compressed bytes (4)
local HEADER_SIZE = 16
local MODULUS = 65521

local MeshCodec = {}

-- helpers ----------------------------------------------------------------

local function hashText(text: string): number
	local h = 2166136261
	for i = 1, #text do
		h = bit32.bxor(h, string.byte(text, i))
		h = bit32.bxor(h, bit32.lshift(h, 13))
		h = bit32.bxor(h, bit32.rshift(h, 17))
		h = bit32.bxor(h, bit32.lshift(h, 5))
	end
	return h
end

local function checksum(data: buffer, offset: number, length: number): number
	local a, b = 1, 0
	for i = offset, offset + length - 1 do
		a = (a + buffer.readu8(data, i)) % MODULUS
		b = (b + a) % MODULUS
	end
	return b * 65536 + a
end

-- xorshift128 seeded from the key and the per-model nonce.
local function keystream(nonceLow: number, nonceHigh: number): () -> number
	local keyHash = hashText(KEY)
	local a = bit32.bxor(keyHash, nonceLow)
	local b = bit32.bxor(hashText(KEY .. "b"), nonceHigh)
	local c = bit32.bxor(hashText(KEY .. "c"), bit32.lrotate(nonceLow, 13))
	local d = bit32.bxor(hashText(KEY .. "d"), bit32.lrotate(nonceHigh, 7))
	if a == 0 and b == 0 and c == 0 and d == 0 then
		d = 1
	end
	local function nextWord(): number
		local t = bit32.bxor(a, bit32.lshift(a, 11))
		a, b, c = b, c, d
		d = bit32.bxor(d, bit32.rshift(d, 19), t, bit32.rshift(t, 8))
		return d
	end
	for _ = 1, 16 do
		nextWord()
	end
	return nextWord
end

-- XORs `length` bytes at `offset` in place. The same call encrypts and decrypts.
local function crypt(data: buffer, offset: number, length: number, nonceLow: number, nonceHigh: number)
	local nextWord = keystream(nonceLow, nonceHigh)
	local words = length // 4
	for i = 0, words - 1 do
		local at = offset + i * 4
		buffer.writeu32(data, at, bit32.bxor(buffer.readu32(data, at), nextWord()))
	end
	local tail = length - words * 4
	if tail > 0 then
		local word = nextWord()
		for i = 0, tail - 1 do
			local at = offset + words * 4 + i
			buffer.writeu8(data, at, bit32.bxor(buffer.readu8(data, at), bit32.band(bit32.rshift(word, i * 8), 255)))
		end
	end
end

local random = Random.new()

local function randomWord(): number
	return random:NextInteger(0, 65535) * 65536 + random:NextInteger(0, 65535)
end

-- public -----------------------------------------------------------------

-- "Mesh" for one MeshPart, otherwise "Model", plus how many parts it holds.
function MeshCodec.Describe(instances: { Instance }): (string, number)
	local parts = 0
	for _, root in instances do
		if root:IsA("BasePart") then
			parts += 1
		end
		for _, descendant in root:GetDescendants() do
			if descendant:IsA("BasePart") then
				parts += 1
			end
		end
	end
	local single = #instances == 1 and instances[1]
	local kind = single and single:IsA("MeshPart") and #single:GetDescendants() == 0 and "Mesh" or "Model"
	return kind, parts
end

-- Returns the base64 payload and the size before compression.
function MeshCodec.Pack(instances: { Instance }): (string, number)
	assert(#instances > 0, "Nothing to pack")
	local plain = SerializationService:SerializeInstancesAsync(instances)
	local compressed = EncodingService:CompressBuffer(plain, COMPRESSION, COMPRESSION_LEVEL)
	local size = buffer.len(compressed)

	local out = buffer.create(HEADER_SIZE + size)
	local nonceLow, nonceHigh = randomWord(), randomWord()
	buffer.writestring(out, 0, MAGIC)
	buffer.writeu32(out, 4, nonceLow)
	buffer.writeu32(out, 8, nonceHigh)
	buffer.writeu32(out, 12, checksum(compressed, 0, size))
	buffer.copy(out, HEADER_SIZE, compressed)
	crypt(out, HEADER_SIZE, size, nonceLow, nonceHigh)

	return buffer.tostring(EncodingService:Base64Encode(out)), buffer.len(plain)
end

-- Returns fresh instances, or nil and a reason when the payload is damaged.
function MeshCodec.Unpack(payload: string): ({ Instance }?, string?)
	local ok, decoded = pcall(function()
		return EncodingService:Base64Decode(buffer.fromstring(payload))
	end)
	if not ok or buffer.len(decoded) <= HEADER_SIZE or buffer.readstring(decoded, 0, 4) ~= MAGIC then
		return nil, "Not an Aziez model"
	end

	local size = buffer.len(decoded) - HEADER_SIZE
	crypt(decoded, HEADER_SIZE, size, buffer.readu32(decoded, 4), buffer.readu32(decoded, 8))
	if checksum(decoded, HEADER_SIZE, size) ~= buffer.readu32(decoded, 12) then
		return nil, "Model data is corrupted"
	end

	local compressed = buffer.create(size)
	buffer.copy(compressed, 0, decoded, HEADER_SIZE, size)
	local done, result = pcall(function()
		local plain = EncodingService:DecompressBuffer(compressed, COMPRESSION)
		return SerializationService:DeserializeInstancesAsync(plain)
	end)
	if not done then
		return nil, tostring(result)
	end
	return result, nil
end

return MeshCodec
