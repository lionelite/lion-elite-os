--!strict
-- Server entry point. The world is built first, before anything else is even
-- required, so a failure in a later service (DataStores off in Studio, a
-- policy lookup error) can never leave players spawning into an empty void.
-- Each service then starts in its own pcall so one failure is logged loudly
-- without taking the others down with it.

local WorldService = require(script.WorldService)
WorldService.build()

local function start(name: string)
	local ok, err = pcall(function()
		require(script:FindFirstChild(name) :: ModuleScript).start()
	end)
	if not ok then
		warn(("[CometCatchers] %s failed to start: %s"):format(name, tostring(err)))
	end
end

start("DataService")
start("PurchaseService")
start("GameService")
