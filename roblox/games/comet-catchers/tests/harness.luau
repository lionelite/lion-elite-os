-- Tiny test harness for Lune. Each spec file returns function(t).

local harness = { passed = 0, failed = 0, failures = {} }

local function fmt(v: any): string
	if type(v) == "string" then
		return string.format("%q", v)
	end
	return tostring(v)
end

function harness.test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		harness.passed += 1
		print("  ok   " .. name)
	else
		harness.failed += 1
		table.insert(harness.failures, name .. ": " .. tostring(err))
		print("  FAIL " .. name .. "\n       " .. tostring(err))
	end
end

function harness.eq(actual: any, expected: any, msg: string?)
	if actual ~= expected then
		error(("%sexpected %s, got %s"):format(if msg then msg .. ": " else "", fmt(expected), fmt(actual)), 2)
	end
end

function harness.ok(cond: any, msg: string?)
	if not cond then
		error(msg or "expected a truthy value", 2)
	end
end

function harness.near(actual: number, expected: number, tolerance: number, msg: string?)
	if math.abs(actual - expected) > tolerance then
		error(("%sexpected %s ± %s, got %s"):format(if msg then msg .. ": " else "", tostring(expected), tostring(tolerance), tostring(actual)), 2)
	end
end

function harness.throws(fn: () -> (), msg: string?)
	local ok = pcall(fn)
	if ok then
		error(msg or "expected an error", 2)
	end
end

return harness
