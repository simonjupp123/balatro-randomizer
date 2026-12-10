-- ui.lua: Mods-menu config. Three tabs: General (toggles + settings code), Bounds, Categories.

RND.ui = { code = "", short = "", status = "" }

local function refresh_code()
	RND.ui.code = RND.encode(RND.config)
	RND.ui.short = RND.short_id(RND.ui.code)
end

G.FUNCS.rnd_refresh_code = function(e) refresh_code() end

---------------------------------------------------------------------------
-- Range preview: example stats under the current (unsaved) slider values.
-- Uses the same value functions as real rolls, so it can't drift from the game.
---------------------------------------------------------------------------
local Z90 = 1.645 -- 90% of a bell curve lies within +/-1.645 standard deviations

local function fmt_num(v) return (v == math.floor(v)) and tostring(v) or string.format("%.2f", v) end
local function fmt_x(v) return "X" .. string.format("%.2f", v) end
local function fmt_money(v) return "$" .. fmt_num(v) end

RND.PREVIEW = {
	{ label = "Steel card", base = 1.5, kind = "val", fmt = fmt_x, fn = function(b, f) return RND.rule_value("xmult", b, f) end },
	{ label = "Joker +Mult", base = 4, kind = "val", fmt = fmt_num, fn = function(b, f) return RND.rule_value("num", b, f) end },
	{ label = "Flush chips", base = 35, kind = "val", fmt = fmt_num, fn = function(b, f) return RND.rule_value("num", b, f) end },
	{ label = "Starting money", base = 4, kind = "val", fmt = fmt_money, fn = function(b, f) return RND.money_value(b, f, 0.1) end },
	{ label = "Ante 1 blind", base = 300, kind = "blind", fmt = fmt_num, fn = function(b, f) return RND.blind_value(b, f) end },
	{ label = "Hands / round", base = 4, kind = "res", fmt = fmt_num, fn = function(b, f) return RND.resource_value(b, f, 1, 10) end },
	{ label = "Hand size", base = 8, kind = "res_tight", fmt = fmt_num, fn = function(b, f) return RND.resource_value(b, f, 5, 15) end },
	{ label = "Reroll", base = 5, kind = "price", fmt = fmt_money, fn = function(b, f) return RND.reroll_value(b, f) end },
}

function RND.preview_row(row, cfg)
	local st = { s = cfg }
	local lo, hi
	if row.kind == "res_tight" then lo, hi = RND.resource_bounds(st, true)
	elseif row.kind == "res" then lo, hi = RND.resource_bounds(st, false)
	else lo, hi = RND.bounds(st, row.kind) end
	local b = row.base
	return {
		vanilla = row.fmt(b),
		typical = row.fmt(row.fn(b, RND.z_factor(st, -Z90, lo, hi))) .. " - " .. row.fmt(row.fn(b, RND.z_factor(st, Z90, lo, hi))),
		possible = row.fmt(row.fn(b, lo)) .. " - " .. row.fmt(row.fn(b, hi)),
	}
end

RND.ui.preview = {}
for i in ipairs(RND.PREVIEW) do RND.ui.preview[i] = { vanilla = "", typical = "", possible = "" } end

local function refresh_preview()
	local cfg = {}
	for k, v in pairs(RND.config) do cfg[k] = v end
	RND.sanitize(cfg)
	for i, row in ipairs(RND.PREVIEW) do
		local r = RND.preview_row(row, cfg)
		local t = RND.ui.preview[i]
		t.vanilla, t.typical, t.possible = r.vanilla, r.typical, r.possible
	end
end
G.FUNCS.rnd_refresh_preview = function(e) refresh_preview() end
G.FUNCS.rnd_noop = function() end

local function reopen()
	local open = G.FUNCS["openModUI_" .. RND.mod.id]
	if open then pcall(open, {}) end
end

local function apply_cfg(cfg)
	for k, v in pairs(cfg) do RND.config[k] = v end
	RND.sanitize(RND.config)
	SMODS.save_mod_config(RND.mod)
	refresh_code()
end

G.FUNCS.rnd_copy_code = function(e)
	refresh_code()
	if love and love.system and love.system.setClipboardText then
		love.system.setClipboardText(RND.ui.code)
		RND.ui.status = "Copied " .. RND.ui.short
	end
end

