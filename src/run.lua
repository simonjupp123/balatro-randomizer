-- run.lua: values rolled once per run (poker hands, hands/discards/slots, money, blinds,
-- shop slots) plus per-shop reroll prices.

local round, clamp, round_dp, tonum, like = RND.round, RND.clamp, RND.round_dp, RND.tonum, RND.like

--- Whole-number resource roll with hard safety limits (never fractional; see PvP 0.5 hand-size bug).
--- `tight`: for large bases (hand size 8) where each step is a small fraction of the base,
--- squeeze the band to 0.75x-1.5x so the result still centres on vanilla +/- 1-2.
function RND.resource_bounds(st, tight)
	local lo, hi = RND.bounds(st, "res")
	if tight then lo, hi = math.max(lo, 0.75), math.min(hi, 1.5) end
	return lo, hi
end

--- Resource result for a factor f. A challenge may start below the floor (e.g. 1 hand);
--- never push it lower.
function RND.resource_value(base, f, lo_floor, hi_cap)
	return clamp(round(base * f), math.min(lo_floor, base), math.max(hi_cap, base))
end

function RND.money_value(base, f, min_v)
	return math.max(min_v or 0.1, round_dp(base * f, 2))
end

local function roll_resource(st, key, base, lo_floor, hi_cap, tight)
	base = tonum(base) or 0
	if base <= 0 then return base end
	return RND.resource_value(base, RND.factor(st, "run|" .. key, RND.resource_bounds(st, tight)), lo_floor, hi_cap)
end

local function roll_money(st, key, base, min_v)
	base = tonum(base) or 0
	if base <= 0 then return base end
	return RND.money_value(base, RND.factor(st, "run|" .. key, RND.bounds(st, "val")), min_v)
end

---------------------------------------------------------------------------
-- Poker hands
---------------------------------------------------------------------------
local function randomize_hands(st)
	for name, h in pairs(G.GAME.hands or {}) do
		for _, field in ipairs({ "chips", "mult", "l_chips", "l_mult" }) do
			local base = tonum(h[field])
			if type(base) == "number" and base > 0 then
				local v = RND.apply_rule(st, "num", base, "hand|" .. name .. "|" .. field)
				h[field] = like(h[field], v)
			end
		end
		h.s_chips = h.chips
		h.s_mult = h.mult
	end
end

---------------------------------------------------------------------------
-- Hands / discards / hand size / slots
---------------------------------------------------------------------------
local function randomize_resources(st)
	local sp = G.GAME.starting_params
	local rr = G.GAME.round_resets

	local hands = roll_resource(st, "hands", sp.hands, 1, 10)
	rr.hands = rr.hands + (hands - sp.hands)
	sp.hands = hands

	local discards = roll_resource(st, "discards", sp.discards, 0, 10)
	rr.discards = rr.discards + (discards - sp.discards)
	sp.discards = discards

	local hand_size = roll_resource(st, "hand_size", sp.hand_size, 5, 15, true)
	if G.hand and hand_size ~= sp.hand_size then G.hand:change_size(hand_size - sp.hand_size) end
	sp.hand_size = hand_size

	local jokers = roll_resource(st, "joker_slots", sp.joker_slots, 1, 10)
	if G.jokers and jokers ~= sp.joker_slots then G.jokers:change_size(jokers - sp.joker_slots) end
	sp.joker_slots = jokers

	local cons = roll_resource(st, "consumable_slots", sp.consumable_slots, 1, 6)
	if G.consumeables and cons ~= sp.consumable_slots then G.consumeables:change_size(cons - sp.consumable_slots) end
	sp.consumable_slots = cons
end

---------------------------------------------------------------------------
-- Money
---------------------------------------------------------------------------
local function randomize_economy(st)
	local g = G.GAME
	local dollars = roll_money(st, "dollars", tonum(g.dollars), 0.1)
	g.dollars = like(g.dollars, dollars)
	g.starting_params.dollars = dollars

	g.interest_amount = roll_money(st, "interest_amount", g.interest_amount or 1, 0.1)
	if (g.interest_cap or 0) > 0 then
		g.interest_cap = RND.apply_rule(st, "cap5", g.interest_cap, "run|interest_cap")
	end
	g.modifiers.money_per_hand = roll_money(st, "money_per_hand", g.modifiers.money_per_hand or 1, 0.1)
	if g.modifiers.money_per_discard then
		g.modifiers.money_per_discard = roll_money(st, "money_per_discard", g.modifiers.money_per_discard, 0.1)
	end
end

--- Blind reward ($ icons): whole dollars, per run per blind, at most 3x vanilla.
function RND.blind_reward(st, blind_key, base)
	base = tonum(base) or 0
	if base <= 0 or not blind_key then return base end
	local lo, hi = RND.bounds(st, "val")
	local f = RND.factor(st, "blindreward|" .. blind_key, lo, hi)
	return clamp(round(base * f), 1, base * 3)
end

