--[[
	luau-dev-toolkit

	Require this module to get every utility, or require the individual
	modules directly (e.g. `require("@self/Signal")` from here,
	`require("./luau-dev-toolkit/Signal")` from outside).
]]

return {
	version = "0.1.0",

	Cache = require("@self/Cache"),
	Logger = require("@self/Logger"),
	Maid = require("@self/Maid"),
	Pool = require("@self/Pool"),
	Profiler = require("@self/Profiler"),
	Scheduler = require("@self/Scheduler"),
	Signal = require("@self/Signal"),
	StateMachine = require("@self/StateMachine"),
	TableUtil = require("@self/TableUtil"),
	Validate = require("@self/Validate"),
}
