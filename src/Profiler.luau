--[[
	Profiler

	Measures how long labelled pieces of code take and summarises the samples
	(count, total, mean, min, max, p50, p95). Also has a one-shot `benchmark`
	and an approximate heap-delta helper.
]]

export type Stats = {
	label: string,
	count: number,
	total: number,
	mean: number,
	min: number,
	max: number,
	p50: number,
	p95: number,
}

export type ProfilerOptions = {
	clock: (() -> number)?, -- time source in seconds (default os.clock)
	maxSamples: number?, -- samples kept per label for percentiles (default 1000)
}

local Profiler = {}
Profiler.__index = Profiler

local function percentile(sorted: { number }, p: number): number
	if #sorted == 0 then
		return 0
	end
	local index = math.clamp(math.ceil(p * #sorted), 1, #sorted)
	return sorted[index]
end

local function summarise(label: string, record: any): Stats
	local sorted = table.clone(record.samples)
	table.sort(sorted)
	return {
		label = label,
		count = record.count,
		total = record.total,
		mean = if record.count > 0 then record.total / record.count else 0,
		min = if record.count > 0 then record.min else 0,
		max = if record.count > 0 then record.max else 0,
		p50 = percentile(sorted, 0.5),
		p95 = percentile(sorted, 0.95),
	}
end

--[[
	Creates a profiler.
]]
function Profiler.new(options: ProfilerOptions?)
	local opts = options or {}
	return setmetatable({
		_clock = opts.clock or os.clock,
		_maxSamples = opts.maxSamples or 1000,
		_records = {} :: { [string]: any },
	}, Profiler)
end

--[[
	Adds one duration sample (seconds) under `label`.
]]
function Profiler:Record(label: string, duration: number)
	local record = self._records[label]
	if not record then
		record = { count = 0, total = 0, min = math.huge, max = -math.huge, samples = {}, cursor = 0 }
		self._records[label] = record
	end

	record.count += 1
	record.total += duration
	record.min = math.min(record.min, duration)
	record.max = math.max(record.max, duration)

	-- Ring buffer: percentiles describe the most recent `maxSamples` samples.
	record.cursor = record.cursor % self._maxSamples + 1
	record.samples[record.cursor] = duration
end

--[[
	Starts timing `label`. Call the returned function to stop; it returns the
	elapsed seconds. Overlapping timers for the same label are fine.
]]
function Profiler:Start(label: string): () -> number
	local started = self._clock()
	local stopped = false
	return function()
		assert(not stopped, `Profiler: timer "{label}" was already stopped`)
		stopped = true
		local elapsed = self._clock() - started
		self:Record(label, elapsed)
		return elapsed
	end
end

--[[
	Runs `fn(...)`, records its duration under `label`, and returns its results.
	The duration is recorded even if `fn` errors; the error is re-raised.
]]
function Profiler:Measure<A..., R...>(label: string, fn: (A...) -> R..., ...: A...): R...
	local stop = self:Start(label)
	local results = table.pack(pcall(fn, ...))
	stop()
	if not results[1] then
		error(results[2], 0)
	end
	return table.unpack(results, 2, results.n)
end

--[[
	Returns the summary for `label`, or nil if nothing was recorded.
]]
function Profiler:Stats(label: string): Stats?
	local record = self._records[label]
	return if record then summarise(label, record) else nil
end

--[[
	Returns summaries for every label, slowest total first.
]]
function Profiler:All(): { Stats }
	local all = {}
	for label, record in self._records do
		table.insert(all, summarise(label, record))
	end
	table.sort(all, function(a, b)
		return a.total > b.total
	end)
	return all
end

--[[
	Returns a human-readable table of every label (times in milliseconds).
]]
function Profiler:Report(): string
	local lines =
		{ string.format("%-24s %8s %10s %10s %10s %10s", "label", "count", "total ms", "mean ms", "p95 ms", "max ms") }
	for _, s in self:All() do
		table.insert(
			lines,
			string.format(
				"%-24s %8d %10.3f %10.3f %10.3f %10.3f",
				s.label,
				s.count,
				s.total * 1000,
				s.mean * 1000,
				s.p95 * 1000,
				s.max * 1000
			)
		)
	end
	return table.concat(lines, "\n")
end

--[[
	Forgets `label`, or everything when called with no label.
]]
function Profiler:Reset(label: string?)
	if label then
		self._records[label] = nil
	else
		table.clear(self._records)
	end
end

--[[
	Runs `fn` `iterations` times (after `warmup` untimed runs) and returns its Stats.
]]
function Profiler.benchmark(
	fn: () -> (),
	options: { iterations: number?, warmup: number?, clock: (() -> number)?, label: string? }?
): Stats
	local opts = options or {}
	local iterations = opts.iterations or 1000
	assert(iterations >= 1, "Profiler.benchmark: iterations must be >= 1")
	local label = opts.label or "benchmark"

	for _ = 1, opts.warmup or 0 do
		fn()
	end

	local profiler = Profiler.new({ clock = opts.clock, maxSamples = iterations })
	local clock = profiler._clock
	for _ = 1, iterations do
		local started = clock()
		fn()
		profiler:Record(label, clock() - started)
	end
	return profiler:Stats(label) :: Stats
end

--[[
	Runs `fn` and returns the change in Lua heap size in kilobytes, followed by
	`fn`'s results. Approximate: the garbage collector may run during `fn`,
	so the delta can be lower than the true allocation (even negative).
]]
function Profiler.heapDelta<R...>(fn: () -> R...): (number, R...)
	local before = collectgarbage("count")
	local results = table.pack(fn())
	return collectgarbage("count") - before, table.unpack(results, 1, results.n)
end

return Profiler
