local h = require("./harness")
local describe, it, expect = h.describe, h.it, h.expect

local Toolkit = require("../src")

describe("init", function()
	it("exports every module and a version", function()
		for _, name in
			{
				"Cache",
				"Logger",
				"Maid",
				"Pool",
				"Profiler",
				"Scheduler",
				"Signal",
				"StateMachine",
				"TableUtil",
				"Validate",
			}
		do
			expect(type(Toolkit[name])).toBe("table")
		end
		expect(Toolkit.version).toBe("0.1.0")
	end)

	it("modules work together: Maid cleans a Signal connection and a Scheduler job", function()
		local maid = Toolkit.Maid.new()
		local signal = maid:Add(Toolkit.Signal.new())
		local calls = 0
		maid:Connect(signal, function()
			calls += 1
		end)
		local job = maid:Add(Toolkit.Scheduler.every(60, function() end))
		signal:Fire()
		maid:Destroy()
		signal:Fire()
		expect(calls).toBe(1)
		expect(job.Running).toBe(false)
	end)
end)

return nil
