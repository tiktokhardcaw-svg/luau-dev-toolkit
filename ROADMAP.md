# Roadmap

This is a plan, not a promise. Priorities can change based on feedback. Open an issue to discuss an item before starting large work on it.

## 0.1.0: first release

- [x] Core modules: Signal, Maid, Pool, Profiler, Scheduler, Validate, TableUtil, Logger, StateMachine, Cache
- [x] Tests for every module
- [ ] CI green on Ubuntu and Windows (workflow written, not yet run)
- [x] API documentation
- [ ] Tag `v0.1.0` and attach a built `.rbxm` to the GitHub release

## 0.2.0: types and distribution

- [ ] Strict mode (`--!strict`) for every module, checked in CI with `luau-lsp analyze`
- [ ] Publish to the [Wally](https://wally.run) package registry
- [ ] Run the test suite inside Roblox (for example with run-in-roblox or Open Cloud Luau execution) to cover Roblox-only paths such as `Instance` and `RBXScriptConnection` cleanup
- [ ] Release automation: build the `.rbxm` and create the GitHub release when a version tag is pushed

## Later

- [ ] `Promise`: a typed promise or future for async flows, integrated with `Maid` and `Scheduler.timeout`
- [ ] `Queue`: a job queue with a concurrency limit
- [ ] `Logger` sinks for batching records to an HTTP endpoint (server-side)
- [ ] `Profiler` integration with `debug.profilebegin`/`debug.profileend` so labels show in the Roblox MicroProfiler
- [ ] Benchmarks in `bench/` so performance changes are measured in pull requests
- [ ] A documentation website generated from `docs/`

## Ideas welcome

Missing a utility you use in every project? Open an issue that describes the use case. Proposals with a concrete example are the easiest to evaluate.
