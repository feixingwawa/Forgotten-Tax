-- 最小 Lua 单元测试器；输出到 print/Log。
local M = {
    total = 0,
    passed = 0,
    failed = 0,
    failures = {},
}

local function fail(message)
    error(message or "assertion failed", 2)
end

function M.describe(name, fn)
    print("[describe] " .. tostring(name))
    local ok, err = pcall(fn)
    if not ok then
        M.failed = M.failed + 1
        table.insert(M.failures, tostring(err))
        print("[FAIL] " .. tostring(name) .. ": " .. tostring(err))
    end
end

function M.it(name, fn)
    M.total = M.total + 1
    local ok, err = pcall(fn)
    if ok then
        M.passed = M.passed + 1
        print("[PASS] " .. tostring(name))
    else
        M.failed = M.failed + 1
        table.insert(M.failures, tostring(err))
        print("[FAIL] " .. tostring(name) .. ": " .. tostring(err))
    end
end

function M.assert_eq(actual, expected)
    if actual ~= expected then
        fail("expected " .. tostring(expected) .. ", got " .. tostring(actual))
    end
end

function M.assert_true(value)
    if value ~= true then fail("expected true, got " .. tostring(value)) end
end

function M.assert_contains(text, fragment)
    if type(text) ~= "string" or not text:find(fragment, 1, true) then
        fail("expected '" .. tostring(text) .. "' to contain '" .. tostring(fragment) .. "'")
    end
end

function M.assert_err(fn)
    local ok = pcall(fn)
    if ok then fail("expected function to error") end
end

function M.finish()
    print(string.format("[minitest] %d/%d PASS", M.passed, M.total))
    if M.failed > 0 then
        error("minitest failed: " .. tostring(M.failed), 0)
    end
    return M.passed, M.total
end

return M
