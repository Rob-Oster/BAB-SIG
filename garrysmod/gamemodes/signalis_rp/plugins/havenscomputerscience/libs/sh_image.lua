--[[
	Drei-Sterne Image (.dsi) — compact indexed bitmaps for Bildstempel (Paint).

	Design (why not raw RGB?):
	  256×256×3 RGB = 192 KB per file — heavy for Helix item/FS JSON and net.WriteTable.
	  16-colour indexed (1 byte/pixel) = 64 KB raw, typically 4–20 KB after util.Compress.
	  Palette keeps the CRT / Nation terminal look and stays shadow-friendly.

	Load path: server stores compressed blob on the machine volume. Client receives
	the decompressable payload once, then reveals rows top→bottom (old-school load).
	Optional row-band chunking is available for very large transfers.
]]

ix.cs = ix.cs or {}
ix.cs.image = ix.cs.image or {}

ix.cs.image.MAX_SIZE = 256
ix.cs.image.PALETTE_SIZE = 16
ix.cs.image.MAX_BLOB = 48000 -- base64 compressed ceiling (same order as PRISM EXEs)
-- Index 0 is always transparent when blit/CRT-drawing (RGB in slot 0 is ignored).
ix.cs.image.TRANSPARENT_INDEX = 0

-- Default Nation CRT palette (dark → phosphor accents).
-- Slot 0 is the transparent key; RGB here is only for Paint's swatch UI.
ix.cs.image.DEFAULT_PALETTE = {
	{0, 0, 0}, {20, 24, 18}, {40, 48, 32}, {70, 90, 50},
	{110, 140, 70}, {160, 190, 90}, {200, 220, 140}, {230, 240, 200},
	{80, 40, 30}, {140, 60, 40}, {50, 70, 90}, {90, 120, 150},
	{180, 160, 60}, {120, 50, 80}, {60, 60, 60}, {255, 255, 255}
}

function ix.cs.image.IsTransparent(idx)
	return math.floor(tonumber(idx) or -1) == (ix.cs.image.TRANSPARENT_INDEX or 0)
end

--- Checkerboard cell for transparent preview (Paint / editors). Client-only.
function ix.cs.image.DrawTransparentSwatch(x, y, w, h, cell)
	if (SERVER) then
		return
	end

	cell = math.max(2, math.floor(tonumber(cell) or 4))
	surface.SetDrawColor(48, 48, 48)
	surface.DrawRect(x, y, w, h)

	surface.SetDrawColor(72, 72, 72)

	for row = 0, math.ceil(h / cell) - 1 do
		for col = 0, math.ceil(w / cell) - 1 do
			if ((row + col) % 2 == 0) then
				surface.DrawRect(x + col * cell, y + row * cell, cell, cell)
			end
		end
	end
end

function ix.cs.image.ClampSize(w, h)
	w = math.Clamp(math.floor(tonumber(w) or 64), 1, ix.cs.image.MAX_SIZE)
	h = math.Clamp(math.floor(tonumber(h) or 64), 1, ix.cs.image.MAX_SIZE)

	return w, h
end

function ix.cs.image.Encode(pixels, w, h, palette)
	w, h = ix.cs.image.ClampSize(w, h)
	palette = palette or ix.cs.image.DEFAULT_PALETTE

	if (!istable(pixels) or #pixels < w * h) then
		return nil, "Incomplete pixel buffer."
	end

	local packed = {}

	for i = 1, w * h do
		packed[i] = string.char(math.Clamp(math.floor(tonumber(pixels[i]) or 0), 0, 15))
	end

	local payload = {
		v = 1,
		w = w,
		h = h,
		mode = "idx16",
		palette = palette,
		-- Base64 so TableToJSON never mangles binary pixel bytes.
		pixels = util.Base64Encode(table.concat(packed))
	}

	local json = util.TableToJSON(payload)

	if (!json) then
		return nil, "Encode failed."
	end

	local compressed = util.Compress(json)

	if (!compressed) then
		return nil, "Compress failed."
	end

	local blob = util.Base64Encode(compressed)

	if (#blob > ix.cs.image.MAX_BLOB) then
		return nil, "Image too large after compress."
	end

	return blob, #blob
end

function ix.cs.image.Decode(blob)
	if (!isstring(blob) or blob == "") then
		return nil, "Empty image."
	end

	if (#blob > ix.cs.image.MAX_BLOB + 1024) then
		return nil, "Image blob oversized."
	end

	local compressed = util.Base64Decode(blob)

	if (!compressed) then
		return nil, "Corrupt image (decode)."
	end

	local json = util.Decompress(compressed)

	if (!json) then
		return nil, "Corrupt image (decompress)."
	end

	local payload = util.JSONToTable(json)

	if (!istable(payload) or payload.v != 1 or payload.mode != "idx16") then
		return nil, "Unsupported image format."
	end

	local w, h = ix.cs.image.ClampSize(payload.w, payload.h)
	local raw = isstring(payload.pixels) and util.Base64Decode(payload.pixels) or nil

	if (!isstring(raw) or #raw < w * h) then
		return nil, "Incomplete pixel data."
	end

	local pixels = {}

	for i = 1, w * h do
		pixels[i] = string.byte(raw, i) or 0
	end

	return {
		w = w,
		h = h,
		mode = "idx16",
		palette = istable(payload.palette) and payload.palette or ix.cs.image.DEFAULT_PALETTE,
		pixels = pixels
	}
end

function ix.cs.image.Blank(w, h, fill)
	w, h = ix.cs.image.ClampSize(w, h)
	fill = math.Clamp(math.floor(tonumber(fill) or 0), 0, 15)
	local pixels = {}

	for i = 1, w * h do
		pixels[i] = fill
	end

	return pixels, w, h
end

--- Split decoded pixels into horizontal bands for CRT-style progressive reveal.
function ix.cs.image.BandRows(decoded, rowsPerBand)
	rowsPerBand = math.Clamp(math.floor(tonumber(rowsPerBand) or 8), 1, 64)

	if (!istable(decoded)) then
		return {}
	end

	local bands = {}
	local w, h = decoded.w, decoded.h

	for y0 = 0, h - 1, rowsPerBand do
		local rows = math.min(rowsPerBand, h - y0)
		local slice = {}

		for row = 0, rows - 1 do
			local base = (y0 + row) * w

			for x = 1, w do
				slice[#slice + 1] = decoded.pixels[base + x] or 0
			end
		end

		bands[#bands + 1] = {
			y = y0,
			rows = rows,
			pixels = slice
		}
	end

	return bands
end
