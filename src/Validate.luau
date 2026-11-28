--[[
	Validate

	Composable runtime type checks with readable error paths. Built for
	untrusted input such as RemoteEvent arguments, DataStore records and
	config files.

		local V = Validate
		local Player = V.shape({
			name = V.string({ min = 1, max = 20 }),
			level = V.number({ integer = true, min = 1 }),
			tags = V.optional(V.array(V.string())),
		})

		local ok, err = Player:Check(data)
		-- err: 'value.level: expected integer, got 2.5'

	Numbers reject NaN and +/-inf by default; pass `allowInfinite = true` to
	accept infinities. NaN is always rejected.
]]

export type Validator = {
	Check: (self: Validator, value: any) -> (boolean, string?),
	Assert: (self: Validator, value: any) -> (),
	_check: (value: any, path: string) -> string?,
}

local Validator = {}
Validator.__index = Validator

--[[
	Returns `true` if `value` passes, or `false, message`.
]]
function Validator:Check(value: any): (boolean, string?)
	local err = self._check(value, "value")
	if err then
		return false, err
	end
	return true, nil
end

--[[
	Errors with the validation message if `value` does not pass.
]]
function Validator:Assert(value: any)
	local err = self._check(value, "value")
	if err then
		error(err, 2)
	end
end

local Validate = {}

local function make(check: (any, string) -> string?): Validator
	return setmetatable({ _check = check }, Validator) :: any
end

