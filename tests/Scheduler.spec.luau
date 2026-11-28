local h = require("./harness")
local describe, it, expect = h.describe, h.it, h.expect

local Scheduler = require("../src/Scheduler")
local Task = require("../src/Task")

describe("Scheduler.every", function()
	it("runs repeatedly until cancelled", function()
		local calls = 0
		local job = Scheduler.every(0.01, function()
			calls += 1
		end)
		Task.wait(0.065)
		job:Cancel()
		local atCancel = calls
		expect(atCancel >= 3).toBe(true)
		Task.wait(0.03)
		expect(calls).toBe(atCancel)
		expect(job.Running).toBe(false)
	end)

	it("immediate runs the first call synchronously", function()
		local calls = 0
		local job = Scheduler.every(1, function()
			calls += 1
		end, { immediate = true })
		expect(calls).toBe(1)
		job:Cancel()
	end)

	it("keeps running after the job errors", function()
		local original = Scheduler.onError
		local errors = 0
		local lastTrace
		Scheduler.onError = function(_, traceback)
			errors += 1
			lastTrace = traceback
		end
		local calls = 0
		local job = Scheduler.every(0.01, function()
			calls += 1
			error("tick failed")
		end)
		Task.wait(0.045)
		job:Cancel()
		Scheduler.onError = original
		expect(calls >= 2).toBe(true)
		expect(errors).toBe(calls)
		expect(type(lastTrace)).toBe("string")
	end)

	it("can be cancelled from inside the job", function()
		local calls = 0
		local job
		job = Scheduler.every(0.01, function()
			calls += 1
			job:Cancel()
		end)
		Task.wait(0.05)
		expect(calls).toBe(1)
	end)
end)

describe("Scheduler.debounce", function()
	it("calls once with the latest arguments after calls stop", function()
		local received = {}
		local debounced = Scheduler.debounce(function(v)
			table.insert(received, v)
		end, 0.02)
		debounced(1)
		debounced(2)
		debounced(3)
		expect(#received).toBe(0)
		Task.wait(0.04)
		expect(received).toEqual({ 3 })
	end)

	it("cancel drops the pending call", function()
		local called = false
		local debounced, cancel = Scheduler.debounce(function()
			called = true
		end, 0.01)
		debounced()
		cancel()
		Task.wait(0.03)
		expect(called).toBe(false)
	end)
end)

describe("Scheduler.throttle", function()
	it("allows one call per interval (leading edge)", function()
		local now = 0
		local calls = 0
		local throttled = Scheduler.throttle(
			function(x)
				calls += 1
				return x * 2
			end,
			1,
			function()
				return now
			end
		)
		expect(throttled(5)).toBe(10)
		expect(throttled(6)).toBeNil()
		now = 0.99
		throttled(7)
		now = 1
		expect(throttled(8)).toBe(16)
		expect(calls).toBe(2)
	end)
end)

describe("Scheduler.retry", function()
	it("returns results once fn succeeds", function()
		local attempts = 0
		local ok, value = Scheduler.retry(function(x)
			attempts += 1
			if attempts < 3 then
				error("flaky")
			end
			return x
		end, { attempts = 5 }, "payload")
		expect(ok).toBe(true)
		expect(value).toBe("payload")
		expect(attempts).toBe(3)
	end)

	it("returns false and the last error when attempts run out", function()
		local attempts = 0
		local ok, err = Scheduler.retry(function()
			attempts += 1
			error(`fail {attempts}`, 0)
		end, { attempts = 2 })
		expect(ok).toBe(false)
		expect(err).toBe("fail 2")
		expect(attempts).toBe(2)
	end)

	it("stops early when shouldRetry returns false", function()
		local attempts = 0
		local ok = Scheduler.retry(function()
			attempts += 1
			error("fatal", 0)
		end, {
			attempts = 10,
			shouldRetry = function(err)
				return err ~= "fatal"
			end,
		})
		expect(ok).toBe(false)
		expect(attempts).toBe(1)
	end)

	it("waits with exponential backoff between attempts", function()
		local started = os.clock()
		Scheduler.retry(function()
			error("x")
		end, { attempts = 3, delay = 0.01, backoff = 2 })
		-- waits 0.01 + 0.02
		expect(os.clock() - started >= 0.028).toBe(true)
	end)
end)

describe("Scheduler.timeout", function()
	it("returns results of a function that finishes in time", function()
		local ok, a, b = Scheduler.timeout(1, function(x)
			Task.wait(0.01)
			return x, "late"
		end, "early")
		expect(ok).toBe(true)
		expect(a).toBe("early")
		expect(b).toBe("late")
	end)

	it("handles functions that never yield", function()
		local ok, v = Scheduler.timeout(1, function()
			return 42
		end)
		expect(ok).toBe(true)
		expect(v).toBe(42)
	end)

	it("returns false, 'timed out' and cancels the worker", function()
		local finished = false
		local ok, err = Scheduler.timeout(0.01, function()
			Task.wait(0.05)
			finished = true
		end)
		expect(ok).toBe(false)
		expect(err).toBe("timed out")
		Task.wait(0.06)
		expect(finished).toBe(false)
	end)

	it("returns false and the error when fn errors", function()
		local ok, err = Scheduler.timeout(1, function()
			error("broken", 0)
		end)
		expect(ok).toBe(false)
		expect(err).toBe("broken")
	end)
end)

return nil
