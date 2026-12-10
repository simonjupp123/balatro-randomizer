-- ui.lua: Mods-menu config. Three tabs: General (toggles + settings code), Bounds, Categories.

RND.ui = { code = "", short = "", status = "" }

local function refresh_code()
	RND.ui.code = RND.encode(RND.config)
	RND.ui.short = RND.short_id(RND.ui.code)
end

G.FUNCS.rnd_refresh_code = function(e) refresh_code() end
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

local function slider(s)
	return create_slider({
		label = s.label, label_scale = 0.32, text_scale = 0.3,
		ref_table = RND.config, ref_value = s.key,
		min = s.min, max = s.max, decimal_places = s.dp,
		w = 3.2, h = 0.35, callback = "rnd_noop",
	})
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
				local left, right = {}, {}
				for i, s in ipairs(RND.SLIDERS) do
					local col = (i <= 4) and left or right
					col[#col + 1] = ROW({ slider(s) })
				end
				return root({
					ROW({ TEXT("Rolls follow a bell curve centred on vanilla (1x).", 0.32, G.C.UI.TEXT_INACTIVE) }),
					ROW({
						{ n = G.UIT.C, config = { align = "tm", padding = 0.05 }, nodes = left },
						{ n = G.UIT.C, config = { align = "tm", padding = 0.05 }, nodes = right },
					}),
					ROW({ TEXT("Safety limits always apply: whole-number hands/discards,", 0.28, G.C.UI.TEXT_INACTIVE) }),
					ROW({ TEXT("hand size >= 5, hands >= 1, X mult never below 1.", 0.28, G.C.UI.TEXT_INACTIVE) }),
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
