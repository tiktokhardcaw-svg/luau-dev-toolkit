# luau-dev-toolkit

A collection of reusable Luau development utilities, performance tools and software components.

The toolkit has ten small modules with no dependencies. Each one is a single file, documented and tested. They are written for Roblox and for standalone Luau runtimes such as [Lune](https://github.com/lune-org/lune). The automated test suite runs on Lune; running it inside Roblox is [on the roadmap](ROADMAP.md).

| Module | What it does |
| --- | --- |
| [`Signal`](docs/API.md#signal) | Events with `Connect`, `Once`, `Wait` (optional timeout) and `FireDeferred`. Errors in handlers are isolated. |
| [`Maid`](docs/API.md#maid) | Automatic cleanup of connections, threads, Instances, objects and functions in one call. |
| [`Pool`](docs/API.md#pool) | Object pooling with reset hooks, size caps and double-release detection. |
| [`Profiler`](docs/API.md#profiler) | Labelled timings with count/mean/min/max/p50/p95, a benchmark helper and heap deltas. |
| [`Scheduler`](docs/API.md#scheduler) | `every`, `debounce`, `throttle`, `retry` with backoff, and `timeout`. |
| [`Validate`](docs/API.md#validate) | Composable runtime validation with readable error paths, for remotes and saved data. |
| [`TableUtil`](docs/API.md#tableutil) | Deep copy/equal/merge/freeze (cycle-safe), plus array helpers. |
| [`Logger`](docs/API.md#logger) | Levelled, structured logging with child loggers, pluggable sinks and `inspect`. |
| [`StateMachine`](docs/API.md#statemachine) | Finite state machine with guarded events, enter/exit hooks and a `Changed` signal. |
| [`Cache`](docs/API.md#cache) | O(1) LRU cache with optional per-entry TTL and eviction callbacks. |

## Installation

The toolkit is plain source code in [`src/`](src). Pick whichever fits your project.

### Roblox (Rojo)

Add the repository as a git submodule, or copy `src/` into your project:

```sh
git submodule add https://github.com/tiktokhardcaw-svg/luau-dev-toolkit.git Packages/luau-dev-toolkit
```

Then map it in your `default.project.json`:

```json
"ReplicatedStorage": {
  "LuauDevToolkit": { "$path": "Packages/luau-dev-toolkit/src" }
}
```

### Roblox (model file)

Build a model file with Rojo once, then insert it into any place in Studio (**Model > Import from File**, or drag it into the window):

```sh
rojo build -o LuauDevToolkit.rbxm
```

### Lune or other standalone Luau

Copy `src/` into your project (for example as `lib/luau-dev-toolkit/`) and require it by path:

```lua
local Toolkit = require("./lib/luau-dev-toolkit")
```

The modules use the `task` library. Roblox has it as a global. On Lune the toolkit loads `@lune/task` itself, so no setup is needed.

## Quick start

```lua
local Toolkit = require(game.ReplicatedStorage.LuauDevToolkit)
local Signal, Maid, Logger = Toolkit.Signal, Toolkit.Maid, Toolkit.Logger
```

### Clean up everything a round created

```lua
local round = Maid.new()

round:Connect(game:GetService("RunService").Heartbeat, updateTimer)
round:Add(task.spawn(spawnPickupsLoop))
round:Add(mapTemplate:Clone()).Parent = workspace
round:Set("music", startMusic()) -- replacing a slot cleans the old value

-- Round over: disconnects, cancels, destroys, in reverse order.
round:Destroy()
```

### Events

```lua
local scoreChanged = Signal.new()

local connection = scoreChanged:Connect(function(player, score)
	print(player.Name, score)
end)

scoreChanged:Fire(player, 10)
local who, score = scoreChanged:Wait(5) -- nil after 5 seconds without a fire
connection:Disconnect()
```

### Validate untrusted remote input

```lua
local V = Toolkit.Validate

local BuyRequest = V.shape({
	itemId = V.string({ min = 1, max = 32 }),
	quantity = V.integer({ min = 1, max = 99 }),
}, { strict = true })

BuyRemote.OnServerEvent:Connect(function(player, request)
	local ok, err = BuyRequest:Check(request)
	if not ok then
		log:Warn("rejected purchase", { userId = player.UserId, reason = err })
		return -- err looks like: 'value.quantity: expected integer, got 2.5'
	end
	-- request is safe to use here
end)
```

Numbers reject `NaN` and `inf` by default, which closes a common exploit path in remote arguments.

### Structured logging

```lua
local log = Logger.new("Shop", { level = "Debug" })
log:Info("purchase", { item = "Sword", price = 50 })
--> [INFO] Shop: purchase item="Sword" price=50

local playerLog = log:Child("Player", { userId = 123 })
playerLog:Warn("not enough coins")
--> [WARN] Shop.Player: not enough coins userId=123

print(Logger.inspect({ nested = { 1, 2 }, name = "x" })) -- readable table dump
```

### Profile a hot path

```lua
local profiler = Toolkit.Profiler.new()

RunService.Heartbeat:Connect(function()
	profiler:Measure("pathfinding", updatePaths)
end)

task.delay(30, function()
	print(profiler:Report()) -- count, total, mean, p95 and max per label
end)

local stats = Toolkit.Profiler.benchmark(function()
	buildInventory()
end, { iterations = 1000, warmup = 50 })
print(stats.mean, stats.p95)
```

### Scheduling

```lua
local Scheduler = Toolkit.Scheduler

local autosave = Scheduler.every(60, saveAll) -- errors are reported, the job keeps running
local search = Scheduler.debounce(runSearch, 0.3) -- runs 0.3s after typing stops
local fire = Scheduler.throttle(shoot, 0.2) -- at most once every 0.2s

local ok, data = Scheduler.retry(fetchProfile, { attempts = 5, delay = 0.5, backoff = 2 }, userId)
local ok2, result = Scheduler.timeout(10, slowRequest)
```

### State machines and caches

```lua
local door = Toolkit.StateMachine.new({
	initial = "Closed",
	events = {
		Open = { from = "Closed", to = "Opened" },
		Close = { from = "Opened", to = "Closed" },
		Break = { from = "*", to = "Broken" },
	},
	states = {
		Opened = { enter = function() sound:Play() end },
	},
})
door:Fire("Open") --> true
door:Fire("Open") --> false, 'event "Open" is not allowed from state "Opened"'

local profiles = Toolkit.Cache.new({ capacity = 500, ttl = 300 })
local profile = profiles:GetOrSet(userId, loadProfile)
```

See [docs/API.md](docs/API.md) for every function and option.

## Development

The toolchain is pinned in [`rokit.toml`](rokit.toml): Lune runs the tests, StyLua formats and Selene lints.

```sh
rokit install          # installs the pinned tools
lune run tests/run     # run all tests
lune run tests/run Signal   # run tests whose name contains "Signal"
stylua src tests       # format
selene src tests       # lint
```

CI runs the same checks on pull requests and on pushes to `main` (`.github/workflows/ci.yml`).

## Contributing

Bug reports, ideas and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md). Planned work is in [ROADMAP.md](ROADMAP.md) and releases are in [CHANGELOG.md](CHANGELOG.md).

## License

[MIT](LICENSE)
