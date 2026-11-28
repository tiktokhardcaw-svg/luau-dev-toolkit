--[[
	Maid

	Tracks things that need cleaning up (connections, threads, instances,
	objects with `Destroy`/`Disconnect`, plain functions) and cleans them all
	with one call. Use one Maid per lifetime: a round, an NPC, a UI screen.

	Cleanup order is last-added-first. A cleanup that errors does not stop
	the rest; the first error is re-raised once everything else is cleaned.
]]

local Task = require("./Task")

local Maid = {}
Maid.__index = Maid

local function cleanItem(item: any, method: string?)
	if method then
		item[method](item)
		return
	end

	local kind = typeof(item)
	if kind == "function" then
		item()
	elseif kind == "thread" then
		-- A thread can't cancel itself; that case is a no-op.
		if coroutine.status(item) ~= "dead" and item ~= coroutine.running() then
			Task.cancel(item)
		end
	else
		-- Check Roblox types first: indexing a missing member on them throws.
		local name = if kind == "RBXScriptConnection"
			then "Disconnect"
			elseif kind == "Instance" or type(item.Destroy) == "function" then "Destroy"
			elseif type(item.Disconnect) == "function" then "Disconnect"
			else nil
		assert(name, "Maid: no cleanup method for item")
		item[name](item)
	end
end

local function assertCleanable(item: any, method: string?)
	local kind = typeof(item)
	if method then
		assert(
			(kind == "table" or kind == "userdata" or kind == "Instance") and item[method] ~= nil,
			`Maid: item has no method "{method}"`
		)
		return
	end
	if kind == "function" or kind == "thread" or kind == "RBXScriptConnection" or kind == "Instance" then
		return
	end
	assert(
		(kind == "table" or kind == "userdata")
			and (type(item.Destroy) == "function" or type(item.Disconnect) == "function"),
		`Maid: cannot clean a value of type {kind} (needs Destroy or Disconnect)`
	)
end

--[[
	Creates an empty Maid.
]]
function Maid.new()
	return setmetatable({
		_items = {} :: { { item: any, method: string? } },
		_named = {} :: { [any]: any },
		_cleaning = false,
	}, Maid)
end

--[[
	Returns true if `value` is a Maid.
]]
function Maid.is(value: any): boolean
	return type(value) == "table" and getmetatable(value) == Maid
end

--[[
	Adds an item and returns it, so you can write
	`local part = maid:Add(Instance.new("Part"))`.
	`method` names a custom cleanup method, e.g. `maid:Add(tween, "Cancel")`.
]]
function Maid:Add<T>(item: T, method: string?): T
	assertCleanable(item, method)
	table.insert(self._items, { item = item, method = method })
	return item
end

--[[
	Connects `fn` to `signal` (Roblox or toolkit Signal) and tracks the connection.
]]
function Maid:Connect(signal: any, fn: (...any) -> ()): any
	return self:Add(signal:Connect(fn))
end

--[[
	Stores `item` under `key`, cleaning whatever was stored there before.
	Pass nil to just clean the slot.
]]
function Maid:Set(key: any, item: any?)
	local previous = self._named[key]
	if previous == item then
		return
	end
	self._named[key] = nil
	if previous ~= nil then
		self:Remove(previous)
	end
	if item ~= nil then
		self._named[key] = self:Add(item)
	end
end

--[[
	Returns the item stored under `key`, if any.
]]
function Maid:Get(key: any): any?
	return self._named[key]
end

--[[
	Cleans `item` now and stops tracking it. Returns true if it was tracked.
]]
function Maid:Remove(item: any): boolean
	for index, entry in self._items do
		if entry.item == item then
			table.remove(self._items, index)
			for key, value in self._named do
				if value == item then
					self._named[key] = nil
				end
			end
			cleanItem(entry.item, entry.method)
			return true
		end
	end
	return false
end

--[[
	Creates a child Maid that is cleaned when this one is.
]]
function Maid:Extend()
	return self:Add(Maid.new())
end

--[[
	Number of tracked items.
]]
function Maid:Count(): number
	return #self._items
end

--[[
	Cleans every tracked item. The Maid stays usable afterwards.
	Items added during cleanup are cleaned in the same call.
]]
function Maid:Clean()
	if self._cleaning then
		return
	end
	self._cleaning = true

	local firstError = nil
	local items = self._items
	while #items > 0 do
		local entry = table.remove(items) :: any
		local ok, err = pcall(cleanItem, entry.item, entry.method)
		if not ok and firstError == nil then
			firstError = err
		end
	end
	table.clear(self._named)

	self._cleaning = false
	if firstError ~= nil then
		error(firstError, 0)
	end
end

Maid.Destroy = Maid.Clean

export type Maid = typeof(Maid.new())

return Maid
