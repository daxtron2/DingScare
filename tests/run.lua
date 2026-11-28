-- Minimal test runner for plain Lua 5.1. No dependencies.
-- Usage: lua5.1 tests/run.lua  (run from the repo root)

local results = { passed = 0, failed = 0, failures = {} }
local currentGroup = ""

local T = {}

function T.describe(name, fn)
	local previous = currentGroup
	currentGroup = (previous ~= "" and (previous .. " > ") or "") .. name
	fn()
	currentGroup = previous
end

function T.it(name, fn)
	local ok, err = pcall(fn)
	if ok then
		results.passed = results.passed + 1
	else
		results.failed = results.failed + 1
		table.insert(results.failures, currentGroup .. " > " .. name .. "\n    " .. tostring(err))
	end
end

local function fmt(v)
	if type(v) == "string" then return string.format("%q", v) end
	return tostring(v)
end

function T.eq(actual, expected, msg)
	if actual ~= expected then
		error((msg and (msg .. ": ") or "") .. "expected " .. fmt(expected) .. ", got " .. fmt(actual), 2)
	end
end

function T.truthy(v, msg)
	if not v then error(msg or ("expected truthy, got " .. fmt(v)), 2) end
end

function T.falsy(v, msg)
	if v then error(msg or ("expected falsy, got " .. fmt(v)), 2) end
end

-- Returns a deterministic random source that yields the given values in order, then repeats.
function T.seq(values)
	local i = 0
	return function()
		i = i % #values + 1
		return values[i]
	end
end

-- Returns a seeded pseudo-random source in [0, 1). Linear congruential, good enough for tests.
function T.lcg(seed)
	local state = seed
	return function()
		state = (1103515245 * state + 12345) % 2147483648
		return state / 2147483648
	end
end

-- Loads an addon file the way the client does: with (addonName, namespace) as varargs.
function T.loadAddonFile(path, ns)
	local chunk, err = loadfile(path)
	if not chunk then error(err) end
	chunk("DingScare", ns)
	return ns
end

_G.T = T

local testFiles = {
	"tests/test_logic.lua",
}

for _, file in ipairs(testFiles) do
	local chunk, err = loadfile(file)
	if not chunk then
		results.failed = results.failed + 1
		table.insert(results.failures, file .. "\n    " .. err)
	else
		local ok, runErr = pcall(chunk)
		if not ok then
			results.failed = results.failed + 1
			table.insert(results.failures, file .. " (load)\n    " .. tostring(runErr))
		end
	end
end

for _, f in ipairs(results.failures) do
	print("FAIL " .. f)
end
print(string.format("%d passed, %d failed", results.passed, results.failed))
if not rawget(_G, "DINGSCARE_NO_EXIT") and os and os.exit then
	os.exit(results.failed == 0 and 0 or 1)
end
return results.failed
