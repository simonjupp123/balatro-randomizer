-- cards.lua: per-copy rolls (jokers, consumables, vouchers, tags, prices) and
-- per-run rank chips, and per-card enhancement and edition rolls.
--
-- Rolled values live on the card (card.ability / tag.ability), so they are saved with
-- the run, survive copying (Invisible Joker, Ankh) and never change once you own them.
-- The shared definitions in G.P_CENTERS are never modified: MultiplayerPvP hashes them
-- for matchmaking, and other copies must stay independent.

-- Vanilla check: SMODS stamps `original_mod` on every object a mod registers; vanilla
-- objects never get it, even after a mod take_ownership()s them (e.g. PvP's rebalances).
local function is_vanilla(proto)
	return proto ~= nil and proto.original_mod == nil
end

local function allowed(st, proto)
	return is_vanilla(proto) or st.s.modded
end

--- Areas where real, owned-or-buyable cards live (not collection views or PvP phantom rows).
function RND.tracked(area)
	return area ~= nil and (
		area == G.shop_jokers or area == G.shop_vouchers or area == G.shop_booster
		or area == G.pack_cards or area == G.jokers or area == G.consumeables
	)
end

local function category_for(center)
	if center.set == "Joker" then return "cat_jokers" end
	if center.consumeable then return "cat_consumables" end
	if center.set == "Voucher" then return "cat_vouchers" end
	if center.set == "Booster" then return "booster" end
	return nil
end

local function rule_for(center_key, path, field)
	local ov = RND.OVERRIDES[center_key]
	if ov and ov[path] then return ov[path] end
	if path == "extra" then return RND.PLAIN_EXTRA[center_key] or "num" end
	return RND.FIELD_RULES[field] or "num"
end

local function roll_values(card, st, n)
	local center = card.config.center
	local key = center.key
	local ab = card.ability
	local prefix = "card|" .. key .. "|" .. n .. "|"

	for _, f in ipairs(RND.TOP_FIELDS) do
		local v = ab[f]
		-- Cards that select an exact count (Death: min = max = 2) keep their selection size.
		local locked = (f == "max_highlighted" and ab.min_highlighted)
		if type(v) == "number" and not locked then
			ab[f] = RND.apply_rule(st, rule_for(key, f, f), v, prefix .. f)
		elseif f == "extra" and type(v) == "table" then
			for fk, fv in pairs(v) do
				if type(fv) == "number" then
					v[fk] = RND.apply_rule(st, rule_for(key, "extra." .. fk, fk), fv, prefix .. "extra." .. fk)
				end
			end
		end
	end

	local cfg = center.config or {}
	-- set_ability also copies raw config keys onto ability (e.g. ability.Xmult): keep them in step.
	if type(ab.Xmult) == "number" and cfg.Xmult then ab.Xmult = ab.x_mult end

	-- Fields that set_ability derived from the vanilla values.
	if type(ab.extra) == "table" then
		if ab.name == "Loyalty Card" and ab.extra.every then ab.loyalty_remaining = ab.extra.every end
		if ab.name == "Yorick" and ab.extra.discards then ab.yorick_discards = ab.extra.discards end
		if ab.name == "Misprint" and ab.extra.max and ab.extra.min and ab.extra.max < ab.extra.min then
			ab.extra.max = ab.extra.min
		end
	end
	-- Merchant/Tycoon vouchers display extra_disp; scale it with extra.
	if type(ab.extra_disp) == "number" and type(ab.extra) == "number" and type(cfg.extra) == "number" and cfg.extra > 0 then
		ab.extra_disp = RND.round_dp((cfg.extra_disp or ab.extra_disp) * ab.extra / cfg.extra, 2)
	end
	-- Planets: this copy's own level-up amounts, rolled from the vanilla hand definition
	-- (not the run's rolled value, so the two don't compound). Applied while the card is
	-- used or its tooltip is drawn; other level-ups (Space Joker, Black Hole) keep the run's.
	if center.set == "Planet" and type(cfg.hand_type) == "string" then
		local def = SMODS.PokerHands and SMODS.PokerHands[cfg.hand_type]
		local gh = G.GAME and G.GAME.hands and G.GAME.hands[cfg.hand_type]
		if gh then
			local p = { hand = cfg.hand_type }
			for _, f in ipairs({ "l_chips", "l_mult" }) do
				local base = (def and tonumber(def[f])) or RND.tonum(gh[f])
				if type(base) == "number" and base > 0 then p[f] = RND.apply_rule(st, "num", base, prefix .. f) end
			end
			ab.rnd_planet = p
		end
	end
	-- Vanilla points ability.consumeable at the shared center config: give this card its own copy.
	if center.consumeable then
		local t = {}
		for k, v in pairs(cfg) do t[k] = type(v) == "table" and copy_table(v) or v end
		for k in pairs(t) do
			local v = ab[k]
			if v ~= nil then t[k] = type(v) == "table" and copy_table(v) or v end
		end
		ab.consumeable = t
	end
end

--- Roll a card once. Safe to call repeatedly.
function RND.roll_card(card)
	if not (card and card.ability and card.config and card.config.center) then return end
	local center = card.config.center
	local r = card.ability.rnd
	if r and r.key == center.key then return end
	local st = RND.state()
	if not st then return end
	local cat = category_for(center)
	if not cat or not center.key then return end
	if not allowed(st, center) then return end

	card.ability.rnd = { key = center.key }
	local n = RND.next_index(st, center.key)

	-- A card already applied to the run (e.g. from a save made before this mod) keeps its
	-- values: changing h_size/d_size now would desync add/remove.
	if cat ~= "booster" and st.s[cat] and not card.added_to_deck then
		roll_values(card, st, n)
	end
	if st.s.cat_shop then
		card.ability.rnd.cost = RND.factor(st, "cost|" .. center.key .. "|" .. n, RND.bounds(st, "price"))
		card:set_cost()
	end
end

---------------------------------------------------------------------------
-- Planets: swap this copy's level-up amounts into the hand while it's used or shown
---------------------------------------------------------------------------
local function with_planet_values(card, fn, ...)
	local p = card and card.ability and card.ability.rnd_planet
	local gh = p and G.GAME and G.GAME.hands and G.GAME.hands[p.hand]
	if not gh then return fn(...) end
	local old_c, old_m = gh.l_chips, gh.l_mult
	if p.l_chips then gh.l_chips = RND.like(old_c, p.l_chips) end
	if p.l_mult then gh.l_mult = RND.like(old_m, p.l_mult) end
	local res = { pcall(fn, ...) }
	gh.l_chips, gh.l_mult = old_c, old_m
	if not res[1] then error(res[2], 0) end
	return unpack(res, 2, table.maxn(res))
end

local use_consumeable_ref = Card.use_consumeable
function Card:use_consumeable(area, copier)
	return with_planet_values(self, use_consumeable_ref, self, area, copier)
end

local ability_table_ref = Card.generate_UIBox_ability_table
function Card:generate_UIBox_ability_table(vars_only)
	return with_planet_values(self, ability_table_ref, self, vars_only)
end

---------------------------------------------------------------------------
-- Roll triggers
---------------------------------------------------------------------------
local create_card_ref = create_card
function create_card(_type, area, ...)
	local card = create_card_ref(_type, area, ...)
	if RND.tracked(area) then RND.roll_card(card) end
	return card
end

-- Shop vouchers/boosters are built with Card() directly, so also catch them on emplace.
local emplace_ref = CardArea.emplace
function CardArea:emplace(card, location, stay_flipped)
	if RND.tracked(self) then RND.roll_card(card) end
	return emplace_ref(self, card, location, stay_flipped)
end

-- Cards added straight to the run (Judgement, Riff-raff...) are added before they are emplaced.
local add_to_deck_ref = Card.add_to_deck
function Card:add_to_deck(from_debuff)
	if not from_debuff and not self.added_to_deck and (not self.area or RND.tracked(self.area)) then
		RND.roll_card(self)
	end
	return add_to_deck_ref(self, from_debuff)
end

---------------------------------------------------------------------------
-- Prices
---------------------------------------------------------------------------
local set_cost_ref = Card.set_cost
function Card:set_cost()
	local ret = set_cost_ref(self)
	local r = self.ability and self.ability.rnd
	if r and r.cost and (self.cost or 0) > 0 and not self.ability.rental then
		self.cost = math.max(1, RND.round_dp(self.cost * r.cost, 2))
		if self.set_sell_value then
			self:set_sell_value()
		else
			self.sell_cost = math.max(1, math.floor(self.cost / 2)) + (self.ability.extra_value or 0)
		end
		self.sell_cost_label = (self.facing == "back" and "?") or self.sell_cost
	end
	return ret
end

---------------------------------------------------------------------------
-- Enhancements (per card: rolled each time a card gains an enhancement)
---------------------------------------------------------------------------
local ENH_FIELDS = {
	{ "bonus", "num" }, { "mult", "num" }, { "h_mult", "num" }, { "h_chips", "num" },
	{ "x_mult", "xmult" }, { "h_x_mult", "xmult" },
	{ "h_dollars", "money" }, { "p_dollars", "money" },
}

local function apply_enhancement(card)
	local st = RND.state()
	if not (st and st.s.cat_playing_cards) then return end
	local center = card.config.center
	if not allowed(st, center) then return end
	local ab, cfg = card.ability, center.config or {}
	-- "The Nth Steel card made this run" gives both PvP players the same sequence of rolls.
	local id = "enh|" .. center.key .. "|" .. RND.next_index(st, "enh|" .. center.key)
	for _, fr in ipairs(ENH_FIELDS) do
		local f, rule = fr[1], fr[2]
		local base = f == "x_mult" and (cfg.Xmult or cfg.x_mult) or cfg[f]
		if type(base) == "number" and base > 0 then
			local v = RND.apply_rule(st, rule, base, id .. "|" .. f)
			if f == "bonus" then
				-- bonus is additive with perma bonuses; track our delta so set_ability can undo it.
				local delta = v - base
				ab.bonus = (ab.bonus or 0) + delta
				ab.rnd_bonus_delta = (ab.rnd_bonus_delta or 0) + delta
			else
				ab[f] = v
				if f == "x_mult" and cfg.Xmult then ab.Xmult = v end
			end
		end
	end
	if center.key == "m_glass" and type(cfg.extra) == "number" then
		ab.extra = RND.apply_rule(st, "odds", cfg.extra, id .. "|extra")
	end
end

local set_ability_ref = Card.set_ability
function Card:set_ability(center, initial, delay_sprites)
	-- Undo our bonus delta before vanilla subtracts the old enhancement's bonus.
	if self.ability and self.ability.rnd_bonus_delta then
		self.ability.bonus = (self.ability.bonus or 0) - self.ability.rnd_bonus_delta
		self.ability.rnd_bonus_delta = nil
	end
	local ret = set_ability_ref(self, center, initial, delay_sprites)
	local c = self.config and self.config.center
	if c and c.set == "Enhanced" then apply_enhancement(self) end
	return ret
end

---------------------------------------------------------------------------
-- Editions (per card: rolled each time a card gains an edition)
---------------------------------------------------------------------------
local EDITION_RULES = { chips = "num", mult = "num", x_mult = "xmult", x_chips = "xmult" }

local set_edition_ref = Card.set_edition
function Card:set_edition(edition, immediate, silent, delay)
	local ret = set_edition_ref(self, edition, immediate, silent, delay)
	local ed = self.edition
	if not (ed and ed.key) then return ret end
	-- copy_card passes the source card's edition table: keep its rolled values so
	-- copies (DNA, Cryptid, Invisible Joker...) match the original.
	if type(edition) == "table" and edition ~= ed and edition.key == ed.key and edition.rnd_n then
		for f in pairs(EDITION_RULES) do
			if type(edition[f]) == "number" and type(ed[f]) == "number" then ed[f] = edition[f] end
		end
		ed.rnd_n = edition.rnd_n
		return ret
	end
	local st = RND.state()
	local proto = st and G.P_CENTERS[ed.key]
	if st and st.s.cat_playing_cards and proto and allowed(st, proto) then
		local cfg = proto.config or {}
		local n = RND.next_index(st, "ed|" .. ed.key)
		for f, rule in pairs(EDITION_RULES) do
			local base = cfg[f]
			if type(base) == "number" and base > 0 and type(ed[f]) == "number" then
				ed[f] = RND.apply_rule(st, rule, base, "ed|" .. ed.key .. "|" .. n .. "|" .. f)
			end
		end
		ed.rnd_n = n
	end
	return ret
end

---------------------------------------------------------------------------
-- Rank chips (per run, per rank)
---------------------------------------------------------------------------
local set_base_ref = Card.set_base
function Card:set_base(card, initial, manual_sprites)
	local ret = set_base_ref(self, card, initial, manual_sprites)
	local st = RND.state()
	local b = self.base
	if st and st.s.cat_playing_cards and b and b.value and type(b.nominal) == "number" and b.nominal > 0 then
		-- Read the vanilla value from the rank definition, never from a cached field, so a
		-- rank change (Strength, etc.) can't pick up the previous rank's number.
		local rank = SMODS.Ranks and SMODS.Ranks[b.value]
		local orig = (rank and type(rank.nominal) == "number" and rank.nominal) or b.nominal
		b.rnd_orig = orig
		b.nominal = RND.apply_rule(st, "num", orig, "rank|" .. tostring(b.value))
	end
	return ret
end

-- Sorting uses nominal: keep vanilla order (Ace high, etc.) regardless of rolled chips.
local get_nominal_ref = Card.get_nominal
function Card:get_nominal(mod)
	local b = self.base
	if b and b.rnd_orig then
		local n = b.nominal
		b.nominal = b.rnd_orig
		local ok, ret = pcall(get_nominal_ref, self, mod)
		b.nominal = n
		if not ok then error(ret, 0) end
		return ret
	end
	return get_nominal_ref(self, mod)
end

---------------------------------------------------------------------------
-- Tags (per copy; blind-select tags keyed by ante + slot so both PvP players match)
---------------------------------------------------------------------------
local tag_init_ref = Tag.init
function Tag:init(_tag, for_collection, _blind_type)
	local ret = tag_init_ref(self, _tag, for_collection, _blind_type)
	if for_collection or not self.config or not self.ability then return ret end
	local st = RND.state()
	if not (st and st.s.cat_tags and allowed(st, G.P_TAGS[_tag])) then return ret end

	local id
	if _blind_type then
		id = "a" .. tostring(G.GAME.round_resets.ante) .. "|" .. tostring(_blind_type)
	else
		id = "n" .. RND.next_index(st, "tag|" .. tostring(_tag))
	end
	local rolled
	for k, v in pairs(self.config) do
		local rule = RND.TAG_RULES[k]
		if rule and type(v) == "number" then
			rolled = rolled or {}
			rolled[k] = RND.apply_rule(st, rule, v, "tag|" .. tostring(_tag) .. "|" .. id .. "|" .. k)
			self.config[k] = rolled[k]
		end
	end
	self.ability.rnd_config = rolled
	return ret
end

-- Tag:save keeps ability but not config, so restore rolled config on load.
local tag_load_ref = Tag.load
function Tag:load(tag_savetable)
	local ret = tag_load_ref(self, tag_savetable)
	if self.ability and self.ability.rnd_config and self.config then
		for k, v in pairs(self.ability.rnd_config) do self.config[k] = v end
	end
	return ret
end
