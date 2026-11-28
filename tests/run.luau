--[[
	Test runner. Usage:
		lune run tests/run            -- run every *.spec.luau in tests/
		lune run tests/run Signal     -- only tests whose name contains "Signal"

	Exits with code 1 if any test fails.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")

local harness = require("./harness")

local filter = process.args[1]

local specDir = "tests"
local files = {}
for _, name in fs.readDir(specDir) do
	if string.match(name, "%.spec%.luau$") then
		table.insert(files, name)
	end
end
table.sort(files)

for _, name in files do
	-- Resolved relative to this file, which lives in tests/.
	require(`./{string.gsub(name, "%.luau$", "")}`)
end

local passed, failed, skipped = 0, 0, 0
local failures = {}
local started = os.clock()

for _, test in harness.tests do
	if filter and not string.find(test.name, filter, 1, true) then
		skipped += 1
		continue
	end
	local ok, err = xpcall(test.fn, function(message)
		return tostring(message)
	end)
	if ok then
		passed += 1
		print(`  PASS  {test.name}`)
	else
		failed += 1
		print(`  FAIL  {test.name}`)
		table.insert(failures, { name = test.name, err = err })
	end
end

if #failures > 0 then
	print("\nFailures:")
	for _, f in failures do
		print(`\n  {f.name}\n    {f.err}`)
	end
end

print(
	string.format(
		"\n%d passed, %d failed, %d skipped (%d spec files, %.2fs)",
		passed,
		failed,
		skipped,
		#files,
		os.clock() - started
	)
)

process.exit(if failed > 0 then 1 else 0)
