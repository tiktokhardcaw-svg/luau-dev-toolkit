# API reference

Every module is available from the package root (`Toolkit.Signal`, ...) or by requiring its file directly.
Methods use `:` and module functions use `.`. A `?` after a parameter means it is optional.

- [Signal](#signal)
- [Maid](#maid)
- [Pool](#pool)
- [Profiler](#profiler)
- [Scheduler](#scheduler)
- [Validate](#validate)
- [TableUtil](#tableutil)
- [Logger](#logger)
- [StateMachine](#statemachine)
- [Cache](#cache)

---

## Signal

An event object with the same shape as Roblox's `RBXScriptSignal`.

| Function | Description |
| --- | --- |
| `Signal.new()` | Creates a signal. |
| `Signal.is(value)` | `true` if `value` is a Signal. |
| `signal:Connect(fn) -> Connection` | Calls `fn(...)` on every fire. |
| `signal:Once(fn) -> Connection` | Calls `fn` on the next fire only. |
| `signal:Fire(...)` | Runs every handler now, each in its own thread. |
| `signal:FireDeferred(...)` | Runs handlers at the next resumption point (`task.defer`). |
| `signal:Wait(timeout?) -> ...` | Yields until the next fire and returns its arguments. Returns nothing if `timeout` seconds pass first. |
| `signal:ConnectionCount() -> number` | Number of active connections. |
| `signal:DisconnectAll()` / `signal:Destroy()` | Disconnects every handler. |
| `connection:Disconnect()` / `connection:Destroy()` | Stops the handler. Calling it twice is safe. |
| `connection.Connected` | `false` after disconnecting. |
| `Signal.onError(message, traceback)` | Called when a handler errors. Replace it to send errors to your logger. The default calls `warn`. |

Behaviour:

- Handlers run in connection order.
- A fire uses the handler list as it was when the fire started. Handlers connected during a fire run from the next fire. A handler disconnected during a fire is skipped if it has not run yet.
- An error in one handler is reported through `Signal.onError` and does not affect the others.

## Maid

Tracks cleanup work for one lifetime (a round, an NPC, a UI screen).

| Function | Description |
| --- | --- |
| `Maid.new()` | Creates a Maid. |
| `Maid.is(value)` | `true` if `value` is a Maid. |
| `maid:Add(item, method?) -> item` | Tracks `item`. `method` names a custom cleanup method, e.g. `maid:Add(tween, "Cancel")`. |
| `maid:Connect(signal, fn) -> connection` | Connects and tracks the connection. Works with Roblox signals and `Signal`. |
| `maid:Set(key, item?)` | Stores `item` in a named slot and cleans the previous value in that slot. `nil` just cleans the slot. |
| `maid:Get(key) -> item?` | Returns the value in a slot. |
| `maid:Remove(item) -> boolean` | Cleans one item now and stops tracking it. |
| `maid:Extend() -> Maid` | Creates a child Maid that is cleaned with this one. |
| `maid:Count() -> number` | Number of tracked items. |
| `maid:Clean()` / `maid:Destroy()` | Cleans everything. The Maid can be reused afterwards. |

How items are cleaned:

| Item | Cleanup |
| --- | --- |
| function | called |
| thread | `task.cancel` (skipped if dead or if it is the running thread) |
| `RBXScriptConnection` | `:Disconnect()` |
| `Instance` | `:Destroy()` |
| table or userdata with `Destroy` | `:Destroy()` |
| table or userdata with `Disconnect` | `:Disconnect()` |

`Add` errors right away for values it cannot clean. `Clean` runs in reverse order of adding. If one cleanup errors, the rest still run and the first error is raised at the end. Items added while cleaning are cleaned in the same call.

## Pool

Reuses objects instead of creating new ones.

```lua
local bullets = Pool.new({
	create = function() return makeBulletPart() end,
	reset = function(part) part.Parent = nil end,
	destroy = function(part) part:Destroy() end,
	maxSize = 200,
})
```

| Function | Description |
| --- | --- |
| `Pool.new(options)` | `create` (required), `reset?`, `destroy?`, `maxSize?` (idle objects kept; default unlimited). |
| `pool:Acquire() -> object` | Returns an idle object or creates one. |
| `pool:Release(object)` | Resets and stores the object. Errors if the object is not checked out from this pool, which catches double releases. Objects beyond `maxSize` are passed to `destroy`. |
| `pool:Prewarm(count)` | Creates idle objects ahead of time, up to `maxSize`. |
| `pool:Clear()` / `pool:Destroy()` | Destroys idle objects. Checked-out objects are not affected. |
| `pool:Stats() -> { idle, inUse, created }` | Current counts. |

## Profiler

| Function | Description |
| --- | --- |
| `Profiler.new(options?)` | `clock?` (seconds, default `os.clock`), `maxSamples?` (samples kept per label for percentiles, default 1000). |
| `profiler:Start(label) -> stop` | Starts a timer. `stop()` records the time and returns elapsed seconds. A timer can be stopped only once. |
| `profiler:Measure(label, fn, ...) -> ...` | Times `fn(...)` and returns its results. Time is recorded even if `fn` errors, then the error is raised again. |
| `profiler:Record(label, seconds)` | Adds a sample by hand. |
| `profiler:Stats(label) -> Stats?` | `{ label, count, total, mean, min, max, p50, p95 }` in seconds. |
| `profiler:All() -> { Stats }` | Every label, largest total first. |
| `profiler:Report() -> string` | Text table in milliseconds. |
| `profiler:Reset(label?)` | Clears one label, or all of them. |
| `Profiler.benchmark(fn, options?) -> Stats` | Runs `fn` `iterations` times (default 1000) after `warmup` untimed runs (default 0). Also takes `clock` and `label`. |
| `Profiler.heapDelta(fn) -> (kb, ...)` | Change in Lua heap size while `fn` ran, followed by its results. This is approximate: the garbage collector can run during `fn`. |

`count`, `total`, `min` and `max` cover every sample. `p50` and `p95` cover the most recent `maxSamples` samples.

## Scheduler

| Function | Description |
| --- | --- |
| `Scheduler.every(interval, fn, options?) -> Job` | Calls `fn` every `interval` seconds. `options.immediate` also calls it once right away. The next wait starts after `fn` returns, so calls never overlap. Errors go to `Scheduler.onError` and the job keeps running. |
| `job:Cancel()` / `job:Destroy()` | Stops the job. Safe to call from inside `fn`. `job.Running` becomes `false`. |
| `Scheduler.debounce(fn, wait) -> (debounced, cancel)` | `fn` runs once, `wait` seconds after the last call, with the latest arguments. `cancel()` drops a pending call. |
| `Scheduler.throttle(fn, interval, clock?) -> throttled` | Runs `fn` at most once per `interval` seconds, on the first call. Other calls are dropped and return nothing. |
| `Scheduler.retry(fn, options?, ...) -> (ok, ...)` | Calls `fn(...)` until it succeeds. Returns `true, results...` or `false, lastError`. Options: `attempts` (3), `delay` (0), `backoff` (2), `maxDelay`, `shouldRetry(err, attempt)`. Yields between attempts. |
| `Scheduler.timeout(seconds, fn, ...) -> (ok, ...)` | Runs `fn(...)` in a new thread. Returns `true, results...`, `false, err`, or `false, "timed out"`. On timeout the worker thread is cancelled. |
| `Scheduler.onError(message, traceback)` | Error reporter for `every`. Replace it to send errors to your logger. |

## Validate

Validators are built from functions and checked with `:Check` or `:Assert`.

| Function | Description |
| --- | --- |
| `validator:Check(value) -> (boolean, string?)` | `true`, or `false` and a message such as `value.items[2].name: expected string, got 5`. |
| `validator:Assert(value)` | Raises the message if the value fails. |
| `Validate.is(value)` | `true` if `value` is a validator. |
| `Validate.any()` | Any value except `nil`. |
| `Validate.string({ min?, max?, pattern? })` | Byte length bounds. `pattern` is a Lua pattern that must match the whole string. |
| `Validate.number({ min?, max?, integer?, allowInfinite? })` | Always rejects `NaN`. Rejects `±inf` unless `allowInfinite` is set. |
| `Validate.integer({ min?, max? })` | Whole numbers. |
| `Validate.boolean()` | `true` or `false`. |
| `Validate.typeof(name)` | `typeof(value) == name`, e.g. `"Vector3"`, `"Instance"`, `"function"`. |
| `Validate.literal(...)` | One of the given values. |
| `Validate.optional(v)` | `nil` or a value that passes `v`. |
| `Validate.array(v, { min?, max? })` | A real array (keys exactly `1..n`) whose elements pass `v`. |
| `Validate.map(keyV, valueV)` | A table whose keys and values pass the validators. |
| `Validate.shape(fields, { strict? })` | A table with the given fields. With `strict`, unknown keys fail. Use `strict` for network input. |
| `Validate.union(...)` | Passes if any validator passes. |
| `Validate.refine(v, predicate, message)` | Passes `v`, then `predicate(value)` must return true. |
| `Validate.args(...) -> (...) -> (ok, err?)` | Checks an argument list, including too many arguments. Messages name the argument, e.g. `argument #2: ...`. |

## TableUtil

None of these change their input except `deepFreeze`. Array functions read only the `1..n` part, in `ipairs` order.

| Function | Description |
| --- | --- |
| `deepCopy(value)` | Recursive copy. Keeps cycles and shared references. Metatables are shared, not copied. |
| `deepEqual(a, b)` | Structural equality. Handles cycles. Treats `NaN` as equal to `NaN`. |
| `merge(...)` | Shallow merge into a new table. Later tables win. |
| `deepMerge(...)` | Recursive merge of plain dictionaries. Arrays and other values are replaced by deep copies. |
| `deepFreeze(t)` | `table.freeze` on `t` and every nested table. Returns `t`. |
| `isArray(t)` | `true` for `{}` or keys exactly `1..n`. |
| `count(t)` | Number of entries, including all keys. |
| `keys(t)` / `values(t)` | Arrays of keys or values. |
| `map(array, fn(v, i))` | New array of results. |
| `filter(array, fn(v, i))` | Elements where `fn` returns true. |
| `reduce(array, fn(acc, v, i), initial)` | Folds the array into one value. |
| `find(array, fn(v, i)) -> (v?, i?)` | First match and its index. |
| `flatten(array, depth?)` | Flattens nested arrays (default depth 1; use `math.huge` for all levels). |
| `reverse(array)` | Reversed copy. |
| `shuffle(array, rng?)` | Shuffled copy (Fisher-Yates). Pass a `Random` object for repeatable results. |
| `chunk(array, size)` | Splits into arrays of at most `size` elements. |

## Logger

| Function | Description |
| --- | --- |
| `Logger.new(name, options?)` | `level?` (`"Debug" \| "Info" \| "Warn" \| "Error" \| "None"`, default `"Info"`), `sinks?` (default console), `fields?` (added to every record). |
| `log:Debug/Info/Warn/Error(message, fields?)` | Sends a record to every sink if the level is enabled. |
| `log:Log(level, message, fields?)` | Same as the above with the level as an argument. |
| `log:Child(name, fields?)` | A logger named `parent.name` with the same level and sinks, plus extra fields. |
| `log:SetLevel(level)` | Changes the minimum level. |
| `log:IsEnabled(level) -> boolean` | Use it to skip building expensive messages. |
| `log:AddSink(sink)` | Adds a `function(record)` sink. |
| `Logger.format(record) -> string` | `[LEVEL] logger: message key=value ...` with keys sorted. |
| `Logger.consoleSink` | Default sink. Uses `print` for Debug/Info and `warn` for Warn/Error. |
| `Logger.memorySink(limit?) -> (sink, records)` | Keeps up to `limit` (default 1000) records in an array. Useful for tests and debug panels. |
| `Logger.inspect(value, maxDepth?) -> string` | Readable text for any value. Keys are sorted, strings quoted and cycles shown as `<cycle>`. Default depth 5. |
| `Logger.onSinkError(err)` | Called when a sink errors. Other sinks still run. |
| `Logger.Levels` | Frozen `{ Debug = 10, Info = 20, Warn = 30, Error = 40, None = math.huge }`. |

A record is `{ level, severity, logger, message, fields, time }`. `time` is `os.time()`.

## StateMachine

```lua
local sm = StateMachine.new({
	initial = "Idle",
	events = {
		Start = { from = { "Idle", "Paused" }, to = "Running" },
		Pause = { from = "Running", to = "Paused" },
		Reset = { from = "*", to = "Idle" },
	},
	states = {
		Running = { enter = function(from, event, ...) end, exit = function(to, event, ...) end },
	},
})
```

| Function | Description |
| --- | --- |
| `StateMachine.new(options)` | `initial`, `events` (`from` is a state, a list of states or `"*"`), `states?` with `enter`/`exit` hooks. The initial state's `enter` hook is not called. |
| `sm.State` | Current state name. |
| `sm:Is(state)` / `sm:Can(event)` | Checks the state, or whether an event is allowed now. |
| `sm:AvailableEvents() -> { string }` | Events allowed from the current state, sorted. |
| `sm:Fire(event, ...) -> (boolean, string?)` | Runs the transition. Returns `false` and a reason if the event is unknown or not allowed. |
| `sm.Changed` | A `Signal` fired with `(newState, oldState, event, ...)` after each transition. |
| `sm:Destroy()` | Disconnects `Changed`. |

Transition order is: old state's `exit`, then `State` is updated, then new state's `enter`, then `Changed`. Calling `Fire` from inside a hook raises an error. Firing from a `Changed` handler is allowed.
If an `exit` or `enter` hook errors, `Fire` raises that error and `Changed` does not fire. `State` stays at the old state if `exit` failed, or is already the new state if `enter` failed.

## Cache

| Function | Description |
| --- | --- |
| `Cache.new(options)` | `capacity` (positive integer), `ttl?` (seconds), `clock?`, `onEvict?(key, value, reason)`. |
| `cache:Get(key) -> value?` | Returns the value and marks it as recently used. Returns `nil` if missing or expired. |
| `cache:Has(key) -> boolean` | Like `Get`, but does not change recency. |
| `cache:Set(key, value, ttl?)` | Stores a value. Setting `nil` deletes the key. Evicts the least recently used entry when over capacity. |
| `cache:GetOrSet(key, factory, ttl?)` | Returns the cached value, or stores and returns `factory(key)`. |
| `cache:Delete(key) -> boolean` | Removes a key. |
| `cache:Prune() -> number` | Removes all expired entries now. |
| `cache:Clear()` / `cache:Destroy()` | Removes everything. |
| `cache:Size() -> number` | Stored entries, which can include expired entries not yet pruned. |
| `cache:Keys() -> { key }` | Keys from most to least recently used. |

Eviction reasons: `"capacity"`, `"expired"`, `"deleted"`, `"cleared"`. Expired entries are removed when accessed or pruned.
