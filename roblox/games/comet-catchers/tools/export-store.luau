-- lune run tools/export-store
-- Prints the store the game expects (Config.PASSES / Config.PRODUCTS) as JSON,
-- so the publisher reads the same source of truth the game runs on.

local serde = require("@lune/serde")
local stdio = require("@lune/stdio")
local Config = require("../src/shared/Config")

local function sorted(t: { [string]: any }): { string }
	local keys = {}
	for k in t do
		table.insert(keys, k)
	end
	table.sort(keys)
	return keys
end

local out = { passes = {}, products = {} }
for _, key in sorted(Config.PASSES) do
	local p = Config.PASSES[key]
	table.insert(out.passes, { key = key, name = p.name, description = p.description, price = p.price })
end
for _, key in sorted(Config.PRODUCTS) do
	local p = Config.PRODUCTS[key]
	table.insert(out.products, {
		key = key,
		name = p.name,
		description = p.description,
		price = p.price,
		paidRandom = p.paidRandom == true,
	})
end

stdio.write(serde.encode("json", out, true) .. "\n")