G.FUNCS.rnd_paste_code = function(e)
	local txt = love and love.system and love.system.getClipboardText and love.system.getClipboardText()
	local cfg, err = RND.decode(txt)
	if not cfg then
		RND.ui.status = "Clipboard: " .. tostring(err)
		return
	end
	apply_cfg(cfg)
	RND.ui.status = "Applied " .. RND.ui.short
	reopen()
end

G.FUNCS.rnd_reset_defaults = function(e)
	apply_cfg(RND.DEFAULTS)
	RND.ui.status = "Defaults restored"
	reopen()
end

---------------------------------------------------------------------------
-- Building blocks
---------------------------------------------------------------------------
local TEXT = function(str, scale, colour)
	return { n = G.UIT.T, config = { text = str, scale = scale or 0.35, colour = colour or G.C.UI.TEXT_LIGHT } }
end

local ROW = function(nodes, extra)
	local cfg = { align = "cm", padding = 0.05 }
	for k, v in pairs(extra or {}) do cfg[k] = v end
	return { n = G.UIT.R, config = cfg, nodes = nodes }
end

local function toggle(label, key)
	return create_toggle({ label = label, ref_table = RND.config, ref_value = key, label_scale = 0.35, w = 0 })
end

local SLIDER_TIPS = {
	val_min = { "Lowest multiplier for most rolls: jokers,", "consumables, enhancements, editions,", "hand levels and money." },
	val_max = { "Highest multiplier for most rolls: jokers,", "consumables, enhancements, editions,", "hand levels and money.", "X mult only scales the part above X1." },
	spread = { "How often rolls land far from vanilla.", "Never changes the min/max limits.", "Capped to fit them: widen Value min/max", "to use the full width." },
	blind_min = { "Smallest score requirement multiplier.", "One roll per ante." },
	blind_max = { "Largest score requirement multiplier.", "One roll per ante." },
	res_min = { "Hands and discards (each round), hand size,", "slots and deck bonuses. Always whole", "numbers; hands >= 1, hand size 5-15." },
	res_max = { "Hands and discards (each round), hand size,", "slots and deck bonuses. Always whole", "numbers; hands >= 1, hand size 5-15." },
}

local function slider(s)
	local node = create_slider({
		label = s.label, label_scale = 0.32, text_scale = 0.3,
		ref_table = RND.config, ref_value = s.key,
		min = s.min, max = s.max, decimal_places = s.dp,
		w = 3.2, h = 0.35, callback = "rnd_noop",
	})
	-- Hovering the label shows the tip (the slider bar itself keeps its drag behaviour).
	return { n = G.UIT.C, config = { align = "cm", hover = true, tooltip = { title = s.label, text = SLIDER_TIPS[s.key] or {} } }, nodes = { node } }
end

local function preview_table()
	local function cell(txt_or_ref, w, colour, scale)
		local t = type(txt_or_ref) == "table"
			and { n = G.UIT.T, config = { ref_table = txt_or_ref[1], ref_value = txt_or_ref[2], scale = scale or 0.28, colour = colour } }
			or { n = G.UIT.T, config = { text = txt_or_ref, scale = scale or 0.28, colour = colour } }
		return { n = G.UIT.C, config = { align = "cm", minw = w }, nodes = { t } }
	end
	local W = { 2.0, 1.1, 2.4, 2.4 }
	local rows = {
		{ n = G.UIT.R, config = { align = "cm" }, nodes = {
			cell("Example", W[1], G.C.UI.TEXT_INACTIVE), cell("Vanilla", W[2], G.C.UI.TEXT_INACTIVE),
			cell("Typical (90%)", W[3], G.C.UI.TEXT_INACTIVE), cell("Possible", W[4], G.C.UI.TEXT_INACTIVE),
		} },
	}
	for i, row in ipairs(RND.PREVIEW) do
		local t = RND.ui.preview[i]
		rows[#rows + 1] = { n = G.UIT.R, config = { align = "cm" }, nodes = {
			cell(row.label, W[1], G.C.UI.TEXT_LIGHT),
			cell({ t, "vanilla" }, W[2], G.C.UI.TEXT_LIGHT),
			cell({ t, "typical" }, W[3], G.C.GREEN),
			cell({ t, "possible" }, W[4], G.C.GOLD),
		} }
	end
	return { n = G.UIT.R, config = { align = "cm", padding = 0.05, r = 0.1, colour = G.C.L_BLACK, func = "rnd_refresh_preview" }, nodes = {
		{ n = G.UIT.C, config = { align = "cm" }, nodes = rows },
	} }
