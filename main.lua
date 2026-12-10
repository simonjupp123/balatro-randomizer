--- Randomizer: bell-curve randomization of Balatro's fixed numbers.
--- Randomization idea adapted from Cryptid's misprintize (SpectralPack/Cryptid),
--- rewritten standalone: no decks, no Talisman requirement, bounded values.

RND = RND or {}
RND.mod = SMODS.current_mod

for _, file in ipairs({ "core", "rules", "run", "cards", "ui" }) do
	assert(SMODS.load_file("src/" .. file .. ".lua"))()
end
