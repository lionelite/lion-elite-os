--!strict
-- Star Capsule odds and rolls. One function computes the effective weights,
-- and both the roll and the odds shown to the player use it, so the
-- displayed odds are the real odds by construction (Roblox's paid random
-- items policy requires disclosing them before purchase).

local Capsules = {}

local function rarityIndex(config: any, species: string): number
	local rarity = config.SPECIES[species].rarity
	for i, r in config.RARITY_ORDER do
		if r == rarity then
			return i
		end
	end
	error("unknown rarity " .. tostring(rarity))
end

-- Entries sorted most common first, with luck applied to every tier above
-- the capsule's most common one. Sorted so iteration order (and therefore
-- the roll) is deterministic for a given random number.
function Capsules.effectiveWeights(config: any, capsuleId: string, luck: number): { { species: string, weight: number } }
	local capsule = config.CAPSULES[capsuleId]
	assert(capsule, "unknown capsule " .. tostring(capsuleId))
	assert(luck >= 1, "luck is a multiplier >= 1")
	local entries = {}
	for species, weight in capsule.weights do
		assert(weight > 0, "weights must be positive")
		table.insert(entries, { species = species, weight = weight })
	end
	table.sort(entries, function(a, b)
		local ra, rb = rarityIndex(config, a.species), rarityIndex(config, b.species)
		if ra ~= rb then
			return ra < rb
		end
		return a.species < b.species
	end)
	local lowest = rarityIndex(config, entries[1].species)
	for _, e in entries do
		if rarityIndex(config, e.species) > lowest then
			e.weight *= luck
		end
	end
	return entries
end

-- Odds for display, as fractions that sum to 1.
function Capsules.odds(config: any, capsuleId: string, luck: number): { { species: string, chance: number } }
	local entries = Capsules.effectiveWeights(config, capsuleId, luck)
	local total = 0
	for _, e in entries do
		total += e.weight
	end
	local out = {}
	for _, e in entries do
		table.insert(out, { species = e.species, chance = e.weight / total })
	end
	return out
end

-- `r` is a uniform random number in [0, 1), injected so tests are exact.
function Capsules.roll(config: any, capsuleId: string, luck: number, r: number): string
	assert(r >= 0 and r < 1, "r must be in [0, 1)")
	local odds = Capsules.odds(config, capsuleId, luck)
	local acc = 0
	for _, o in odds do
		acc += o.chance
		if r < acc then
			return o.species
		end
	end
	return odds[#odds].species -- floating-point remainder lands on the rarest
end

-- "12.5%" / "0.30%": two significant decimals under 1% so a 1-in-300 never reads as 0%.
function Capsules.formatChance(chance: number): string
	local pct = chance * 100
	if pct >= 1 then
		return string.format("%.1f%%", pct)
	end
	return string.format("%.2f%%", pct)
end

return Capsules
