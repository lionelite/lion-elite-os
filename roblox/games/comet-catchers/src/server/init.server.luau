--!strict
-- Server entry point. Order matters: the world exists before players are
-- assigned plots, and saving is armed before anyone's profile loads.

local WorldService = require(script.WorldService)
local DataService = require(script.DataService)
local PurchaseService = require(script.PurchaseService)
local GameService = require(script.GameService)

WorldService.build()
DataService.start()
PurchaseService.start()
GameService.start()
