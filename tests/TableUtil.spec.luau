local h = require("./harness")
local describe, it, expect = h.describe, h.it, h.expect

local T = require("../src/TableUtil")

describe("TableUtil.deepCopy", function()
	it("copies nested tables without sharing them", function()
		local original = { a = { b = { 1, 2 } } }
		local copy = T.deepCopy(original)
		expect(copy).toEqual(original)
		expect(copy.a == original.a).toBe(false)
		copy.a.b[1] = 99
		expect(original.a.b[1]).toBe(1)
	end)

	it("preserves cycles and shared references", function()
		local shared = { 1 }
		local original: any = { x = shared, y = shared }
		original.self = original
		local copy = T.deepCopy(original)
		expect(copy.self).toBe(copy)
		expect(copy.x).toBe(copy.y)
		expect(copy.x == shared).toBe(false)
	end)

	it("keeps metatables and returns non-tables unchanged", function()
		local mt = {}
		local copy = T.deepCopy(setmetatable({}, mt))
		expect(getmetatable(copy)).toBe(mt)
		expect(T.deepCopy(5)).toBe(5)
	end)
end)

describe("TableUtil.deepEqual", function()
	it("compares structure", function()
		expect(T.deepEqual({ a = { 1, 2 } }, { a = { 1, 2 } })).toBe(true)
		expect(T.deepEqual({ a = { 1, 2 } }, { a = { 1, 3 } })).toBe(false)
		expect(T.deepEqual({ a = 1 }, { a = 1, b = 2 })).toBe(false)
		expect(T.deepEqual({ a = 1, b = 2 }, { a = 1 })).toBe(false)
		expect(T.deepEqual(1, "1")).toBe(false)
	end)

	it("treats NaN as equal to NaN", function()
		expect(T.deepEqual({ 0 / 0 }, { 0 / 0 })).toBe(true)
	end)

	it("handles cycles", function()
		local a: any, b: any = {}, {}
		a.self, b.self = a, b
		expect(T.deepEqual(a, b)).toBe(true)
	end)
end)

describe("TableUtil merge", function()
	it("merge is shallow and later tables win", function()
		local inner = { x = 1 }
		local merged = T.merge({ a = 1, inner = inner }, { a = 2 }, nil :: any, { b = 3 })
		expect(merged.a).toBe(2)
		expect(merged.b).toBe(3)
		expect(merged.inner).toBe(inner)
	end)

	it("deepMerge merges nested dictionaries and replaces arrays", function()
		local base = { settings = { volume = 1, keys = { "W", "A" } }, name = "x" }
		local patch = { settings = { volume = 0.5, keys = { "Up" } } }
		local merged = T.deepMerge(base, patch)
		expect(merged).toEqual({ settings = { volume = 0.5, keys = { "Up" } }, name = "x" })
		expect(base.settings.volume).toBe(1)
		expect(merged.settings.keys == patch.settings.keys).toBe(false)
	end)
end)

describe("TableUtil.deepFreeze", function()
	it("freezes nested tables", function()
		local t = T.deepFreeze({ a = { b = 1 } })
		expect(table.isfrozen(t)).toBe(true)
		expect(table.isfrozen(t.a)).toBe(true)
		expect(function()
			(t.a :: any).b = 2
		end).toThrow()
	end)
end)

describe("TableUtil inspection", function()
	it("isArray", function()
		expect(T.isArray({})).toBe(true)
		expect(T.isArray({ 1, 2, 3 })).toBe(true)
		-- selene: allow(mixed_table)
		expect(T.isArray({ 1, 2, x = 3 })).toBe(false)
		expect(T.isArray({ [1] = 1, [3] = 3 })).toBe(false)
		expect(T.isArray({ [2] = 1 })).toBe(false)
	end)

	it("count, keys, values", function()
		-- selene: allow(mixed_table)
		local t = { a = 1, b = 2, 10 }
		expect(T.count(t)).toBe(3)
		local keys = T.keys(t)
		table.sort(keys, function(x, y)
			return tostring(x) < tostring(y)
		end)
		expect(keys).toEqual({ 1, "a", "b" })
		local values = T.values(t)
		table.sort(values)
		expect(values).toEqual({ 1, 2, 10 })
	end)
end)

describe("TableUtil array helpers", function()
	it("map, filter, reduce, find", function()
		local list = { 1, 2, 3, 4 }
		expect(T.map(list, function(v, i)
			return v * i
		end)).toEqual({ 1, 4, 9, 16 })
		expect(T.filter(list, function(v)
			return v % 2 == 0
		end)).toEqual({ 2, 4 })
		expect(T.reduce(list, function(acc, v)
			return acc + v
		end, 0)).toBe(10)
		local v, i = T.find(list, function(x)
			return x > 2
		end)
		expect(v).toBe(3)
		expect(i).toBe(3)
		expect((T.find(list, function()
			return false
		end))).toBeNil()
	end)

	it("flatten respects depth", function()
		local nested = { 1, { 2, { 3, { 4 } } } }
		expect(T.flatten(nested)).toEqual({ 1, 2, { 3, { 4 } } })
		expect(T.flatten(nested, math.huge)).toEqual({ 1, 2, 3, 4 })
	end)

	it("reverse and chunk", function()
		expect(T.reverse({ 1, 2, 3 })).toEqual({ 3, 2, 1 })
		expect(T.chunk({ 1, 2, 3, 4, 5 }, 2)).toEqual({ { 1, 2 }, { 3, 4 }, { 5 } })
		expect(T.chunk({}, 3)).toEqual({})
		expect(function()
			T.chunk({ 1 }, 0)
		end).toThrow("positive integer")
	end)

	it("shuffle keeps elements and is reproducible with an rng", function()
		local function rng(seed: number)
			local state = seed
			return {
				NextInteger = function(_, min: number, max: number)
					state = (state * 1103515245 + 12345) % 2147483648
					return min + state % (max - min + 1)
				end,
			}
		end
		local list = { 1, 2, 3, 4, 5, 6 }
		local a = T.shuffle(list, rng(7))
		local b = T.shuffle(list, rng(7))
		expect(a).toEqual(b)
		local sorted = table.clone(a)
		table.sort(sorted)
		expect(sorted).toEqual(list)
		expect(list).toEqual({ 1, 2, 3, 4, 5, 6 })
	end)
end)

return nil
