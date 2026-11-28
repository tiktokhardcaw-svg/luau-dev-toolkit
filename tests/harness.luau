--[[
	Minimal test harness: describe / it / expect.
	Spec files register tests through this module; tests/run.luau executes them.
]]

local TableUtil = require("../src/TableUtil")
local Logger = require("../src/Logger")

local harness = {
	tests = {} :: { { name: string, fn: () -> () } },
}

local prefix: { string } = {}

function harness.describe(name: string, body: () -> ())
	table.insert(prefix, name)
	body()
	table.remove(prefix)
end

function harness.it(name: string, fn: () -> ())
	local full = table.concat(prefix, " > ")
	table.insert(harness.tests, { name = if full ~= "" then `{full} > {name}` else name, fn = fn })
end

local function show(value: any): string
	return Logger.inspect(value, 3)
end

local function fail(message: string)
	error(message, 3)
end

function harness.expect(actual: any)
	local e = {}

	function e.toBe(expected: any)
		if actual ~= expected then
			fail(`expected {show(actual)} to be {show(expected)}`)
		end
	end

	function e.toEqual(expected: any)
		if not TableUtil.deepEqual(actual, expected) then
			fail(`expected {show(actual)}\n   to deep-equal {show(expected)}`)
		end
	end

	function e.toBeNil()
		if actual ~= nil then
			fail(`expected {show(actual)} to be nil`)
		end
	end

	function e.toBeTruthy()
		if not actual then
			fail(`expected {show(actual)} to be truthy`)
		end
	end

	function e.toBeFalsy()
		if actual then
			fail(`expected {show(actual)} to be falsy`)
		end
	end

	function e.toBeCloseTo(expected: number, tolerance: number?)
		local tol = tolerance or 1e-6
		if type(actual) ~= "number" or math.abs(actual - expected) > tol then
			fail(`expected {show(actual)} to be within {tol} of {expected}`)
		end
	end

	function e.toBeGreaterThan(expected: number)
		if not (actual > expected) then
			fail(`expected {show(actual)} > {expected}`)
		end
	end

	function e.toBeLessThan(expected: number)
		if not (actual < expected) then
			fail(`expected {show(actual)} < {expected}`)
		end
	end

	function e.toContain(substring: string)
		if type(actual) ~= "string" or not string.find(actual, substring, 1, true) then
			fail(`expected {show(actual)} to contain {show(substring)}`)
		end
	end

	-- `actual` must be a function; optional `pattern` is a plain substring of the error.
	function e.toThrow(substring: string?)
		local ok, err = pcall(actual)
		if ok then
			fail("expected function to throw")
		end
		if substring and not string.find(tostring(err), substring, 1, true) then
			fail(`expected error containing {show(substring)}, got {show(tostring(err))}`)
		end
	end

	return e
end

return harness