---------------------------------------------------------------------------
-- Shop
---------------------------------------------------------------------------
local function randomize_shop(st)
	local g = G.GAME
	-- Reroll prices are rolled per shop in calculate_reroll_cost, not here.
	if g.shop and g.shop.joker_max then
		g.shop.joker_max = roll_resource(st, "shop_slots", g.shop.joker_max, 1, 4)
	end
	if g.starting_params.boosters_in_shop then
		g.starting_params.boosters_in_shop = roll_resource(st, "booster_slots", g.starting_params.boosters_in_shop, 1, 4)
	end
end

-- Per-shop reroll pricing, keyed by round number so both PvP players get the same shop.
local function shop_key()
	return "r" .. tostring(G.GAME and G.GAME.round or 0)
end

--- Starting reroll price for this shop: the vanilla base (after vouchers) times a
--- fresh factor from the price bounds. A base of 0 (free-reroll tag) stays 0.
function RND.reroll_start(st, base)
	base = tonum(base) or 0
	if base <= 0 then return base end
	return RND.reroll_value(base, RND.factor(st, "shop|reroll_cost|" .. shop_key(), RND.bounds(st, "price")))
end

function RND.reroll_value(base, f)
	return math.max(1, round_dp(base * f, 2))
end

function RND.reroll_step(st)
	return roll_money(st, "reroll_step|" .. shop_key(), 1, 0.25)
end

---------------------------------------------------------------------------
-- Hooks
---------------------------------------------------------------------------
local start_run_ref = Game.start_run
function Game:start_run(args)
	local ret = start_run_ref(self, args)
	if not (args and args.savetext) then
		local st = RND.state()
		if st then
			local s = st.s
			if s.cat_hands then randomize_hands(st) end
			if s.cat_resources then randomize_resources(st) end
			if s.cat_economy then randomize_economy(st) end
			if s.cat_shop then randomize_shop(st) end
			G.E_MANAGER:add_event(Event({
				trigger = "after",
				delay = 1.5,
				func = function()
					if attention_text and G.play then
						attention_text({
							text = "Randomizer " .. st.id .. (st.s.synced and "" or " (unsynced)"),
							scale = 0.55,
							hold = 4,
							major = G.play,
							align = "cm",
							offset = { x = 0, y = -2.7 },
							backdrop_colour = G.C.SECONDARY_SET.Tarot,
							silent = true,
						})
					end
					return true
				end,
			}))
		end
	end
	return ret
end

-- Blind size: one bell-curve factor per ante, using the (narrow) blind bounds.
local get_blind_amount_ref = get_blind_amount
function get_blind_amount(ante)
	local amt = get_blind_amount_ref(ante)
	local st = RND.state()
	if not (st and st.s.cat_blinds) then return amt end
	local f = RND.factor(st, "blind|ante|" .. tostring(ante), RND.bounds(st, "blind"))
	if type(amt) ~= "number" then return amt * f end -- Talisman big number
	return RND.blind_value(amt, f)
end

function RND.blind_value(amt, f)
	local v = amt * f
	if v >= 100 then
		local p = 10 ^ (math.floor(math.log10(v)) - 1) -- keep 2 significant figures, like vanilla
		return math.floor(v / p + 0.5) * p
	end
	return math.max(1, round(v))
end

-- Blind reward when the blind is set.
local set_blind_ref = Blind.set_blind
function Blind:set_blind(blind, reset, silent)
	local ret = set_blind_ref(self, blind, reset, silent)
	local st = RND.state()
	if st and st.s.cat_economy and not reset and blind and blind.key and (self.dollars or 0) > 0 then
		self.dollars = RND.blind_reward(st, blind.key, self.dollars)
		G.GAME.current_round.dollars_to_be_earned = string.rep(localize("$"), self.dollars)
	end
	return ret
end

-- Blind select screen shows the same randomized reward.
local blind_choice_ref = create_UIBox_blind_choice
function create_UIBox_blind_choice(blind_type, run_info)
	local st = RND.state()
	local key = G.GAME and G.GAME.round_resets and G.GAME.round_resets.blind_choices and G.GAME.round_resets.blind_choices[blind_type]
	local proto = key and G.P_BLINDS[key]
	if not (st and st.s.cat_economy and proto and (proto.dollars or 0) > 0) then
		return blind_choice_ref(blind_type, run_info)
	end
	local old = proto.dollars
	proto.dollars = RND.blind_reward(st, key, old)
	local ok, ret = pcall(blind_choice_ref, blind_type, run_info)
	proto.dollars = old
	if not ok then error(ret, 0) end
	return ret
end

-- Reroll cost: fresh starting price and step for each shop (vanilla $5 + $1 per reroll).
local reroll_ref = calculate_reroll_cost
function calculate_reroll_cost(skip_increment)
	local ret = reroll_ref(skip_increment)
	local st = RND.state()
	local cr = G.GAME.current_round
	if st and st.s.cat_shop and (cr.free_rerolls or 0) <= 0 then
		local base = RND.reroll_start(st, G.GAME.round_resets.temp_reroll_cost or G.GAME.round_resets.reroll_cost)
		cr.reroll_cost = math.max(0, round_dp(base + (cr.reroll_cost_increase or 0) * RND.reroll_step(st), 2))
	end
	return ret
end
