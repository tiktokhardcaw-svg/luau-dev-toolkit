local h = require("./harness")
local describe, it, expect = h.describe, h.it, h.expect

local Pool = require("../src/Pool")

local function counterPool(extra: { [string]: any }?)
	local options = {
		create = function()
			return { value = 0 }
		end,
	}
	for k, v in extra or {} do
		options[k] = v
	end
	return Pool.new(options :: any)
end

describe("Pool", function()
	it("reuses released objects", function()
		local pool = counterPool()
		local a = pool:Acquire()
		pool:Release(a)
		local b = pool:Acquire()
		expect(b).toBe(a)
		expect(pool:Stats()).toEqual({ idle = 0, inUse = 1, created = 1 })
	end)

	it("creates new objects when empty", function()
		local pool = counterPool()
		local a, b = pool:Acquire(), pool:Acquire()
		expect(a == b).toBe(false)
		expect(pool:Stats().created).toBe(2)
	end)

	it("resets objects on release", function()
		local pool = counterPool({
			reset = function(obj)
				obj.value = 0
			end,
		})
		local a = pool:Acquire()
		a.value = 99
		pool:Release(a)
		expect(pool:Acquire().value).toBe(0)
	end)

	it("rejects double release and foreign objects", function()
		local pool = counterPool()
		local a = pool:Acquire()
		pool:Release(a)
		expect(function()
			pool:Release(a)
		end).toThrow("not checked out")
		expect(function()
			pool:Release({})
		end).toThrow("not checked out")
	end)

	it("drops and destroys objects beyond maxSize", function()
		local destroyed = 0
		local pool = counterPool({
			maxSize = 1,
			destroy = function()
				destroyed += 1
			end,
		})
		local a, b = pool:Acquire(), pool:Acquire()
		pool:Release(a)
		pool:Release(b)
		expect(pool:Stats().idle).toBe(1)
		expect(destroyed).toBe(1)
	end)

	it("prewarms up to maxSize and Clear destroys idle objects", function()
		local destroyed = 0
		local pool = counterPool({
			maxSize = 3,
			destroy = function()
				destroyed += 1
			end,
		})
		pool:Prewarm(10)
		expect(pool:Stats()).toEqual({ idle = 3, inUse = 0, created = 3 })
		pool:Clear()
		expect(destroyed).toBe(3)
		expect(pool:Stats().idle).toBe(0)
	end)

	it("validates options", function()
		expect(function()
			Pool.new({} :: any)
		end).toThrow("create")
		expect(function()
			Pool.new({ create = function() end, maxSize = -1 })
		end).toThrow("maxSize")
	end)
end)

return nil