local function describe(value: any): string
	local kind = typeof(value)
	if kind == "number" then
		return tostring(value)
	elseif kind == "string" then
		return string.format("%q", if #value > 40 then value:sub(1, 40) .. "..." else value)
	end
	return kind
end

local function expected(path: string, what: string, value: any): string
	return `{path}: expected {what}, got {describe(value)}`
end

local function assertValidator(v: any, where: string)
	assert(type(v) == "table" and getmetatable(v) == Validator, `Validate.{where}: expected a validator`)
end

function Validate.is(value: any): boolean
	return type(value) == "table" and getmetatable(value) == Validator
end

--[[
	Accepts anything except nil.
]]
function Validate.any(): Validator
	return make(function(value, path)
		if value == nil then
			return `{path}: expected a value, got nil`
		end
		return nil
	end)
end

--[[
	Options: min / max (length in bytes), pattern (Lua pattern the whole string must match).
]]
function Validate.string(options: { min: number?, max: number?, pattern: string? }?): Validator
	local opts = options or {}
	return make(function(value, path)
		if type(value) ~= "string" then
			return expected(path, "string", value)
		end
		if opts.min and #value < opts.min then
			return `{path}: expected at least {opts.min} characters, got {#value}`
		end
		if opts.max and #value > opts.max then
			return `{path}: expected at most {opts.max} characters, got {#value}`
		end
		if opts.pattern and not string.match(value, "^" .. opts.pattern .. "$") then
			return `{path}: does not match pattern {opts.pattern}`
		end
		return nil
	end)
end

--[[
	Options: min, max, integer, allowInfinite.
]]
function Validate.number(
	options: { min: number?, max: number?, integer: boolean?, allowInfinite: boolean? }?
): Validator
	local opts = options or {}
	return make(function(value, path)
		if type(value) ~= "number" then
			return expected(path, "number", value)
		end
		if value ~= value then
			return `{path}: expected number, got NaN`
		end
		if not opts.allowInfinite and (value == math.huge or value == -math.huge) then
			return expected(path, "finite number", value)
		end
		if opts.integer and value % 1 ~= 0 then
			return expected(path, "integer", value)
		end
		if opts.min and value < opts.min then
			return `{path}: expected >= {opts.min}, got {value}`
		end
		if opts.max and value > opts.max then
			return `{path}: expected <= {opts.max}, got {value}`
		end
		return nil
	end)
end

function Validate.integer(options: { min: number?, max: number? }?): Validator
	local opts = options or {}
	return Validate.number({ min = opts.min, max = opts.max, integer = true })
end

function Validate.boolean(): Validator
	return make(function(value, path)
		if type(value) ~= "boolean" then
			return expected(path, "boolean", value)
		end
		return nil
	end)
end

--[[
	Checks `typeof(value) == typeName`. Use for Roblox datatypes:
	`Validate.typeof("Vector3")`, `Validate.typeof("Instance")`.
]]
function Validate.typeof(typeName: string): Validator
	return make(function(value, path)
		if typeof(value) ~= typeName then
			return expected(path, typeName, value)
		end
		return nil
	end)
end

--[[
	Accepts only the given values (compared with ==).
]]
function Validate.literal(...: any): Validator
	local allowed = table.pack(...)
	assert(allowed.n > 0, "Validate.literal: needs at least one value")
	local names = {}
	for i = 1, allowed.n do
		names[i] = describe(allowed[i])
	end
	local list = table.concat(names, " | ")

	return make(function(value, path)
		for i = 1, allowed.n do
			if value == allowed[i] then
				return nil
			end
		end
		return expected(path, list, value)
	end)
end

--[[
	Accepts nil or a value that passes `inner`.
]]
function Validate.optional(inner: Validator): Validator
	assertValidator(inner, "optional")
	return make(function(value, path)
		if value == nil then
			return nil
		end
		return inner._check(value, path)
	end)
end

--[[
	A table whose keys are exactly 1..n, each element passing `item`.
	Options: min / max element count.
]]
function Validate.array(item: Validator, options: { min: number?, max: number? }?): Validator
	assertValidator(item, "array")
	local opts = options or {}
	return make(function(value, path)
		if type(value) ~= "table" then
			return expected(path, "array", value)
		end
		local count = 0
		for key in value do
			count += 1
			if type(key) ~= "number" or key < 1 or key % 1 ~= 0 then
				return `{path}: expected array, found key {describe(key)}`
			end
		end
		if count ~= #value then
			return `{path}: expected array, found holes`
		end
		if opts.min and count < opts.min then
			return `{path}: expected at least {opts.min} items, got {count}`
		end
		if opts.max and count > opts.max then
			return `{path}: expected at most {opts.max} items, got {count}`
		end
		for i = 1, count do
			local err = item._check(value[i], `{path}[{i}]`)
			if err then
				return err
			end
		end
		return nil
	end)
end

--[[
	A table whose every key passes `key` and every value passes `value`.
]]
function Validate.map(key: Validator, value: Validator): Validator
	assertValidator(key, "map")
	assertValidator(value, "map")
	return make(function(input, path)
		if type(input) ~= "table" then
			return expected(path, "table", input)
		end
		for k, v in input do
			local err = key._check(k, `{path} key`) or value._check(v, `{path}[{describe(k)}]`)
			if err then
				return err
			end
		end
		return nil
	end)
end

--[[
	A table with the given fields. With `strict = true`, unknown keys are rejected
	(recommended for network input).
]]
function Validate.shape(fields: { [string]: Validator }, options: { strict: boolean? }?): Validator
	for name, v in fields do
		assertValidator(v, `shape field "{name}"`)
	end
	local strict = options and options.strict
	return make(function(value, path)
		if type(value) ~= "table" then
			return expected(path, "table", value)
		end
		for name, v in fields do
			local err = v._check(value[name], `{path}.{name}`)
			if err then
				return err
			end
		end
		if strict then
			for key in value do
				if type(key) ~= "string" or fields[key] == nil then
					return `{path}: unexpected key {describe(key)}`
				end
			end
		end
		return nil
	end)
end

--[[
	Passes if any option passes. The error lists each option's failure.
]]
function Validate.union(...: Validator): Validator
	local options = { ... }
	assert(#options > 0, "Validate.union: needs at least one validator")
	for _, v in options do
		assertValidator(v, "union")
	end
	return make(function(value, path)
		local errors = {}
		for _, v in options do
			local err = v._check(value, path)
			if not err then
				return nil
			end
			table.insert(errors, err)
		end
		return `{path}: no union member matched ({table.concat(errors, "; ")})`
	end)
end

--[[
	Runs `inner` first, then `predicate(value)`, failing with `message` if it returns false.
]]
function Validate.refine(inner: Validator, predicate: (any) -> boolean, message: string): Validator
	assertValidator(inner, "refine")
	return make(function(value, path)
		local err = inner._check(value, path)
		if err then
			return err
		end
		if not predicate(value) then
			return `{path}: {message}`
		end
		return nil
	end)
end

--[[
	Checks several arguments at once: `Validate.args(V.string(), V.number())(a, b)`.
	Returns `true` or `false, message` naming the argument.
]]
function Validate.args(...: Validator): (...any) -> (boolean, string?)
	local validators = { ... }
	for _, v in validators do
		assertValidator(v, "args")
	end
	return function(...)
		local count = select("#", ...)
		if count > #validators then
			return false, `expected at most {#validators} arguments, got {count}`
		end
		for i, v in validators do
			local err = v._check((select(i, ...)), `argument #{i}`)
			if err then
				return false, err
			end
		end
		return true, nil
	end
end

return Validate
