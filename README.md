# Randomizer (Balatro / Steamodded)

Replaces Balatro's fixed numbers with random ones on a bell curve centred on vanilla.
The randomization idea comes from Cryptid's Misprint deck (`lib/misprintize.lua`), rewritten
standalone: no decks or jokers, no Talisman requirement, and every value stays bounded.

## What gets randomized

**Once per run** (locked when the run starts):
- Poker hands: base chips and mult, and the chips/mult added per level
- Deck bonuses and penalties: Red +1 discard, Blue +1 hand, Black/Painted/Nebula slots and hand size
  (size rolled, sign kept, at most +2 beyond vanilla), Yellow's $10, Plasma's blind scaling, Ghost's spectral rate
- Hand size, joker slots, consumable slots (always whole numbers)
- Starting money, interest amount and cap, $ per leftover hand, blind rewards
- Blind score requirement (one factor per ante, 0.5x-2x by default)
- Shop card and booster slots
- Card rank chips

**Per round** (every blind, same for both PvP players):
- Hands and discards, rolled from the deck's starting value. Bonuses from jokers and vouchers
  (Drunkard, Grabber, Burglar...) still add on top.

**Per shop:**
- Reroll starting price and how much each reroll adds (vouchers, the D6 tag and Chaos the Clown still apply)

**Per copy** (rolled when the card appears, fixed once you own it):
- Every joker's numbers. Skip a +1 Drunkard and a later copy may be +2
- Tarot, Planet and Spectral values, voucher values, tag values, and all prices
- Planet level-ups: each planet card rolls its own +chips/+mult (shown on hover). Other
  level-ups (Space Joker, Burnt Joker, Black Hole, Orbit tag) use the run's per-level values.
- Enhancements (Bonus, Mult, Glass, Steel, Gold, Lucky, Stone) and editions (Foil, Holo, Polychrome):
  each card rolls its own value when it gains one, so two Steel cards can be X1.3 and X2.4.
  Copies of a card keep its values.

## Guardrails
- Hands, discards, hand size and slots are whole numbers. Hands >= 1, hand size >= 5.
- X-mult values only scale their bonus part, so they never drop to X1 or below.
- "1 in X" odds stay whole and >= 2. Retriggers are capped at 3.
- Penalties (Stuntman's -hand size, Merry Andy's -1, Hieroglyph/Petroglyph) stay vanilla.
- Shared card definitions (`G.P_CENTERS`) are never modified: rolls live on each card.

## Settings (Mods -> Randomizer)
- **General**: enable, seed sync (PvP), modded content, settings code with Copy/Paste/Defaults
- **Bounds**: value min/max (default 0.2x-20x), curve width, blind min/max, resource min/max
- **Categories**: turn each group on or off

Settings are copied into the run when it starts, so they're saved with the run and
menu changes only affect the next run.

## PvP
With **Sync rolls with seed** on, every roll is derived from the run seed and the settings
code. Two players on the same seed with the same **Settings ID** get identical run values,
and the Nth copy of any card rolls identically for both. Compare IDs in the Mods menu
(the ID also flashes at run start). Use *Copy code* / *Paste code* to share settings.
Both players need the mod installed.

## Install
Copy the `Randomizer` folder into your Mods folder, e.g.
`%AppData%\Thunderstore Mod Manager\DataFolder\Balatro\profiles\<profile>\mods\`
or `%AppData%\Balatro\Mods\` for a manual Steamodded install.
