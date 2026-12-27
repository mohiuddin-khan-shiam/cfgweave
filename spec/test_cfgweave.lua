-- Standalone AND busted-compatible test suite for cfgweave.
-- Run directly:   lua spec/test_cfgweave.lua
-- Run via busted: busted spec/test_cfgweave.lua

package.path = "src/?.lua;src/?/init.lua;" .. package.path

local cfgweave = require("cfgweave")
local cli = require("cfgweave.cli")

-- Detect whether running under busted or standalone Lua.
local is_busted = (type(describe) == "function" and type(it) == "function")
local passed = 0
local failed = 0
local failures = {}

local function eq(actual, expected, label)
  if actual ~= expected then
    error(
      (label or "assertion failed")
        .. ": expected " .. tostring(expected)
        .. ", got " .. tostring(actual),
      2
    )
  end
end

local function is_true(cond, label)
  if not cond then
    error(label or "expected truthy value", 2)
  end
end

local function is_false(cond, label)
  if cond then
    error(label or "expected falsy value", 2)
  end
end

local function expect_error(fn, substr, label)
  local ok, err = pcall(fn)
  if ok then
    error((label or "expected error") .. " (function succeeded)", 2)
  end
  if substr and not string.find(tostring(err), substr, 1, true) then
    error(
      (label or "unexpected error message")
        .. ": expected substring '" .. substr
        .. "' in '" .. tostring(err) .. "'",
      2
    )
  end
end

