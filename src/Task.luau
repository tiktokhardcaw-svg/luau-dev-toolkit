--[[
	Task

	Resolves the `task` scheduling library on every supported runtime.
	Roblox exposes it as a global; Lune ships it as the `@lune/task` built-in.
	Internal module: the rest of the toolkit requires this instead of `task`.
]]

if task ~= nil then
	return task
end

-- Aliasing `require` keeps Roblox's static require resolver from flagging the Lune-only path.
local requireDynamic = require
return requireDynamic("@lune/task")
