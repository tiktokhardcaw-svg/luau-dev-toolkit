--[[
	Cache

	A least-recently-used cache with an optional time-to-live per entry.
	All operations are O(1).

		local cache = Cache.new({ capacity = 100, ttl = 60 })
		cache:Set(userId, profile)
		local profile = cache:Get(userId) -- nil once evicted or expired
]]

export type EvictReason = "capacity" | "expired" | "deleted" | "cleared"

export type CacheOptions = {
	capacity: number, -- max entries; least recently used is evicted beyond this
	ttl: number?, -- default seconds an entry lives (default: forever)
	clock: (() -> number)?, -- time source in seconds (default os.clock)
	onEvict: ((key: any, value: any, reason: EvictReason) -> ())?,
}

local Cache = {}
Cache.__index = Cache

--[[
	Creates a cache.
]]
function Cache.new(options: CacheOptions)
	assert(type(options) == "table", "Cache.new expects an options table")
	local capacity = options.capacity
	assert(
		type(capacity) == "number" and capacity >= 1 and capacity % 1 == 0,
		"Cache.new: capacity must be a positive integer"
	)
	assert(options.ttl == nil or options.ttl > 0, "Cache.new: ttl must be > 0")

	-- Sentinel nodes: head.next is most recent, tail.prev is least recent.
	local head = {} :: any
	local tail = {} :: any
	head.next = tail
	tail.prev = head

	return setmetatable({
		_capacity = capacity,
		_ttl = options.ttl,
		_clock = options.clock or os.clock,
		_onEvict = options.onEvict,
		_nodes = {} :: { [any]: any },
		_size = 0,
		_head = head,
		_tail = tail,
	}, Cache)
end

local function unlink(node: any)
	node.prev.next = node.next
	node.next.prev = node.prev
end

local function pushFront(self: any, node: any)
	node.prev = self._head
	node.next = self._head.next
	self._head.next.prev = node
	self._head.next = node
end

local function removeNode(self: any, node: any, reason: EvictReason)
	unlink(node)
	self._nodes[node.key] = nil
	self._size -= 1
	if self._onEvict then
		self._onEvict(node.key, node.value, reason)
	end
end

local function isExpired(self: any, node: any): boolean
	return node.expires ~= nil and self._clock() >= node.expires
end

--[[
	Returns the value for `key`, or nil if missing or expired. Marks it recently used.
]]
function Cache:Get(key: any): any?
	local node = self._nodes[key]
	if not node then
		return nil
	end
	if isExpired(self, node) then
		removeNode(self, node, "expired")
		return nil
	end
	unlink(node)
	pushFront(self, node)
	return node.value
end

--[[
	True if `key` is present and not expired. Does not change recency.
]]
function Cache:Has(key: any): boolean
	local node = self._nodes[key]
	if not node then
		return false
	end
	if isExpired(self, node) then
		removeNode(self, node, "expired")
		return false
	end
	return true
end

--[[
	Stores `value` under `key`. `ttl` overrides the cache default for this entry.
	Setting nil deletes the key.
]]
function Cache:Set(key: any, value: any, ttl: number?)
	assert(key ~= nil, "Cache:Set: key cannot be nil")
	if value == nil then
		self:Delete(key)
		return
	end

	local lifetime = ttl or self._ttl
	local expires = if lifetime then self._clock() + lifetime else nil
	local node = self._nodes[key]
	if node then
		node.value = value
		node.expires = expires
		unlink(node)
		pushFront(self, node)
		return
	end

	node = { key = key, value = value, expires = expires }
	self._nodes[key] = node
	self._size += 1
	pushFront(self, node)

	if self._size > self._capacity then
		removeNode(self, self._tail.prev, "capacity")
	end
end

--[[
	Returns the cached value, or calls `factory(key)`, caches and returns its result.
]]
function Cache:GetOrSet(key: any, factory: (key: any) -> any, ttl: number?): any
	local value = self:Get(key)
	if value == nil then
		value = factory(key)
		self:Set(key, value, ttl)
	end
	return value
end

--[[
	Removes `key`. Returns true if it was present.
]]
function Cache:Delete(key: any): boolean
	local node = self._nodes[key]
	if not node then
		return false
	end
	removeNode(self, node, "deleted")
	return true
end

--[[
	Removes every expired entry now. Returns how many were removed.
]]
function Cache:Prune(): number
	local removed = 0
	local node = self._head.next
	while node ~= self._tail do
		local nextNode = node.next
		if isExpired(self, node) then
			removeNode(self, node, "expired")
			removed += 1
		end
		node = nextNode
	end
	return removed
end

--[[
	Removes every entry.
]]
function Cache:Clear()
	while self._size > 0 do
		removeNode(self, self._tail.prev, "cleared")
	end
end

--[[
	Number of stored entries (may include expired ones not yet pruned).
]]
function Cache:Size(): number
	return self._size
end

--[[
	Keys from most to least recently used (expired entries included until pruned).
]]
function Cache:Keys(): { any }
	local keys = {}
	local node = self._head.next
	while node ~= self._tail do
		table.insert(keys, node.key)
		node = node.next
	end
	return keys
end

Cache.Destroy = Cache.Clear

return Cache
