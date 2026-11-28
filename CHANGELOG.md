# Changelog

All notable changes to this project are documented here.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project follows [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- `Signal`: `Connect`, `Once`, `Fire`, `FireDeferred`, `Wait` with timeout, `DisconnectAll`, handler error isolation via `Signal.onError`.
- `Maid`: cleanup of functions, threads, connections, Instances and objects; named slots (`Set`/`Get`), `Remove`, `Extend`, error-tolerant `Clean`.
- `Pool`: object pooling with `reset`/`destroy` hooks, `maxSize`, `Prewarm`, `Stats` and double-release detection.
- `Profiler`: labelled timers, `Measure`, count/total/mean/min/max/p50/p95, `Report`, `benchmark` and `heapDelta`.
- `Scheduler`: `every`, `debounce`, `throttle`, `retry` with exponential backoff, and `timeout`.
- `Validate`: `any`, `string`, `number`, `integer`, `boolean`, `typeof`, `literal`, `optional`, `array`, `map`, `shape` (with `strict`), `union`, `refine` and `args`, with path-based error messages. Numbers reject NaN and infinity by default.
- `TableUtil`: cycle-safe `deepCopy`/`deepEqual`, `merge`, `deepMerge`, `deepFreeze`, and array/dictionary helpers.
- `Logger`: levelled structured logging, child loggers, console and memory sinks, `format`, and `inspect`.
- `StateMachine`: event-driven transitions with `from` lists and `"*"`, enter/exit hooks and a `Changed` signal.
- `Cache`: O(1) LRU cache with default and per-entry TTL, `GetOrSet`, `Prune` and eviction callbacks.
- Test harness and runner for Lune, with tests for every module.
- CI on GitHub Actions: StyLua format check, Selene lint, and tests on Ubuntu and Windows.
- Rojo project file for building a Roblox model.

[Unreleased]: https://github.com/tiktokhardcaw-svg/luau-dev-toolkit/commits/main
