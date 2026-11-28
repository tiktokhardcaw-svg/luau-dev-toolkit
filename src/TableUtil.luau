--[[
	TableUtil

	Common table operations. Every function returns a new table and leaves its
	input untouched unless the name says otherwise (`deepFreeze`).

	"Array" functions use the 1..n sequence part only (ipairs order).
]]

local TableUtil = {}

local function copyInto(value: any, seen: { [any]: any }): any
	if type(value) ~= "table" then
		return value
	end
	if seen[value] then
		return seen[value]
	end
	local copy = {}
	seen[value] = copy
	for k, v in value do
		copy[copyInto(k, seen)] = copyInto(v, seen)
	end
	return setmetatable(copy, getmetatable(value))
end

--[[
	Recursively copies a table. Cycles and shared references are preserved
	(a table referenced twice is copied once). Metatables are shared, not copied.
	Frozen tables come back unfrozen.
]]
function TableUtil.deepCopy<T>(value: T): T
	return copyInto(value, {})
end

local function equal(a: any, b: any, seen: { [any]: { [any]: true } }): boolean
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		-- NaN is the only value not equal to itself; treat NaN == NaN for comparison purposes.
		return a ~= a and b ~= b
	end
	if seen[a] and seen[a][b] then
		return true -- already comparing this pair further up (cycle)
	end
	seen[a] = seen[a] or {}
	seen[a][b] = true

	for k, v in a do
		if b[k] == nil or not equal(v, b[k], seen) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

--[[
	Structural equality: same keys with deep-equal values. Handles cycles.
	Table keys are compared by identity.
]]
function TableUtil.deepEqual(a: any, b: any): boolean
	return equal(a, b, {})
end

--[[
	Shallow merge into a new table; later tables win.
]]
function TableUtil.merge(...: { [any]: any }): { [any]: any }
	local result = {}
	for i = 1, select("#", ...) do
		local source = select(i, ...)
		if source then
			for k, v in source do
				result[k] = v
			end
		end
	end
	return result
end

local function isPlainTable(value: any): boolean
	return type(value) == "table" and getmetatable(value) == nil
end

--[[
	Recursive merge into a new table; later tables win. Nested plain tables
	are merged, everything else (arrays included) is replaced.
	Inputs are not modified; merged values are deep copies.
]]
function TableUtil.deepMerge(...: { [any]: any }): { [any]: any }
	local result = {}
	for i = 1, select("#", ...) do
		local source = select(i, ...)
		if source then
			for k, v in source do
				if
					isPlainTable(v)
					and isPlainTable(result[k])
					and not TableUtil.isArray(v)
					and not TableUtil.isArray(result[k])
				then
					result[k] = TableUtil.deepMerge(result[k], v)
				else
					result[k] = TableUtil.deepCopy(v)
				end
			end
		end
	end
	return result
end

--[[
	Freezes a table and every nested table in place. Returns the table.
]]
function TableUtil.deepFreeze<T>(value: T): T
	local function freeze(t: any)
		if type(t) ~= "table" or table.isfrozen(t) then
			return
		end
		table.freeze(t)
		for k, v in t do
			freeze(k)
			freeze(v)
		end
	end
	freeze(value)
	return value
end

--[[
	Returns true for an empty table or one whose keys are exactly 1..n.
]]
function TableUtil.isArray(t: { [any]: any }): boolean
	local count = 0
	for _ in t do
		count += 1
	end
	return count == #t and (count == 0 or t[count] ~= nil)
end

--[[
	Number of entries (all keys, not just the array part).
]]
function TableUtil.count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

function TableUtil.keys<K>(t: { [K]: any }): { K }
	local result = {}
	for k in t do
		table.insert(result, k)
	end
	return result
end

function TableUtil.values<V>(t: { [any]: V }): { V }
	local result = {}
	for _, v in t do
		table.insert(result, v)
	end
	return result
end

function TableUtil.map<T, U>(array: { T }, fn: (T, number) -> U): { U }
	local result = table.create(#array)
	for i, v in ipairs(array) do
		result[i] = fn(v, i)
	end
	return result
end

--[[
	Keeps the elements for which `fn` returns true, in order.
]]
function TableUtil.filter<T>(array: { T }, fn: (T, number) -> boolean): { T }
	local result = {}
	for i, v in ipairs(array) do
		if fn(v, i) then
			table.insert(result, v)
		end
	end
	return result
end

function TableUtil.reduce<T, A>(array: { T }, fn: (A, T, number) -> A, initial: A): A
	local acc = initial
	for i, v in ipairs(array) do
		acc = fn(acc, v, i)
	end
	return acc
end

--[[
	Returns the first element for which `fn` returns true, and its index.
]]
function TableUtil.find<T>(array: { T }, fn: (T, number) -> boolean): (T?, number?)
	for i, v in ipairs(array) do
		if fn(v, i) then
			return v, i
		end
	end
	return nil, nil
end

--[[
	Flattens nested arrays up to `depth` levels (default 1).
]]
function TableUtil.flatten(array: { any }, depth: number?): { any }
	local result = {}
	local function walk(list: { any }, remaining: number)
		for _, v in ipairs(list) do
			if type(v) == "table" and remaining > 0 and TableUtil.isArray(v) then
				walk(v, remaining - 1)
			else
				table.insert(result, v)
			end
		end
	end
	walk(array, depth or 1)
	return result
end

function TableUtil.reverse<T>(array: { T }): { T }
	local n = #array
	local result = table.create(n)
	for i = 1, n do
		result[i] = array[n - i + 1]
	end
	return result
end

--[[
	Returns a shuffled copy (Fisher-Yates). Pass a Random-like object with
	`NextInteger(min, max)` for reproducible results; defaults to math.random.
]]
function TableUtil.shuffle<T>(array: { T }, rng: any?): { T }
	local result = table.clone(array)
	for i = #result, 2, -1 do
		local j = if rng then rng:NextInteger(1, i) else math.random(1, i)
		result[i], result[j] = result[j], result[i]
	end
	return result
end

--[[
	Splits an array into arrays of at most `size` elements.
]]
function TableUtil.chunk<T>(array: { T }, size: number): { { T } }
	assert(type(size) == "number" and size >= 1 and size % 1 == 0, "TableUtil.chunk: size must be a positive integer")
	local result = {}
	for i = 1, #array, size do
		table.insert(result, table.move(array, i, math.min(i + size - 1, #array), 1, {}))
	end
	return result
end

return TableUtil
