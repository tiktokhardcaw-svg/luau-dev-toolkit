local h = require("./harness")
local describe, it, expect = h.describe, h.it, h.expect

local V = require("../src/Validate")

local function errorOf(validator, value): string?
	local _, err = validator:Check(value)
	return err
end

describe("Validate primitives", function()
	it("string with length and pattern", function()
		local name = V.string({ min = 2, max = 5, pattern = "%a+" })
		expect((name:Check("abc"))).toBe(true)
		expect(errorOf(name, 5)).toBe("value: expected string, got 5")
		expect(errorOf(name, "a")).toContain("at least 2")
		expect(errorOf(name, "abcdef")).toContain("at most 5")
		expect(errorOf(name, "ab1")).toContain("pattern")
	end)

	it("number rejects NaN and infinity by default", function()
		local n = V.number()
		expect((n:Check(1.5))).toBe(true)
		expect(errorOf(n, 0 / 0)).toContain("NaN")
		expect(errorOf(n, math.huge)).toContain("finite")
		expect((V.number({ allowInfinite = true }):Check(-math.huge))).toBe(true)
		expect(errorOf(V.number({ allowInfinite = true }), 0 / 0)).toContain("NaN")
	end)

	it("number bounds and integer", function()
		local level = V.integer({ min = 1, max = 10 })
		expect((level:Check(5))).toBe(true)
		expect(errorOf(level, 2.5)).toBe("value: expected integer, got 2.5")
		expect(errorOf(level, 0)).toContain(">= 1")
		expect(errorOf(level, 11)).toContain("<= 10")
	end)

	it("boolean, any, typeof, literal", function()
		expect((V.boolean():Check(false))).toBe(true)
		expect(errorOf(V.boolean(), "true")).toContain("expected boolean")
		expect((V.any():Check(0))).toBe(true)
		expect(errorOf(V.any(), nil)).toContain("got nil")
		expect((V.typeof("function"):Check(print))).toBe(true)
		local mode = V.literal("easy", "hard")
		expect((mode:Check("hard"))).toBe(true)
		expect(errorOf(mode, "medium")).toBe('value: expected "easy" | "hard", got "medium"')
	end)
end)

describe("Validate composites", function()
	it("optional accepts nil", function()
		local v = V.optional(V.number())
		expect((v:Check(nil))).toBe(true)
		expect((v:Check(1))).toBe(true)
		expect((v:Check("1"))).toBe(false)
	end)

	it("array requires a proper sequence and reports the index", function()
		local list = V.array(V.number(), { min = 1, max = 3 })
		expect((list:Check({ 1, 2 }))).toBe(true)
		expect(errorOf(list, { 1, "two" })).toBe('value[2]: expected number, got "two"')
		-- selene: allow(mixed_table)
		expect(errorOf(list, { 1, x = 2 })).toContain("found key")
		expect(errorOf(list, { [1] = 1, [3] = 3 })).toBeTruthy()
		expect(errorOf(list, {})).toContain("at least 1")
		expect(errorOf(list, { 1, 2, 3, 4 })).toContain("at most 3")
		expect(errorOf(list, "nope")).toContain("expected array")
	end)

	it("map checks keys and values", function()
		local scores = V.map(V.string(), V.number())
		expect((scores:Check({ alice = 1, bob = 2 }))).toBe(true)
		expect(errorOf(scores, { alice = "high" })).toBe('value["alice"]: expected number, got "high"')
		expect(errorOf(scores, { [1] = 1 })).toContain("key")
	end)

	it("shape reports nested paths", function()
		local player = V.shape({
			name = V.string(),
			stats = V.shape({ level = V.integer() }),
		})
		expect((player:Check({ name = "a", stats = { level = 3 } }))).toBe(true)
		expect(errorOf(player, { name = "a", stats = { level = "3" } })).toBe(
			'value.stats.level: expected number, got "3"'
		)
		expect(errorOf(player, { name = "a" })).toBe("value.stats: expected table, got nil")
	end)

	it("strict shape rejects unknown keys", function()
		local shape = V.shape({ id = V.number() }, { strict = true })
		expect((shape:Check({ id = 1 }))).toBe(true)
		expect(errorOf(shape, { id = 1, admin = true })).toBe('value: unexpected key "admin"')
		expect((V.shape({ id = V.number() }):Check({ id = 1, extra = true }))).toBe(true)
	end)

	it("union passes if any member passes", function()
		local idOrName = V.union(V.number(), V.string())
		expect((idOrName:Check(1))).toBe(true)
		expect((idOrName:Check("x"))).toBe(true)
		expect(errorOf(idOrName, true)).toContain("no union member matched")
	end)

	it("refine adds a custom rule", function()
		local even = V.refine(V.integer(), function(n)
			return n % 2 == 0
		end, "must be even")
		expect((even:Check(4))).toBe(true)
		expect(errorOf(even, 3)).toBe("value: must be even")
		expect(errorOf(even, "4")).toContain("expected number")
	end)

	it("Assert raises the message", function()
		expect(function()
			V.number():Assert("x")
		end).toThrow('expected number, got "x"')
	end)

	it("args validates argument lists", function()
		local check = V.args(V.string(), V.optional(V.number()))
		expect((check("buy"))).toBe(true)
		expect((check("buy", 2))).toBe(true)
		local ok, err = check(1)
		expect(ok).toBe(false)
		expect(err).toBe("argument #1: expected string, got 1")
		local ok2, err2 = check("buy", 2, "extra")
		expect(ok2).toBe(false)
		expect(err2).toContain("at most 2 arguments")
	end)

	it("rejects non-validators when building", function()
		expect(function()
			V.array("number" :: any)
		end).toThrow("expected a validator")
		expect(function()
			V.shape({ x = 1 :: any })
		end).toThrow("expected a validator")
	end)
end)

return nil
