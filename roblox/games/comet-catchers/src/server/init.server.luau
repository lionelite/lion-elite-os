--!strict
-- Server entry point. The world is built first so players have somewhere to
-- stand, but every step runs in its own pcall: a failure in one (a world
-- build error, DataStores off in Studio, a policy lookup) is logged loudly
-- and never stops the rest -- in particular GameService, which creates the
-- Remotes the client waits on.

local function step(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		warn(("[CometCatchers] %s failed: %s"):format(name, tostring(err)))
	end
end

local function start(name: string)
	step(name .. ".start", function()
		require(script:FindFirstChild(name) :: ModuleScript).start()
	end)
end

step("WorldService.build", function()
	require(script.WorldService).build()
end)
start("DataService")
start("PurchaseService")
start("GameService")
