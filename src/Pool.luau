--[[
	Pool

	Reuses objects instead of creating and garbage-collecting them repeatedly
	(projectiles, UI rows, effect parts, scratch tables).
]]

export type PoolOptions<T> = {
	create: () -> T,
	reset: ((T) -> ())?, -- called on release, before the object is stored
	destroy: ((T) -> ())?, -- called on objects dropped because the pool is full, and on Clear
	maxSize: number?, -- max idle objects kept (default: unlimited)
}

local Pool = {}
Pool.__index = Pool

--[[
	Creates a pool from an options table.
]]
function Pool.new<T>(options: PoolOptions<T>)
	assert(type(options) == "table" and type(options.create) == "function", "Pool.new expects { create = function }")
	assert(options.maxSize == nil or options.maxSize >= 0, "Pool.new: maxSize must be >= 0")

	return setmetatable({
		_create = options.create,
		_reset = options.reset,
		_destroy = options.destroy,
		_maxSize = options.maxSize or math.huge,
		_free = {} :: { T },
		_inUse = {} :: { [T]: true },
		_inUseCount = 0,
		_created = 0,
	}, Pool)
end

--[[
	Returns an idle object, creating one if none are available.
]]
function Pool:Acquire(): any
	local object = table.remove(self._free)
	if object == nil then
		object = self._create()
		self._created += 1
	end
	self._inUse[object] = true
	self._inUseCount += 1
	return object
end

--[[
	Returns `object` to the pool. Errors if it was not acquired from this pool
	or was already released (double release is a common reuse bug).
]]
function Pool:Release(object: any)
	assert(self._inUse[object], "Pool:Release: object is not checked out from this pool")
	self._inUse[object] = nil
	self._inUseCount -= 1

	if self._reset then
		self._reset(object)
	end

	if #self._free < self._maxSize then
		table.insert(self._free, object)
	elseif self._destroy then
		self._destroy(object)
	end
end

--[[
	Creates objects up front so the first `count` acquires are free.
]]
function Pool:Prewarm(count: number)
	while #self._free < math.min(count, self._maxSize) do
		table.insert(self._free, self._create())
		self._created += 1
	end
end

--[[
	Drops all idle objects (calling `destroy` on each). Checked-out objects are untouched.
]]
function Pool:Clear()
	local free = self._free
	self._free = {}
	if self._destroy then
		for _, object in free do
			self._destroy(object)
		end
	end
end

--[[
	Returns { idle, inUse, created }.
]]
function Pool:Stats(): { idle: number, inUse: number, created: number }
	return { idle = #self._free, inUse = self._inUseCount, created = self._created }
end

Pool.Destroy = Pool.Clear

return Pool
