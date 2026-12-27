-- cfgweave: embeddable Lua config loader, layered merger, validator & serializer
-- Compatible with Lua 5.1, 5.2, 5.3, 5.4, and LuaJIT.

local merge = require("cfgweave.merge")
local interpolate = require("cfgweave.interpolate")
local schema = require("cfgweave.schema")
local serialize = require("cfgweave.serialize")

local M = {}

M._VERSION = "0.1.0"

M.is_array = merge.is_array
M.is_integer = merge.is_integer
M.deep_copy = merge.deep_copy
M.deep_merge = merge.deep_merge
M.merge_all = merge.merge_all

M.interpolate_string = interpolate.interpolate_string
M.interpolate_table = interpolate.interpolate_table

M.validate = schema.validate
M.format_errors = schema.format_errors

M.to_lua = serialize.to_lua
M.to_json = serialize.to_json

--- Compiles Lua text strictly in text mode inside an isolated environment table.
-- Works on Lua 5.1/LuaJIT (loadstring + setfenv) and Lua 5.2-5.4 (load).
local function compile_sandboxed(source, chunk_name, env)
  if string.sub(source, 1, 1) == "\027" then
    return nil, "binary Lua bytecode is not allowed in config files"
  end

  if setfenv ~= nil then
    local chunk, err = loadstring(source, chunk_name)
    if not chunk then
      return nil, err
    end
    setfenv(chunk, env)
    return chunk, nil
  end

  return load(source, chunk_name, "t", env)
end

--- Loads a Lua config file (expected to return a table) inside an empty sandbox.
-- Returns: config_table (or nil), error_message (or nil).
function M.load_file(path, opts)
  if type(path) ~= "string" or path == "" then
    return nil, "config path must be a non-empty string"
  end
  local fh, open_err = io.open(path, "rb")
  if not fh then
    return nil, "failed to open '" .. path .. "': " .. tostring(open_err)
  end
  local source = fh:read("*a")
  fh:close()

  local env = (opts and opts.env_sandbox) or {}
  local chunk, load_err = compile_sandboxed(source, "@" .. path, env)
  if not chunk then
    return nil, "syntax error in '" .. path .. "': " .. tostring(load_err)
  end

  local ok, result = pcall(chunk)
  if not ok then
    return nil, "runtime error in '" .. path .. "': " .. tostring(result)
  end
  if type(result) ~= "table" then
    return nil, "config file '" .. path .. "' must return a table, got " .. type(result)
  end
  return result, nil
end

--- Loads, merges, optionally interpolates, and optionally validates config layers.
-- Returns: config_table, report_table  (on load error: nil, error_message)
function M.load(paths, opts)
  if type(paths) ~= "table" or #paths == 0 then
    return nil, "expected a non-empty list of config file paths"
  end

  local layers = {}
  for i = 1, #paths do
    local tbl, err = M.load_file(paths[i], opts)
    if not tbl then
      return nil, err
    end
    layers[i] = tbl
  end

  local merged = M.merge_all(layers, opts)
  local interp_errors = nil
  if not (opts and opts.interpolate == false) then
    merged, interp_errors = M.interpolate_table(merged, opts)
  end

  local report = {
    ok = true,
    errors = {},
    warnings = {},
  }

  if interp_errors then
    report.ok = false
    for i = 1, #interp_errors do
      report.errors[#report.errors + 1] = {
        path = interp_errors[i].path,
        rule = "interpolate",
        message = interp_errors[i].message,
      }
    end
  end

  if opts and opts.schema then
    local val_ok, val_errors, normalized, val_warnings = M.validate(merged, opts.schema, opts)
    merged = normalized
    if not val_ok then
      report.ok = false
    end
    for i = 1, #val_errors do
      report.errors[#report.errors + 1] = val_errors[i]
    end
    for i = 1, #val_warnings do
      report.warnings[#report.warnings + 1] = val_warnings[i]
    end
  end

  return merged, report
end

return M
