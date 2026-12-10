-- core.lua: settings, settings code, per-run snapshot, bell-curve RNG, rounding helpers.

RND.config = RND.mod.config

-- Order matters: it defines the bit layout of the settings code. Append only.
RND.BOOL_KEYS = {
	"enabled", "synced", "modded",
	"cat_hands", "cat_resources", "cat_economy", "cat_blinds", "cat_shop",
	"cat_playing_cards", "cat_jokers", "cat_consumables", "cat_vouchers", "cat_tags",
}

-- Order matters: it defines the slider layout of the settings code. Append only.
RND.SLIDERS = {
	{ key = "val_min", min = 0.05, max = 1, dp = 2, label = "Value min (x)" },
	{ key = "val_max", min = 1, max = 50, dp = 1, label = "Value max (x)" },
	{ key = "spread", min = 0.1, max = 1.5, dp = 2, label = "Curve width" },
	{ key = "blind_min", min = 0.1, max = 1, dp = 2, label = "Blind size min (x)" },
	{ key = "blind_max", min = 1, max = 10, dp = 1, label = "Blind size max (x)" },
	{ key = "res_min", min = 0.25, max = 1, dp = 2, label = "Hands/discards/slots min (x)" },
	{ key = "res_max", min = 1, max = 4, dp = 2, label = "Hands/discards/slots max (x)" },
}

RND.DEFAULTS = {
	enabled = true, synced = true, modded = false,
	cat_hands = true, cat_resources = true, cat_economy = true, cat_blinds = true, cat_shop = true,
	cat_playing_cards = true, cat_jokers = true, cat_consumables = true, cat_vouchers = true, cat_tags = true,
	val_min = 0.2, val_max = 20, spread = 0.6,
	blind_min = 0.5, blind_max = 2,
	res_min = 0.5, res_max = 2,
}

---------------------------------------------------------------------------
-- Small math helpers
---------------------------------------------------------------------------
function RND.clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

function RND.round(v) return math.floor(v + 0.5) end

function RND.round_dp(v, dp)
	local m = 10 ^ (dp or 2)
	return math.floor(v * m + 0.5) / m
end

-- Talisman/Amulet may store some values as big-number tables.
function RND.tonum(v)
	if type(v) == "table" and to_number then return to_number(v) end
	return v
end

function RND.like(orig, v)
	if type(orig) == "table" and to_big then return to_big(v) end
	return v
end

---------------------------------------------------------------------------
-- Settings sanitizing + settings code
---------------------------------------------------------------------------
function RND.sanitize(cfg)
	for k, v in pairs(RND.DEFAULTS) do
		if cfg[k] == nil or type(cfg[k]) ~= type(v) then cfg[k] = v end
	end
	for _, s in ipairs(RND.SLIDERS) do
		cfg[s.key] = RND.clamp(cfg[s.key], s.min, s.max)
	end
	return cfg
end
RND.sanitize(RND.config)

local B36 = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
local function to_b36(n)
	n = math.floor(n)
	if n == 0 then return "0" end
	local s = ""
	while n > 0 do
		local d = n % 36
		s = B36:sub(d + 1, d + 1) .. s
		n = math.floor(n / 36)
	end
	return s
end

