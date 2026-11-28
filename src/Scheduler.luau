--[[
	Scheduler

	Timing helpers built on the `task` library: repeating jobs, debounce,
	throttle, retry with backoff, and timeouts.
]]

local Task = require("./Task")

export type Job = {
	Running: boolean,
	Cancel: (self: Job) -> (),
}

local Scheduler = {}

--[[
	Called with (message, traceback) when a job started by `every` errors.
	The job keeps running. Replace it to route errors into your logger.
]]
function Scheduler.onError(message: any, traceback: string)
	warn(`[Scheduler] job error: {message}\n{traceback}`)
end

local function protectedCall(fn: (...any) -> ...any, ...: any)
	-- xpcall keeps only the handler's first return value, so the traceback goes through an upvalue.
	local traceback = ""
	local ok, message = xpcall(fn, function(err)
		traceback = debug.traceback(nil, 2)
		return err
	end, ...)
	if not ok then
		Scheduler.onError(message, traceback)
	end
end

local Job = {}
Job.__index = Job

function Job:Cancel()
	if not self.Running then
		return
	end
	self.Running = false
	local thread = self._thread
	if thread and thread ~= coroutine.running() and coroutine.status(thread) ~= "dead" then
		Task.cancel(thread)
	end
end

Job.Destroy = Job.Cancel

--[[
	Calls `fn` every `interval` seconds until the returned Job is cancelled.
	With `immediate = true` the first call happens right away.
	An error in `fn` is reported through `Scheduler.onError` and does not stop the job.
	The next wait starts after `fn` returns, so slow calls never overlap.
]]
function Scheduler.every(interval: number, fn: () -> (), options: { immediate: boolean? }?): Job
	assert(type(interval) == "number" and interval >= 0, "Scheduler.every: interval must be a number >= 0")
	assert(type(fn) == "function", "Scheduler.every: fn must be a function")

	local job = setmetatable({ Running = true, _thread = nil :: thread? }, Job)
	job._thread = Task.spawn(function()
		if options and options.immediate then
			protectedCall(fn)
		end
		while job.Running do
			Task.wait(interval)
			if job.Running then
				protectedCall(fn)
			end
		end
	end)
	return job :: any
end

--[[
	Returns a function that delays calling `fn` until `wait` seconds have passed
	since the last call (trailing edge), using the latest arguments.
	The second return value cancels a pending call.
]]
function Scheduler.debounce<A...>(fn: (A...) -> (), wait: number): ((A...) -> (), () -> ())
	assert(type(wait) == "number" and wait >= 0, "Scheduler.debounce: wait must be a number >= 0")
	local pending: thread? = nil

	local function cancel()
		if pending then
			Task.cancel(pending)
			pending = nil
		end
	end

	local function debounced(...: A...)
		cancel()
		pending = Task.delay(wait, function(...)
			pending = nil
			fn(...)
		end, ...)
	end

	return debounced, cancel
end

--[[
	Returns a function that calls `fn` at most once per `interval` seconds
	(leading edge). Calls inside the interval are dropped and return nothing.
	`clock` defaults to os.clock and can be replaced for tests.
]]
function Scheduler.throttle<A..., R...>(fn: (A...) -> R..., interval: number, clock: (() -> number)?): (A...) -> R...
	assert(type(interval) == "number" and interval >= 0, "Scheduler.throttle: interval must be a number >= 0")
	local now = clock or os.clock
	local last = -math.huge

	return function(...: A...): R...
		local t = now()
		if t - last >= interval then
			last = t
			return fn(...)
		end
		return nil :: any
	end
end

export type RetryOptions = {
	attempts: number?, -- total tries, default 3
	delay: number?, -- seconds before the 2nd try, default 0
	backoff: number?, -- multiplier applied to delay after each failure, default 2
	maxDelay: number?, -- cap on the delay, default unlimited
	shouldRetry: ((err: any, attempt: number) -> boolean)?, -- return false to stop early
}

--[[
	Calls `fn(...)` until it succeeds or attempts run out, yielding between tries.
	Returns `true, ...results` on success, or `false, lastError` on failure.
]]
function Scheduler.retry(fn: (...any) -> ...any, options: RetryOptions?, ...: any): (boolean, ...any)
	local opts = options or {}
	local attempts = opts.attempts or 3
	assert(attempts >= 1, "Scheduler.retry: attempts must be >= 1")
	local delay = opts.delay or 0
	local backoff = opts.backoff or 2
	local maxDelay = opts.maxDelay or math.huge

	local lastError = nil
	for attempt = 1, attempts do
		local results = table.pack(pcall(fn, ...))
		if results[1] then
			return table.unpack(results, 1, results.n)
		end
		lastError = results[2]

		if attempt == attempts or (opts.shouldRetry and not opts.shouldRetry(lastError, attempt)) then
			break
		end
		if delay > 0 then
			Task.wait(math.min(delay, maxDelay))
		end
		delay *= backoff
	end
	return false, lastError
end

--[[
	Runs `fn(...)` in a new thread and waits at most `seconds` for it.
	Returns `true, ...results`, `false, err` if it errored, or
	`false, "timed out"` if time ran out (the worker thread is cancelled).
]]
function Scheduler.timeout(seconds: number, fn: (...any) -> ...any, ...: any): (boolean, ...any)
	assert(type(seconds) == "number" and seconds >= 0, "Scheduler.timeout: seconds must be a number >= 0")
	local waiter = coroutine.running()
	local outcome: { n: number, [number]: any }? = nil
	local waiting = false
	local worker: thread? = nil
	local timer: thread? = nil

	local function finish(...)
		if outcome then
			return
		end
		outcome = table.pack(...)
		-- Only resume the caller once it has actually yielded below.
		if waiting then
			Task.spawn(waiter)
		end
	end

	worker = Task.spawn(function(...)
		local results = table.pack(pcall(fn, ...))
		if timer then
			Task.cancel(timer)
		end
		finish(table.unpack(results, 1, results.n))
	end, ...)

	if not outcome then
		timer = Task.delay(seconds, function()
			if worker and coroutine.status(worker) ~= "dead" then
				Task.cancel(worker)
			end
			finish(false, "timed out")
		end)
		waiting = true
		while not outcome do
			coroutine.yield()
		end
	end

	local final = outcome :: any
	return table.unpack(final, 1, final.n)
end

return Scheduler
