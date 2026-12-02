--!strict
-- DataStore session locking, as pure transform functions for UpdateAsync.
--
-- Without a lock, a player who hops servers quickly can be loaded on server B
-- before server A has saved, and A's late save overwrites B's progress — the
-- classic item-duplication / rollback bug. Each stored record carries
-- { data, lock = { jobId, at } }. A server may only write a record whose lock
-- it holds; a lock older than STALE_SECONDS is treated as abandoned (crashed
-- server) and may be taken over.

local SessionLock = {}

SessionLock.STALE_SECONDS = 30 * 60

export type Record = { data: any, lock: { jobId: string, at: number }? }

-- Transform for UpdateAsync on join. Returns (newRecord | nil, status).
-- nil tells UpdateAsync to cancel the write (another live server holds it).
function SessionLock.claim(current: Record?, jobId: string, now: number): (Record?, string)
	if current == nil then
		return { data = nil, lock = { jobId = jobId, at = now } }, "new"
	end
	local lock = current.lock
	if lock and lock.jobId ~= jobId and now - lock.at < SessionLock.STALE_SECONDS then
		return nil, "locked"
	end
	local status = if lock and lock.jobId ~= jobId then "stolen_stale" else "claimed"
	return { data = current.data, lock = { jobId = jobId, at = now } }, status
end

-- Transform for UpdateAsync on autosave / leave. `release` drops the lock.
function SessionLock.save(current: Record?, jobId: string, data: any, now: number, release: boolean): (Record?, string)
	if current and current.lock and current.lock.jobId ~= jobId then
		return nil, "lost_lock" -- someone else owns it now: never overwrite
	end
	local lock = if release then nil else { jobId = jobId, at = now }
	return { data = data, lock = lock }, if release then "released" else "saved"
end

return SessionLock
