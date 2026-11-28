local h = require("./harness")
local describe, it, expect = h.describe, h.it, h.expect

local Profiler = require("../src/Profiler")

-- A clock the test advances by hand, so durations are exact.
local function fakeClock()
	local now = 0
	return function()
		return now
	end, function(dt: number)
		now += dt
	end
end

describe("Profiler", function()
	it("Start/stop records elapsed time", function()
		local clock, advance = fakeClock()
		local p = Profiler.new({ clock = clock })
		local stop = p:Start("work")
		advance(0.25)
		expect(stop()).toBe(0.25)
		local s = p:Stats("work") :: any
		expect(s.count).toBe(1)
		expect(s.total).toBe(0.25)
	end)

	it("a timer cannot be stopped twice", function()
		local p = Profiler.new()
		local stop = p:Start("x")
		stop()
		expect(stop).toThrow("already stopped")
	end)

	it("Measure returns results and records duration", function()
		local clock, advance = fakeClock()
		local p = Profiler.new({ clock = clock })
		local a, b = p:Measure("sum", function(x, y)
			advance(1)
			return x + y, "done"
		end, 2, 3)
		expect(a).toBe(5)
		expect(b).toBe("done")
		expect((p:Stats("sum") :: any).total).toBe(1)
	end)

	it("Measure records and re-raises errors", function()
		local p = Profiler.new()
		expect(function()
			p:Measure("bad", function()
				error("nope")
			end)
		end).toThrow("nope")
		expect((p:Stats("bad") :: any).count).toBe(1)
	end)

	it("computes min, max, mean and percentiles", function()
		local p = Profiler.new()
		for i = 1, 100 do
			p:Record("r", i)
		end
		local s = p:Stats("r") :: any
		expect(s.count).toBe(100)
		expect(s.min).toBe(1)
		expect(s.max).toBe(100)
		expect(s.mean).toBe(50.5)
		expect(s.p50).toBe(50)
		expect(s.p95).toBe(95)
	end)

	it("percentiles use only the most recent maxSamples", function()
		local p = Profiler.new({ maxSamples = 3 })
		for _, v in { 100, 100, 100, 1, 2, 3 } do
			p:Record("r", v)
		end
		local s = p:Stats("r") :: any
		expect(s.count).toBe(6)
		expect(s.max).toBe(100)
		expect(s.p95).toBe(3)
	end)

	it("All sorts by total and Report includes every label", function()
		local p = Profiler.new()
		p:Record("small", 0.001)
		p:Record("big", 0.5)
		local all = p:All()
		expect(all[1].label).toBe("big")
		local report = p:Report()
		expect(report).toContain("big")
		expect(report).toContain("small")
		expect(report).toContain("500.000")
	end)

	it("Reset clears one label or all", function()
		local p = Profiler.new()
		p:Record("a", 1)
		p:Record("b", 1)
		p:Reset("a")
		expect(p:Stats("a")).toBeNil()
		expect(p:Stats("b")).toBeTruthy()
		p:Reset()
		expect(#p:All()).toBe(0)
	end)

	it("benchmark runs warmup plus timed iterations", function()
		local calls = 0
		local clock, advance = fakeClock()
		local s = Profiler.benchmark(function()
			calls += 1
			advance(0.002)
		end, { iterations = 10, warmup = 5, clock = clock })
		expect(calls).toBe(15)
		expect(s.count).toBe(10)
		expect(s.mean).toBeCloseTo(0.002)
	end)

	it("heapDelta reports allocation and passes results through", function()
		local kb, value = Profiler.heapDelta(function()
			local t = table.create(10000, 0)
			return #t
		end)
		expect(value).toBe(10000)
		expect(type(kb)).toBe("number")
	end)
end)

return nil
