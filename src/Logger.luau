--[[
	Logger

	Structured, levelled logging with pluggable sinks, plus `inspect` for
	readable dumps of any value while debugging.

		local log = Logger.new("Shop", { level = "Debug" })
		log:Info("purchase", { item = "Sword", price = 50 })
		--> [INFO] Shop: purchase item="Sword" price=50

		local playerLog = log:Child("Player", { userId = 123 })
		playerLog:Warn("not enough coins")
		--> [WARN] Shop.Player: not enough coins userId=123
]]

export type LevelName = "Debug" | "Info" | "Warn" | "Error" | "None"

export type Record = {
	level: string, -- "DEBUG" | "INFO" | "WARN" | "ERROR"
	severity: number,
	logger: string,
	message: string,
	fields: { [string]: any },
	time: number, -- os.time() when the record was created
}

export type Sink = (record: Record) -> ()

local LEVELS: { [string]: number } = {
	Debug = 10,
	Info = 20,
	Warn = 30,
	Error = 40,
	None = math.huge,
}

local Logger = {}
Logger.__index = Logger
Logger.Levels = table.freeze(table.clone(LEVELS))

-- inspect -----------------------------------------------------------------

local IDENTIFIER = "^[%a_][%w_]*$"

local function sortKeys(a: any, b: any): boolean
	local ta, tb = type(a), type(b)
	if ta ~= tb then
		return ta < tb
	end
	if ta == "number" or ta == "string" then
		return a < b
	end
	return tostring(a) < tostring(b)
end

local function inspectValue(
	value: any,
	depth: number,
	maxDepth: number,
	indent: string,
	seen: { [any]: boolean }
): string
	local kind = type(value)
	if kind == "string" then
		return string.format("%q", value)
	elseif kind ~= "table" then
		return tostring(value)
	end

	if seen[value] then
		return "<cycle>"
	end
	if next(value) == nil then
		return "{}"
	end
	if depth >= maxDepth then
		return "{...}"
	end
	seen[value] = true

	local keys = {}
	for k in value do
		table.insert(keys, k)
	end
	table.sort(keys, sortKeys)

	local inner = indent .. "  "
	local parts = {}
	local arrayLength = #value
	for _, k in keys do
		local rendered = inspectValue(value[k], depth + 1, maxDepth, inner, seen)
		if type(k) == "number" and k >= 1 and k <= arrayLength and k % 1 == 0 then
			table.insert(parts, inner .. rendered)
		elseif type(k) == "string" and string.match(k, IDENTIFIER) then
			table.insert(parts, `{inner}{k} = {rendered}`)
		else
			table.insert(parts, `{inner}[{inspectValue(k, depth + 1, maxDepth, inner, seen)}] = {rendered}`)
		end
	end
	seen[value] = nil

	return "{\n" .. table.concat(parts, ",\n") .. ",\n" .. indent .. "}"
end

--[[
	Renders any value as readable, deterministic text (sorted keys, quoted
	strings, cycles shown as <cycle>). `maxDepth` defaults to 5.
]]
function Logger.inspect(value: any, maxDepth: number?): string
	return inspectValue(value, 0, maxDepth or 5, "", {})
end

-- formatting & sinks --------------------------------------------------------

local function formatField(value: any): string
	if type(value) == "string" then
		return string.format("%q", value)
	elseif type(value) == "table" then
		return (string.gsub(Logger.inspect(value, 2), "%s*\n%s*", " "))
	end
	return tostring(value)
end

--[[
	Formats a record as a single line: `[LEVEL] logger: message key=value ...`
	Fields are sorted by key.
]]
function Logger.format(record: Record): string
	local parts = { `[{record.level}] {record.logger}: {record.message}` }
	local keys = {}
	for k in record.fields do
		table.insert(keys, k)
	end
	table.sort(keys, sortKeys)
	for _, k in keys do
		table.insert(parts, `{k}={formatField(record.fields[k])}`)
	end
	return table.concat(parts, " ")
end

--[[
	Default sink: `print` for DEBUG/INFO, `warn` for WARN/ERROR.
]]
function Logger.consoleSink(record: Record)
	local line = Logger.format(record)
	if record.severity >= LEVELS.Warn then
		warn(line)
	else
		print(line)
	end
end

--[[
	Returns a sink that keeps records in memory, and the array it fills.
	`limit` caps how many are kept (oldest dropped first; default 1000).
]]
function Logger.memorySink(limit: number?): (Sink, { Record })
	local records: { Record } = {}
	local max = limit or 1000
	local function sink(record: Record)
		table.insert(records, record)
		if #records > max then
			table.remove(records, 1)
		end
	end
	return sink, records
end

--[[
	Called if a sink errors, so one broken sink never breaks the caller.
]]
function Logger.onSinkError(err: any)
	warn(`[Logger] sink error: {err}`)
end

-- logger --------------------------------------------------------------------

export type LoggerOptions = {
	level: LevelName?, -- minimum level to emit, default "Info"
	sinks: { Sink }?, -- default { Logger.consoleSink }
	fields: { [string]: any }?, -- fields attached to every record
}

local function resolveLevel(level: string): number
	local severity = LEVELS[level]
	assert(severity, `Logger: unknown level "{level}" (use Debug, Info, Warn, Error or None)`)
	return severity
end

--[[
	Creates a logger called `name`.
]]
function Logger.new(name: string, options: LoggerOptions?)
	assert(type(name) == "string", "Logger.new expects a name")
	local opts = options or {}
	return setmetatable({
		Name = name,
		_severity = resolveLevel(opts.level or "Info"),
		_sinks = opts.sinks or { Logger.consoleSink },
		_fields = opts.fields or {},
	}, Logger)
end

--[[
	Creates a logger named `parent.name` sharing this logger's level and sinks,
	with extra fields merged into every record.
]]
function Logger:Child(name: string, fields: { [string]: any }?)
	local merged = table.clone(self._fields)
	for k, v in fields or {} do
		merged[k] = v
	end
	return setmetatable({
		Name = `{self.Name}.{name}`,
		_severity = self._severity,
		_sinks = self._sinks,
		_fields = merged,
	}, Logger)
end

function Logger:SetLevel(level: LevelName)
	self._severity = resolveLevel(level)
end

--[[
	True if a record at `level` would be emitted. Use it to skip building
	expensive messages: `if log:IsEnabled("Debug") then log:Debug(...) end`.
]]
function Logger:IsEnabled(level: LevelName): boolean
	return resolveLevel(level) >= self._severity
end

function Logger:AddSink(sink: Sink)
	table.insert(self._sinks, sink)
end

function Logger:Log(level: LevelName, message: string, fields: { [string]: any }?)
	local severity = resolveLevel(level)
	if severity < self._severity or severity == math.huge then
		return
	end

	local merged = self._fields
	if fields then
		merged = table.clone(self._fields)
		for k, v in fields do
			merged[k] = v
		end
	end

	local record: Record = {
		level = string.upper(level),
		severity = severity,
		logger = self.Name,
		message = tostring(message),
		fields = merged,
		time = os.time(),
	}
	for _, sink in self._sinks do
		local ok, err = pcall(sink, record)
		if not ok then
			Logger.onSinkError(err)
		end
	end
end

function Logger:Debug(message: string, fields: { [string]: any }?)
	self:Log("Debug", message, fields)
end

function Logger:Info(message: string, fields: { [string]: any }?)
	self:Log("Info", message, fields)
end

function Logger:Warn(message: string, fields: { [string]: any }?)
	self:Log("Warn", message, fields)
end

function Logger:Error(message: string, fields: { [string]: any }?)
	self:Log("Error", message, fields)
end

return Logger