end

local function button(label, func)
	return UIBox_button({ label = { label }, button = func, minw = 2.4, minh = 0.55, scale = 0.35, colour = G.C.PURPLE })
end

local function root(nodes)
	return {
		n = G.UIT.ROOT,
		config = { align = "tm", padding = 0.15, r = 0.1, colour = G.C.BLACK, minw = 9, minh = 6 },
		nodes = nodes,
	}
end

local function code_rows()
	return {
		ROW({
			TEXT("Settings ID: ", 0.4),
			{ n = G.UIT.T, config = { ref_table = RND.ui, ref_value = "short", scale = 0.45, colour = G.C.GOLD } },
		}, { func = "rnd_refresh_code" }),
		ROW({ { n = G.UIT.T, config = { ref_table = RND.ui, ref_value = "code", scale = 0.3, colour = G.C.UI.TEXT_INACTIVE } } }),
		ROW({ { n = G.UIT.T, config = { ref_table = RND.ui, ref_value = "status", scale = 0.3, colour = G.C.GREEN } } }),
	}
end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------
RND.mod.config_tab = function()
	refresh_code()
	RND.ui.status = ""
	local nodes = {
		ROW({ TEXT("Settings are locked in when a run starts.", 0.32, G.C.UI.TEXT_INACTIVE) }),
		ROW({ toggle("Randomizer enabled", "enabled") }),
		ROW({ toggle("Sync rolls with seed (PvP)", "synced") }),
		ROW({ toggle("Also randomize modded content", "modded") }),
	}
	for _, r in ipairs(code_rows()) do nodes[#nodes + 1] = r end
	nodes[#nodes + 1] = ROW({
		button("Copy code", "rnd_copy_code"),
		button("Paste code", "rnd_paste_code"),
		button("Defaults", "rnd_reset_defaults"),
	}, { padding = 0.1 })
	nodes[#nodes + 1] = ROW({ TEXT("PvP: both players need the same Settings ID.", 0.3, G.C.UI.TEXT_INACTIVE) })
	return root(nodes)
end

RND.mod.extra_tabs = function()
	return {
		{
			label = "Bounds",
			tab_definition_function = function()
				refresh_code()
				refresh_preview()
				local left, right = {}, {}
				for i, s in ipairs(RND.SLIDERS) do
					local col = (i <= 4) and left or right
					col[#col + 1] = ROW({ slider(s) })
				end
				return root({
					ROW({ TEXT("Rolls follow a bell curve centred on vanilla. Hover a slider name for details.", 0.3, G.C.UI.TEXT_INACTIVE) }),
					ROW({
						{ n = G.UIT.C, config = { align = "tm", padding = 0.05 }, nodes = left },
						{ n = G.UIT.C, config = { align = "tm", padding = 0.05 }, nodes = right },
					}),
					preview_table(),
					code_rows()[1],
				})
			end,
		},
		{
			label = "Categories",
			tab_definition_function = function()
				refresh_code()
				local left = {
					ROW({ toggle("Poker hand chips & mult", "cat_hands") }),
					ROW({ toggle("Hands / discards / slots", "cat_resources") }),
					ROW({ toggle("Money & blind rewards", "cat_economy") }),
					ROW({ toggle("Blind sizes", "cat_blinds") }),
					ROW({ toggle("Shop prices & slots", "cat_shop") }),
				}
				local right = {
					ROW({ toggle("Ranks / enhancements / editions", "cat_playing_cards") }),
					ROW({ toggle("Jokers", "cat_jokers") }),
					ROW({ toggle("Tarot / Planet / Spectral", "cat_consumables") }),
					ROW({ toggle("Vouchers", "cat_vouchers") }),
					ROW({ toggle("Tags", "cat_tags") }),
				}
				return root({
					ROW({
						{ n = G.UIT.C, config = { align = "tr", padding = 0.05 }, nodes = left },
						{ n = G.UIT.C, config = { align = "tr", padding = 0.05 }, nodes = right },
					}),
					code_rows()[1],
				})
			end,
		},
	}
end
