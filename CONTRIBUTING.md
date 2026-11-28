# Contributing

Thanks for helping improve luau-dev-toolkit. Bug reports, documentation fixes, tests and new features are all welcome.

## Reporting bugs

Open an issue with:

- what you did (a minimal code sample is best)
- what you expected and what happened instead
- your runtime: Roblox (client or server) or Lune, with its version

## Setting up

1. Install [Rokit](https://github.com/rojo-rbx/rokit).
2. Clone the repository and install the pinned tools:

   ```sh
   git clone https://github.com/tiktokhardcaw-svg/luau-dev-toolkit.git
   cd luau-dev-toolkit
   rokit install
   ```

3. Check that everything passes:

   ```sh
   lune run tests/run
   stylua --check src tests
   selene src tests
   ```

## Making a change

1. Create a branch from `main`.
2. Make the change in `src/` and add or update tests in `tests/<Module>.spec.luau`. Every behaviour change needs a test. A bug fix needs a test that fails without the fix.
3. Update [docs/API.md](docs/API.md) if the public API changed, and add a line under **Unreleased** in [CHANGELOG.md](CHANGELOG.md).
4. Run the tests, StyLua and Selene. CI runs the same checks.
5. Open a pull request that explains what changed and why.

## Code guidelines

- **No dependencies.** Each module is self-contained. Modules may require each other with relative paths (`require("./Signal")`).
- **Works in Roblox and Lune.** Use `require("./Task")` instead of the `task` global, and don't use Roblox-only services in core modules.
- **Small API surface.** Add an option or function only when there is a real use case for it. Say what it is in the PR.
- **Validate at the boundary.** Public functions check their arguments and fail with a clear message that names the function.
- **Never fail silently.** Errors in user callbacks (signal handlers, jobs, sinks) are reported and isolated, not swallowed.
- **Document the why.** A comment explains why the code exists, not what each line does. Every public function has a short doc comment.
- **Tests are deterministic.** Use an injected clock (`clock = function() return now end`) instead of real waits where the API allows it. Keep any real waits short.

## Tests

The test harness is in `tests/harness.luau` (`describe`, `it`, `expect`). Matchers: `toBe`, `toEqual` (deep), `toBeNil`, `toBeTruthy`, `toBeFalsy`, `toBeCloseTo`, `toBeGreaterThan`, `toBeLessThan`, `toContain`, `toThrow`.

```sh
lune run tests/run            # everything
lune run tests/run Cache      # tests whose full name contains "Cache"
```

New spec files named `*.spec.luau` in `tests/` are picked up automatically.

## License

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE).
