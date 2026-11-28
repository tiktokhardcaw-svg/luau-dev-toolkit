local h = require("./harness")
local describe, it, expect = h.describe, h.it, h.expect

local Signal = require("../src/Signal")
local Task = require("../src/Task")

describe("Signal", function()
	it("passes all arguments to handlers, including nils", function()
		local s = Signal.new()
		local got
		s:Connect(function(...)
			got = table.pack(...)
		end)
		s:Fire(1, nil, "x")
		expect(got.n).toBe(3)
		expect(got[1]).toBe(1)
		expect(got[2]).toBeNil()
		expect(got[3]).toBe("x")
	end)

	it("calls handlers in connection order", function()
		local s = Signal.new()
		local order = {}
		for i = 1, 3 do
			s:Connect(function()
				table.insert(order, i)
			end)
		end
		s:Fire()
		expect(order).toEqual({ 1, 2, 3 })
	end)

	it("stops calling a disconnected handler and Disconnect is idempotent", function()
		local s = Signal.new()
		local calls = 0
		local c = s:Connect(function()
			calls += 1
		end)
		s:Fire()
		c:Disconnect()
		c:Disconnect()
		s:Fire()
		expect(calls).toBe(1)
		expect(c.Connected).toBe(false)
		expect(s:ConnectionCount()).toBe(0)
	end)

	it("Once fires exactly once", function()
		local s = Signal.new()
		local calls = 0
		s:Once(function()
			calls += 1
		end)
		s:Fire()
		s:Fire()
		expect(calls).toBe(1)
	end)

	it("is safe when a handler disconnects a later handler mid-fire", function()
		local s = Signal.new()
		local secondCalled = false
		local second
		s:Connect(function()
			second:Disconnect()
		end)
		second = s:Connect(function()
			secondCalled = true
		end)
		s:Fire()
		expect(secondCalled).toBe(false)
	end)

	it("does not call handlers connected during the same fire", function()
		local s = Signal.new()
		local lateCalls = 0
		s:Once(function()
			s:Connect(function()
				lateCalls += 1
			end)
		end)
		s:Fire()
		expect(lateCalls).toBe(0)
		s:Fire()
		expect(lateCalls).toBe(1)
	end)

	it("keeps running other handlers when one errors", function()
		local s = Signal.new()
		local reported, reportedTrace
		local original = Signal.onError
		Signal.onError = function(message, traceback)
			reported = message
			reportedTrace = traceback
		end
		local ranAfter = false
		s:Connect(function()
			error("handler failed")
		end)
		s:Connect(function()
			ranAfter = true
		end)
		s:Fire()
		Signal.onError = original
		expect(ranAfter).toBe(true)
		expect(tostring(reported)).toContain("handler failed")
		expect(type(reportedTrace)).toBe("string")
	end)

	it("lets a yielding handler not block the others", function()
		local s = Signal.new()
		local order = {}
		s:Connect(function()
			Task.wait(0.02)
			table.insert(order, "slow")
		end)
		s:Connect(function()
			table.insert(order, "fast")
		end)
		s:Fire()
		expect(order).toEqual({ "fast" })
		Task.wait(0.05)
		expect(order).toEqual({ "fast", "slow" })
	end)

	it("Wait returns the fired arguments", function()
		local s = Signal.new()
		Task.delay(0.01, function()
			s:Fire("a", 2)
		end)
		local a, b = s:Wait()
		expect(a).toBe("a")
		expect(b).toBe(2)
		expect(s:ConnectionCount()).toBe(0)
	end)

	it("Wait with a timeout returns nothing when it expires", function()
		local s = Signal.new()
		local result = table.pack(s:Wait(0.02))
		expect(result.n).toBe(0)
		expect(s:ConnectionCount()).toBe(0)
	end)

	it("FireDeferred runs handlers later", function()
		local s = Signal.new()
		local called = false
		s:Connect(function()
			called = true
		end)
		s:FireDeferred()
		expect(called).toBe(false)
		Task.wait()
		expect(called).toBe(true)
	end)

	it("DisconnectAll removes every handler", function()
		local s = Signal.new()
		local a = s:Connect(function() end)
		local b = s:Connect(function() end)
		s:DisconnectAll()
		expect(a.Connected).toBe(false)
		expect(b.Connected).toBe(false)
		expect(s:ConnectionCount()).toBe(0)
	end)

	it("rejects non-function handlers and identifies signals", function()
		local s = Signal.new()
		expect(function()
			s:Connect(nil :: any)
		end).toThrow("expects a function")
		expect(Signal.is(s)).toBe(true)
		expect(Signal.is({})).toBe(false)
	end)
end)

return nil