--- Full, pasteable code. Encodes every setting.
function RND.encode(cfg)
	local mask = 0
	for i, k in ipairs(RND.BOOL_KEYS) do
		if cfg[k] then mask = mask + 2 ^ (i - 1) end
	end
	local parts = { "R1", to_b36(mask) }
	for _, s in ipairs(RND.SLIDERS) do
		parts[#parts + 1] = to_b36(RND.round(cfg[s.key] * 100))
	end
	return table.concat(parts, "-")
end

--- Short ID for players to compare at a glance.
function RND.short_id(code)
	return string.format("RND-%06X", math.floor(pseudohash(code) * 0xFFFFFF))
end

function RND.decode(str)
	if type(str) ~= "string" then return nil, "no text" end
	str = str:upper():gsub("%s", "")
	local parts = {}
	for p in str:gmatch("[^%-]+") do parts[#parts + 1] = p end
	if parts[1] ~= "R1" or #parts ~= 2 + #RND.SLIDERS then return nil, "not a Randomizer code" end
	local mask = tonumber(parts[2], 36)
	if not mask then return nil, "bad code" end
	local cfg = {}
	for i, k in ipairs(RND.BOOL_KEYS) do
		cfg[k] = math.floor(mask / 2 ^ (i - 1)) % 2 == 1
	end
	for i, s in ipairs(RND.SLIDERS) do
		local n = tonumber(parts[2 + i], 36)
		if not n then return nil, "bad code" end
		local v = n / 100
		if v < s.min - 1e-9 or v > s.max + 1e-9 then return nil, "value out of range" end
		cfg[s.key] = v
	end
	return cfg
end

---------------------------------------------------------------------------
-- Per-run snapshot. Settings are copied into G.GAME when a run starts, so
-- they are saved with the run and changing the menu mid-run does nothing.
---------------------------------------------------------------------------
function RND.state()
	if not (G and G.GAME and G.STAGES and G.STAGE == G.STAGES.RUN) then return nil end
	local game = G.GAME
	if not game.rnd then
		-- Wait until the run seed exists (set part-way through Game:start_run).
		if not (game.pseudorandom and game.pseudorandom.hashed_seed) then return nil end
		local s = {}
		for k, v in pairs(RND.sanitize(RND.config)) do s[k] = v end
		local code = RND.encode(s)
		game.rnd = {
			v = 1,
			s = s,
			code = code,
			id = RND.short_id(code),
			seen = {},
			-- Synced: rolls depend only on seed + settings. Unsynced: add a private nonce.
			salt = s.synced and "S" or ("U" .. tostring(os.time()) .. tostring(math.random())),
		}
	end
	if not game.rnd.s.enabled then return nil end
	return game.rnd
end

--- Next per-copy index for a key (Drunkard #1, Drunkard #2, ...).
function RND.next_index(st, key)
	st.seen[key] = (st.seen[key] or 0) + 1
	return st.seen[key]
end

---------------------------------------------------------------------------
-- Bell-curve RNG
---------------------------------------------------------------------------
local function uniforms(st, key)
	local seed = G.GAME.pseudorandom and G.GAME.pseudorandom.seed or ""
	math.randomseed(pseudohash(key .. "|" .. tostring(seed) .. "|" .. st.code .. "|" .. st.salt))
	return math.random(), math.random()
end

--- Curve width for a pair of bounds: the "Curve width" setting, but never wider than
--- half the log-distance to the nearer bound. That keeps ~95% of rolls inside the bounds
--- instead of piling up on them (narrow ranges like 0.5x-2x would otherwise clamp ~40%).
function RND.sigma(st, lo, hi)
	local dl, dh = -math.log(lo), math.log(hi)
	local edge
	if dl > 0 and dh > 0 then edge = math.min(dl, dh) else edge = math.max(dl, dh, 0) end
	return math.min(st.s.spread, edge / 2)
end

--- Factor at a given point z of the bell curve (z = 0 is vanilla; +/-1.645 brackets 90%).
function RND.z_factor(st, z, lo, hi)
	return RND.clamp(math.exp(z * RND.sigma(st, lo, hi)), lo, hi)
end

--- Log-normal factor centred on 1x, clamped to [lo, hi].
function RND.factor(st, key, lo, hi)
	local u1, u2 = uniforms(st, key)
	if u1 < 1e-12 then u1 = 1e-12 end
	local z = math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2)
	return RND.z_factor(st, z, lo, hi)
end

function RND.bounds(st, kind)
	local s = st.s
	if kind == "res" then return s.res_min, s.res_max end
	if kind == "blind" then return s.blind_min, s.blind_max end
	if kind == "price" then return math.max(s.val_min, 0.25), math.min(s.val_max, 4) end
	return s.val_min, s.val_max
end
