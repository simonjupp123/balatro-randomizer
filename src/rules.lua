-- rules.lua: how each kind of number is randomized, and which vanilla fields are which kind.
--
-- Rule kinds:
--   num     default. Integer base stays an integer (>=1); fractional base keeps 2-3 decimals.
--   money   2 decimals, >= $0.10
--   int     whole number >= 1 (counters, thresholds)
--   countN  whole number in [1, N] (cards created, cards selected, ...)
--   res     +hands / +discards / +hand size: whole number in [1, base + 4]
--   odds    "1 in X": whole number >= 2
--   retrig  retriggers: whole number in [1, 3]
--   xmult   X multipliers: only the bonus part above 1 is scaled, so X never drops to/below 1
--   pct     discount percent: whole number in [5, 90]
--   cap5    interest cap: multiple of 5 in [10, 200]
--   rate    shop/edition rate multipliers: >= 0.1
--   skip    left at vanilla
-- Zero and negative values are always left at vanilla (accumulators that start at 0, penalties).

-- Generic rules by field name (used inside card.ability and card.ability.extra).
RND.FIELD_RULES = {
	mult = "num", chips = "num", t_mult = "num", t_chips = "num", s_mult = "num",
	chip_mod = "num", mult_mod = "num", hand_add = "num", discard_sub = "num", max = "num",
	x_mult = "xmult", Xmult = "xmult", xmult = "xmult", x_chips = "xmult",
	h_size = "res", d_size = "res", h_plays = "res",
	odds = "odds",
	dollars = "money", increase = "money",
	every = "int", discards = "int", h_mod = "int",
	faces = "count5", size = "count5",
	destroy = "count8", planets = "count4", tarots = "count4", max_highlighted = "count5",
	min = "skip", d_remaining = "skip", min_highlighted = "skip", extra_disp = "skip",
}

-- Top-level ability fields that may be randomized on jokers / consumables / vouchers.
RND.TOP_FIELDS = {
	"mult", "t_mult", "t_chips", "x_mult", "h_size", "d_size", "extra",
	"max_highlighted", "planets", "tarots",
}

-- Meaning of a plain-number `extra` for vanilla centers (default "num").
RND.PLAIN_EXTRA = {
	-- retriggers
	j_mime = "retrig", j_dusk = "retrig", j_hack = "retrig", j_sock_and_buskin = "retrig", j_hanging_chad = "retrig",
	-- probabilities
	j_8_ball = "odds", j_business = "odds", j_space = "odds", j_hallucination = "odds", c_wheel_of_fortune = "odds",
	-- X multipliers
	j_blackboard = "xmult", j_baron = "xmult", j_photograph = "xmult", j_baseball = "xmult", j_ancient = "xmult",
	j_acrobat = "xmult", j_flower_pot = "xmult", j_idol = "xmult", j_seeing_double = "xmult",
	j_drivers_license = "xmult", j_triboulet = "xmult", v_observatory = "xmult",
	-- money
	j_delayed_grat = "money", j_egg = "money", j_gift = "money", j_golden = "money", j_mail = "money",
	j_ticket = "money", j_rough_gem = "money", j_satellite = "money", j_cloud_9 = "money", j_trading = "money",
	j_matador = "money", j_to_the_moon = "money", j_vagabond = "money",
	c_hermit = "money", c_temperance = "money", v_directors_cut = "money", v_retcon = "money",
	-- resources (+hands / +discards / +hand size)
	j_burglar = "res",
	v_grabber = "res", v_nacho_tong = "res", v_wasteful = "res", v_recyclomancy = "res",
	v_paint_brush = "res", v_palette = "res",
	-- counts
	j_selzer = "int", j_invisible = "int", j_marble = "count3", j_chaos = "count3", j_riff_raff = "count3",
	c_familiar = "count6", c_grim = "count6", c_incantation = "count8", c_cryptid = "count5",
	-- vouchers
	v_clearance_sale = "pct", v_liquidation = "pct",
	v_hone = "rate", v_glow_up = "rate", v_magic_trick = "rate", v_illusion = "rate",
	v_tarot_merchant = "rate", v_tarot_tycoon = "rate", v_planet_merchant = "rate", v_planet_tycoon = "rate",
	v_reroll_surplus = "count4", v_reroll_glut = "count4",
	v_seed_money = "cap5", v_money_tree = "cap5",
	-- unused / unsafe to change
	c_ankh = "skip", c_hex = "skip",
	v_crystal_ball = "skip", v_telescope = "skip", v_antimatter = "skip", v_blank = "skip",
	v_hieroglyph = "skip", v_petroglyph = "skip",
}

-- Per-center field overrides, keyed "field" or "extra.field".
RND.OVERRIDES = {
	-- Stuntman's h_size is a penalty stored as a positive number.
	j_stuntman = { ["extra.h_size"] = "skip" },
}

-- Tag config fields.
RND.TAG_RULES = {
	dollars = "money", dollars_per_hand = "money", dollars_per_discard = "money",
	skip_bonus = "money", max = "money",
	h_size = "res", spawn_jokers = "count3", levels = "count6",
}

---------------------------------------------------------------------------
-- Apply one rule to one number.
---------------------------------------------------------------------------
function RND.apply_rule(st, rule, base, key)
	if type(base) ~= "number" or base ~= base or not rule or rule == "skip" then return base end
	if base <= 0 then return base end
	return RND.rule_value(rule, base, RND.factor(st, key, RND.bounds(st, "val")))
end

--- A rule's result for a given factor f (also used by the settings preview).
--- Every rule is non-decreasing in f, so the bounds' endpoints give the min and max.
function RND.rule_value(rule, base, f)
	if type(base) ~= "number" or base ~= base or not rule or rule == "skip" then return base end
	if base <= 0 then return base end
	local round, clamp = RND.round, RND.clamp

	if rule == "xmult" then
		if base <= 1 then return base end
		return RND.round_dp(1 + (base - 1) * f, 2)
	elseif rule == "money" then
		return math.max(0.1, RND.round_dp(base * f, 2))
	elseif rule == "int" then
		return math.max(1, round(base * f))
	elseif rule == "res" then
		return clamp(round(base * f), 1, round(base) + 4)
	elseif rule == "odds" then
		return math.max(2, round(base * f))
	elseif rule == "retrig" then
		return clamp(round(base * f), 1, 3)
	elseif rule == "pct" then
		return clamp(round(base * f), 5, 90)
	elseif rule == "cap5" then
		return clamp(5 * round(base * f / 5), 10, 200)
	elseif rule == "rate" then
		return math.max(0.1, RND.round_dp(base * f, 2))
	end

	local cap = type(rule) == "string" and tonumber(rule:match("^count(%d+)$"))
	if cap then return clamp(round(base * f), 1, cap) end

	-- "num"
	if base == math.floor(base) then return math.max(1, round(base * f)) end
	local dp = base < 0.1 and 3 or 2
	return math.max(10 ^ -dp, RND.round_dp(base * f, dp))
end
