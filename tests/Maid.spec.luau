local h = require("./harness")
local describe, it, expect = h.describe, h.it, h.expect

local Maid = require("../src/Maid")
local Signal = require("../src/Signal")
local Task = require("../src/Task")

local function destroyable(log: { string }, name: string)
	return {
		Destroy = function()
			table.insert(log, name)
		end,
	}
end

describe("Maid", function()
	it("cleans functions, Destroy and Disconnect objects in reverse order", function()
		local maid = Maid.new()
		local log = {}
		maid:Add(function()
			table.insert(log, "fn")
		end)
		maid:Add(destroyable(log, "destroy"))
		maid:Add({
			Disconnect = function()
				table.insert(log, "disconnect")
			end,
		})
		maid:Clean()
		expect(log).toEqual({ "disconnect", "destroy", "fn" })
		expect(maid:Count()).toBe(0)
	end)

	it("uses a custom method name", function()
		local maid = Maid.new()
		local cancelled = false
		local tween = {
			Cancel = function()
				cancelled = true
			end,
		}
		maid:Add(tween, "Cancel")
		maid:Clean()
		expect(cancelled).toBe(true)
	end)

	it("returns the added item", function()
		local maid = Maid.new()
		local item = destroyable({}, "x")
		expect(maid:Add(item)).toBe(item)
	end)

	it("cancels tracked threads", function()
		local maid = Maid.new()
		local finished = false
		maid:Add(Task.delay(0.02, function()
			finished = true
		end))
		maid:Clean()
		Task.wait(0.04)
		expect(finished).toBe(false)
	end)

	it("tolerates dead threads and a thread cleaning its own maid", function()
		local maid = Maid.new()
		local dead = Task.spawn(function() end)
		maid:Add(dead)
		local selfThread = Task.spawn(function()
			maid:Add(coroutine.running())
			maid:Clean()
		end)
		expect(coroutine.status(selfThread)).toBe("dead")
		expect(maid:Count()).toBe(0)
	end)

	it("disconnects signal connections made with Connect", function()
		local maid = Maid.new()
		local s = Signal.new()
		local calls = 0
		maid:Connect(s, function()
			calls += 1
		end)
		s:Fire()
		maid:Clean()
		s:Fire()
		expect(calls).toBe(1)
	end)

	it("Set replaces and cleans the previous item in a slot", function()
		local maid = Maid.new()
		local log = {}
		maid:Set("effect", destroyable(log, "first"))
		maid:Set("effect", destroyable(log, "second"))
		expect(log).toEqual({ "first" })
		expect(maid:Count()).toBe(1)
		maid:Set("effect", nil)
		expect(log).toEqual({ "first", "second" })
		expect(maid:Get("effect")).toBeNil()
	end)

	it("Remove cleans one item and reports whether it was tracked", function()
		local maid = Maid.new()
		local log = {}
		local item = maid:Add(destroyable(log, "a"))
		expect(maid:Remove(item)).toBe(true)
		expect(maid:Remove(item)).toBe(false)
		expect(log).toEqual({ "a" })
	end)

	it("keeps cleaning after an error and re-raises the first one", function()
		local maid = Maid.new()
		local log = {}
		maid:Add(destroyable(log, "survivor"))
		maid:Add(function()
			error("cleanup exploded")
		end)
		expect(function()
			maid:Clean()
		end).toThrow("cleanup exploded")
		expect(log).toEqual({ "survivor" })
		expect(maid:Count()).toBe(0)
	end)

	it("cleans items added during cleanup", function()
		local maid = Maid.new()
		local log = {}
		maid:Add(function()
			maid:Add(destroyable(log, "late"))
		end)
		maid:Clean()
		expect(log).toEqual({ "late" })
	end)

	it("Extend creates a child maid cleaned with the parent", function()
		local parent = Maid.new()
		local child = parent:Extend()
		local log = {}
		child:Add(destroyable(log, "child item"))
		parent:Destroy()
		expect(log).toEqual({ "child item" })
		expect(Maid.is(child)).toBe(true)
	end)

	it("rejects values it cannot clean", function()
		local maid = Maid.new()
		expect(function()
			maid:Add(42 :: any)
		end).toThrow("cannot clean")
		expect(function()
			maid:Add({} :: any)
		end).toThrow("cannot clean")
		expect(function()
			maid:Add({}, "Missing")
		end).toThrow("no method")
	end)

	it("can be reused after Clean", function()
		local maid = Maid.new()
		local log = {}
		maid:Add(destroyable(log, "1"))
		maid:Clean()
		maid:Add(destroyable(log, "2"))
		maid:Clean()
		expect(log).toEqual({ "1", "2" })
	end)
end)

return nil
