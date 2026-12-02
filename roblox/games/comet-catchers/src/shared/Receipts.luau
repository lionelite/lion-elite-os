--!strict
-- Idempotent developer-product receipt handling, as a pure function.
--
-- Roblox calls ProcessReceipt until it gets PurchaseGranted, and can call it
-- again for the same purchase (server crash, retry, second server). The rule:
--   1. a PurchaseId already recorded in the profile is granted, never re-applied;
--   2. otherwise apply the grant and record the id in the same profile write;
--   3. report "granted" only after that write is durably saved.
-- The caller (PurchaseService) supplies the save; if it fails, the grant is
-- rolled back and Roblox retries later.

local Receipts = {}

Receipts.MAX_REMEMBERED = 500

export type Outcome = "granted" | "already_granted" | "not_processed"

-- profile: the live session profile (must already be loaded and locked)
-- grant:   function(profile) -> boolean   applies the product; false = cannot grant now
-- save:    function() -> boolean          durably persists the profile
function Receipts.process(profile: any, purchaseId: string, grant: (any) -> boolean, save: () -> boolean): Outcome
	if profile == nil then
		return "not_processed" -- player left or data not loaded: Roblox will retry
	end
	if profile.receipts[purchaseId] then
		return "already_granted"
	end

	local snapshot = {
		stardust = profile.stardust,
		lifetimeStardust = profile.lifetimeStardust,
		starlings = table.clone(profile.starlings),
		boosts = table.clone(profile.boosts),
	}

	local ok, granted = pcall(grant, profile)
	if not ok or not granted then
		Receipts.restore(profile, snapshot)
		return "not_processed"
	end

	profile.receipts[purchaseId] = true
	table.insert(profile.receiptOrder, purchaseId)
	while #profile.receiptOrder > Receipts.MAX_REMEMBERED do
		local oldest = table.remove(profile.receiptOrder, 1)
		profile.receipts[oldest :: string] = nil
	end

	if not save() then
		Receipts.restore(profile, snapshot)
		profile.receipts[purchaseId] = nil
		table.remove(profile.receiptOrder)
		return "not_processed"
	end
	return "granted"
end

function Receipts.restore(profile: any, snapshot: any)
	profile.stardust = snapshot.stardust
	profile.lifetimeStardust = snapshot.lifetimeStardust
	profile.starlings = snapshot.starlings
	profile.boosts = snapshot.boosts
end

return Receipts