local function run_suite(name, suite_fn)
  if is_busted then
    describe(name, suite_fn)
    return
  end
  io.stdout:write("Suite: " .. name .. "\n")
  local function local_it(case_name, case_fn)
    local ok, err = pcall(case_fn)
    if ok then
      passed = passed + 1
      io.stdout:write("  [PASS] " .. case_name .. "\n")
    else
      failed = failed + 1
      failures[#failures + 1] = name .. " :: " .. case_name .. " -> " .. tostring(err)
      io.stdout:write("  [FAIL] " .. case_name .. ": " .. tostring(err) .. "\n")
    end
  end
  local old_it = it
  it = local_it
  suite_fn()
  it = old_it
end

local function make_buffer()
  local buf = { parts = {} }
  function buf:write(s)
    self.parts[#self.parts + 1] = tostring(s)
  end
  function buf:text()
    return table.concat(self.parts)
  end
  return buf
end

run_suite("merge", function()
  it("deep_copy isolates nested tables and rejects cycles", function()
    local src = { a = { b = { 1, 2 } } }
    local copy = cfgweave.deep_copy(src)
    copy.a.b[1] = 99
    eq(src.a.b[1], 1, "source must remain untouched")

    local cyclic = {}
    cyclic.self_ref = cyclic
    expect_error(function()
      cfgweave.deep_copy(cyclic)
    end, "circular", "cycle should error")
  end)

  it("deep_merge merges maps recursively without mutating inputs", function()
    local base = {
      server = { host = "127.0.0.1", port = 8080 },
      tags = { "a", "b" },
    }
    local over = {
      server = { port = 443 },
      tags = { "c" },
    }
    local merged = cfgweave.deep_merge(base, over)
    eq(merged.server.host, "127.0.0.1", "inherited host")
    eq(merged.server.port, 443, "overridden port")
    eq(#merged.tags, 1, "default array replace")
    eq(merged.tags[1], "c", "replaced tag")
    eq(base.server.port, 8080, "base not mutated")
  end)

  it("deep_merge supports array append strategy", function()
    local merged = cfgweave.deep_merge(
      { tags = { "a", "b" } },
      { tags = { "c" } },
      { array_strategy = "append" }
    )
    eq(#merged.tags, 3, "appended length")
    eq(merged.tags[3], "c", "appended element")
  end)

  it("merge_all combines multiple layers in precedence order", function()
    local merged = cfgweave.merge_all({
      { a = 1, b = 1, c = 1 },
      { b = 2, c = 2 },
      { c = 3 },
    })
    eq(merged.a, 1)
    eq(merged.b, 2)
    eq(merged.c, 3)
  end)
end)

run_suite("interpolate", function()
  local fake_env = {
    HOST = "api.example.com",
    EMPTY_VAR = "",
  }

  it("expands env vars, defaults, colons inside defaults, and escapes", function()
    local out, errs = cfgweave.interpolate_string(
      "https://${HOST}:${PORT:8443}/path?u=${DB:postgres://db:5432/app}&lit=\\${RAW}",
      { env = fake_env }
    )
    eq(errs, nil, "no interpolation errors")
    eq(out, "https://api.example.com:8443/path?u=postgres://db:5432/app&lit=${RAW}")
  end)

  it("treats empty string as missing only for :- syntax", function()
    local a = cfgweave.interpolate_string("${EMPTY_VAR:fallback}", { env = fake_env })
    local b = cfgweave.interpolate_string("${EMPTY_VAR:-fallback}", { env = fake_env })
    eq(a, "", ": keeps empty value")
    eq(b, "fallback", ":- substitutes default for empty value")
  end)

  it("reports missing required variables without aborting sibling fields", function()
    local expanded, errs = cfgweave.interpolate_table({
      ok = "${HOST}",
      bad1 = "${MISSING_A}",
      bad2 = "${MISSING_B}",
    }, { env = fake_env })
    eq(expanded.ok, "api.example.com")
    is_true(errs ~= nil and #errs == 2, "collects both missing errors")
  end)
end)

run_suite("schema", function()
  local schema = {
    host = { type = "string", required = true, min = 1 },
    port = { type = "integer", default = 8080, min = 1, max = 65535 },
    mode = { type = "string", enum = { "dev", "prod" }, default = "dev" },
    enabled = { type = "boolean", default = false },
    prefix = { type = "string", pattern = "^/[a-z]+$" },
    tags = { type = "array", items = { type = "string", min = 2 } },
    even = {
      type = "integer",
      validator = function(v)
        if v % 2 ~= 0 then
          return false, "must be even"
        end
        return true
      end,
    },
  }

  it("normalizes defaults including boolean false", function()
    local ok, errs, norm = cfgweave.validate({ host = "localhost" }, schema)
    is_true(ok, "valid with defaults")
    eq(#errs, 0)
    eq(norm.port, 8080)
    eq(norm.mode, "dev")
    eq(norm.enabled, false)
  end)

  it("reports required, type, enum, range, pattern, item, and custom errors", function()
    local ok, errs = cfgweave.validate({
      port = 70000,
      mode = "invalid",
      prefix = "nope",
      tags = { "ok", "x" },
      even = 3,
    }, schema)
    is_false(ok)
    is_true(#errs >= 6, "expected at least 6 validation errors, got " .. tostring(#errs))
  end)

  it("enforces unknown_keys policy (allow, warn, error)", function()
    local ok_allow, errs_allow, _, warns_allow = cfgweave.validate(
      { host = "a", extra = 1 },
      schema,
      { unknown_keys = "allow" }
    )
    is_true(ok_allow)
    eq(#errs_allow, 0)
    eq(#warns_allow, 0)

    local ok_warn, _, _, warns_warn = cfgweave.validate(
      { host = "a", extra = 1 },
      schema,
      { unknown_keys = "warn" }
    )
    is_true(ok_warn)
    eq(#warns_warn, 1)

    local ok_err, errs_err = cfgweave.validate(
      { host = "a", extra = 1 },
      schema,
      { unknown_keys = "error" }
    )
    is_false(ok_err)
    eq(errs_err[1].rule, "unknown_key")
  end)
end)

run_suite("serialize", function()
  it("serializes deterministic Lua with bracketed non-ident keys", function()
    local text = cfgweave.to_lua({
      ["first-name"] = "Ada",
      ["end"] = true,
      nums = { 1, 2, 3 },
      msg = "line1\nline2",
    }, { as_module = true })
    is_true(string.find(text, "return {", 1, true) == 1)
    is_true(string.find(text, '["first-name"] = "Ada"', 1, true) ~= nil)
    is_true(string.find(text, '["end"] = true', 1, true) ~= nil)
    is_true(string.find(text, 'msg = "line1\\nline2"', 1, true) ~= nil)
  end)

  it("serializes compact and pretty JSON and rejects NaN/inf/cycles", function()
    local compact = cfgweave.to_json({ b = 2, a = { 1, true, "x\ty" } }, { indent = 0 })
    eq(compact, '{"a":[1,true,"x\\ty"],"b":2}')

    expect_error(function()
      cfgweave.to_json({ bad = 0 / 0 })
    end, "non-finite", "NaN rejected")

    local cyclic = {}
    cyclic.loop = cyclic
    expect_error(function()
      cfgweave.to_json(cyclic)
    end, "circular", "cycle rejected")
  end)
end)

run_suite("load_and_cli", function()
  it("loads, merges, interpolates, and validates example config files", function()
    local schema_tbl, s_err = cfgweave.load_file("examples/schema.lua")
    eq(s_err, nil, "schema loaded")

    local cfg, report = cfgweave.load(
      { "examples/base.lua", "examples/prod.lua" },
      {
        schema = schema_tbl,
        unknown_keys = "error",
        env = { APP_HOST = "10.0.0.5" },
      }
    )
    is_true(report.ok, "merged examples should validate")
    eq(cfg.app.env, "production")
    eq(cfg.server.host, "10.0.0.5")
    eq(cfg.server.port, 443)
    eq(cfg.database.url, "postgres://localhost:5432/demo")
  end)

  it("supports CLI --version, validate, render json, and invalid command exit code 2", function()
    local out = make_buffer()
    local err = make_buffer()
    eq(cli.run({ "--version" }, out, err), 0)
    is_true(string.find(out:text(), "cfgweave 0.1.0", 1, true) ~= nil)

    out = make_buffer()
    err = make_buffer()
    eq(cli.run(
      { "validate", "examples/base.lua", "examples/prod.lua", "--schema", "examples/schema.lua" },
      out,
      err,
      { APP_HOST = "0.0.0.0" }
    ), 0)

    out = make_buffer()
    err = make_buffer()
    eq(cli.run(
      { "render", "examples/base.lua", "--format", "json" },
      out,
      err,
      {}
    ), 0)
    is_true(string.find(out:text(), '"port": 8080', 1, true) ~= nil)

    out = make_buffer()
    err = make_buffer()
    eq(cli.run({ "bogus" }, out, err), 2)
  end)
end)

if not is_busted then
  io.stdout:write(string.format("\nSummary: %d passed, %d failed\n", passed, failed))
  if failed > 0 then
    for i = 1, #failures do
      io.stderr:write("FAILURE: " .. failures[i] .. "\n")
    end
    os.exit(1)
  end
  os.exit(0)
end
