local h = require("./harness")
local describe, it, expect = h.describe, h.it, h.expect

local Cache = require("../src/Cache")

local function clockCache(options: { [string]: any })
	local now = 0
	options.clock = function()
		return now
	end
	return Cache.new(options :: any), function(dt: number)
		now += dt
	end
end

describe("Cache", function()
	it("stores and returns values", function()
		local c = Cache.new({ capacity = 2 })
		c:Set("a", 1)
		expect(c:Get("a")).toBe(1)
		expect(c:Get("missing")).toBeNil()
		expect(c:Size()).toBe(1)
	end)

	it("evicts the least recently used entry", function()
		local evicted = {}
		local c = Cache.new({
			capacity = 2,
			onEvict = function(key, _, reason)
				table.insert(evicted, `{key}:{reason}`)
			end,
		})
		c:Set("a", 1)
		c:Set("b", 2)
		c:Get("a") -- a is now most recent
		c:Set("c", 3)
		expect(c:Has("b")).toBe(false)
		expect(c:Keys()).toEqual({ "c", "a" })
		expect(evicted).toEqual({ "b:capacity" })
	end)

	it("overwriting a key updates value and recency without growing", function()
		local c = Cache.new({ capacity = 2 })
		c:Set("a", 1)
		c:Set("b", 2)
		c:Set("a", 10)
		c:Set("c", 3)
		expect(c:Get("a")).toBe(10)
		expect(c:Get("b")).toBeNil()
		expect(c:Size()).toBe(2)
	end)

	it("expires entries after the default ttl", function()
		local c, advance = clockCache({ capacity = 5, ttl = 10 })
		c:Set("a", 1)
		advance(9.9)
		expect(c:Get("a")).toBe(1)
		advance(0.1)
		expect(c:Get("a")).toBeNil()
		expect(c:Size()).toBe(0)
	end)

	it("per-entry ttl overrides the default", function()
		local c, advance = clockCache({ capacity = 5 })
		c:Set("short", 1, 1)
		c:Set("forever", 2)
		advance(100)
		expect(c:Has("short")).toBe(false)
		expect(c:Has("forever")).toBe(true)
	end)

	it("Prune removes expired entries in bulk", function()
		local c, advance = clockCache({ capacity = 5, ttl = 1 })
		c:Set("a", 1)
		c:Set("b", 2)
		c:Set("c", 3, 100)
		advance(2)
		expect(c:Size()).toBe(3)
		expect(c:Prune()).toBe(2)
		expect(c:Keys()).toEqual({ "c" })
	end)

	it("GetOrSet calls the factory only on a miss", function()
		local c = Cache.new({ capacity = 5 })
		local calls = 0
		local function factory(key)
			calls += 1
			return key .. "!"
		end
		expect(c:GetOrSet("x", factory)).toBe("x!")
		expect(c:GetOrSet("x", factory)).toBe("x!")
		expect(calls).toBe(1)
	end)

	it("Delete, Set nil and Clear", function()
		local reasons = {}
		local c = Cache.new({
			capacity = 5,
			onEvict = function(_, _, reason)
				table.insert(reasons, reason)
			end,
		})
		c:Set("a", 1)
		c:Set("b", 2)
		c:Set("c", 3)
		expect(c:Delete("a")).toBe(true)
		expect(c:Delete("a")).toBe(false)
		c:Set("b", nil)
		c:Clear()
		expect(c:Size()).toBe(0)
		expect(reasons).toEqual({ "deleted", "deleted", "cleared" })
	end)

	it("stores false as a value", function()
		local c = Cache.new({ capacity = 1 })
		c:Set("flag", false)
		expect(c:Get("flag")).toBe(false)
		expect(c:Has("flag")).toBe(true)
	end)

	it("validates options", function()
		expect(function()
			Cache.new({ capacity = 0 })
		end).toThrow("capacity")
		expect(function()
			Cache.new({ capacity = 1.5 })
		end).toThrow("capacity")
		expect(function()
			Cache.new({ capacity = 1, ttl = 0 })
		end).toThrow("ttl")
		expect(function()
			Cache.new({ capacity = 1 }):Set(nil, 1)
		end).toThrow("key cannot be nil")
	end)
end)

return nil
