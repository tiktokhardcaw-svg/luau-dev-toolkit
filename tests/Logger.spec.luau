local h = require("./harness")
local describe, it, expect = h.describe, h.it, h.expect

local Logger = require("../src/Logger")

local function memoryLogger(level: string?)
	local sink, records = Logger.memorySink()
	return Logger.new("Test", { level = level :: any, sinks = { sink } }), records
end

describe("Logger", function()
	it("emits structured records", function()
		local log, records = memoryLogger()
		log:Info("hello", { user = "a" })
		expect(#records).toBe(1)
		local r = records[1]
		expect(r.level).toBe("INFO")
		expect(r.logger).toBe("Test")
		expect(r.message).toBe("hello")
		expect(r.fields).toEqual({ user = "a" })
		expect(type(r.time)).toBe("number")
	end)

	it("filters by level", function()
		local log, records = memoryLogger("Warn")
		log:Debug("d")
		log:Info("i")
		log:Warn("w")
		log:Error("e")
		expect(#records).toBe(2)
		expect(log:IsEnabled("Info")).toBe(false)
		log:SetLevel("Debug")
		log:Debug("d2")
		expect(#records).toBe(3)
		log:SetLevel("None")
		log:Error("silent")
		expect(#records).toBe(3)
	end)

	it("rejects unknown levels", function()
		expect(function()
			Logger.new("x", { level = "Verbose" :: any })
		end).toThrow("unknown level")
	end)

	it("child loggers extend name and fields without leaking back", function()
		local log, records = memoryLogger()
		local base = Logger.new("Svc", { sinks = log._sinks, fields = { region = "eu" } })
		local child = base:Child("Player", { userId = 1 })
		child:Info("joined", { userId = 2, extra = true })
		base:Info("plain")
		expect(records[1].logger).toBe("Svc.Player")
		expect(records[1].fields).toEqual({ region = "eu", userId = 2, extra = true })
		expect(records[2].fields).toEqual({ region = "eu" })
	end)

	it("format produces one sorted line", function()
		local line = Logger.format({
			level = "WARN",
			severity = 30,
			logger = "Shop",
			message = "low stock",
			fields = { item = "Sword", count = 2, tags = { "a" } },
			time = 0,
		})
		expect(line).toBe('[WARN] Shop: low stock count=2 item="Sword" tags={ "a", }')
	end)

	it("a failing sink does not break logging or other sinks", function()
		local original = Logger.onSinkError
		local sinkErrors = 0
		Logger.onSinkError = function()
			sinkErrors += 1
		end
		local sink, records = Logger.memorySink()
		local log = Logger.new("x", {
			sinks = {
				function()
					error("sink down")
				end,
				sink,
			},
		})
		log:Info("still works")
		Logger.onSinkError = original
		expect(sinkErrors).toBe(1)
		expect(#records).toBe(1)
	end)

	it("memorySink drops oldest records beyond its limit", function()
		local sink, records = Logger.memorySink(2)
		local log = Logger.new("x", { sinks = { sink } })
		log:Info("1")
		log:Info("2")
		log:Info("3")
		expect(#records).toBe(2)
		expect(records[1].message).toBe("2")
	end)
end)

describe("Logger.inspect", function()
	it("renders primitives", function()
		expect(Logger.inspect("a\n")).toBe('"a\\\n"')
		expect(Logger.inspect(1)).toBe("1")
		expect(Logger.inspect(nil)).toBe("nil")
		expect(Logger.inspect({})).toBe("{}")
	end)

	it("renders tables with sorted keys and array items", function()
		-- selene: allow(mixed_table)
		local out = Logger.inspect({ 10, 20, b = true, a = "x", ["two words"] = 1 })
		expect(out).toBe('{\n  10,\n  20,\n  a = "x",\n  b = true,\n  ["two words"] = 1,\n}')
	end)

	it("marks cycles and respects maxDepth", function()
		local t: any = { child = { deeper = { 1 } } }
		t.self = t
		expect(Logger.inspect(t)).toContain("self = <cycle>")
		expect(Logger.inspect(t, 1)).toContain("child = {...}")
	end)

	it("prints shared (non-cyclic) references fully each time", function()
		local shared = { 1 }
		local out = Logger.inspect({ a = shared, b = shared })
		expect(out).toBe("{\n  a = {\n    1,\n  },\n  b = {\n    1,\n  },\n}")
	end)
end)

return nil
