-- cfgweave.cli: command-line interface for merge, validate, and render
-- Compatible with Lua 5.1, 5.2, 5.3, 5.4, and LuaJIT.

local cfgweave = require("cfgweave")

local M = {}

M.USAGE = [[
cfgweave 0.1.0 — Lua config merger, validator, interpolator & serializer

Usage:
  cfgweave merge <file1> [file2 ...] [--format lua|json] [--indent N]
                 [--array replace|append] [--no-interpolate]
  cfgweave validate <file1> [file2 ...] --schema <schema.lua>
                 [--unknown allow|warn|error] [--no-interpolate] [--format text|json]
  cfgweave render <file1> [file2 ...] [--schema <schema.lua>]
                 [--format lua|json] [--indent N] [--array replace|append]
                 [--unknown allow|warn|error] [--no-interpolate]
  cfgweave --version
  cfgweave --help

Exit codes:
  0  Success / valid configuration
  1  Validation or interpolation errors
  2  Usage, file, or syntax error
]]

local function parse_args(args)
  local parsed = {
    positionals = {},
    format = nil,
    indent = 2,
    array_strategy = "replace",
    unknown_keys = "allow",
    schema_path = nil,
    interpolate = true,
  }
  local i = 1
  while i <= #args do
    local tok = args[i]
    if tok == "--no-interpolate" then
      parsed.interpolate = false
    elseif tok == "--format" then
      i = i + 1
      if not args[i] then
        return nil, "missing value for --format"
      end
      parsed.format = args[i]
    elseif tok == "--indent" then
      i = i + 1
      local n = tonumber(args[i])
      if not n or n < 0 or n ~= math.floor(n) then
        return nil, "--indent must be a non-negative integer"
      end
      parsed.indent = n
    elseif tok == "--array" then
      i = i + 1
      if args[i] ~= "replace" and args[i] ~= "append" then
        return nil, "--array must be 'replace' or 'append'"
      end
      parsed.array_strategy = args[i]
    elseif tok == "--unknown" then
      i = i + 1
      if args[i] ~= "allow" and args[i] ~= "warn" and args[i] ~= "error" then
        return nil, "--unknown must be 'allow', 'warn', or 'error'"
      end
      parsed.unknown_keys = args[i]
    elseif tok == "--schema" then
      i = i + 1
      if not args[i] then
        return nil, "missing value for --schema"
      end
      parsed.schema_path = args[i]
    elseif string.sub(tok, 1, 2) == "--" then
      return nil, "unknown option: " .. tok
    else
      parsed.positionals[#parsed.positionals + 1] = tok
    end
    i = i + 1
  end
  return parsed, nil
end

local function write_out(out, text)
  out:write(text)
  if string.sub(text, -1) ~= "\n" then
    out:write("\n")
  end
end

local function run_with_opts(cmd, parsed, opts, out, err)
  local config, report_or_err = cfgweave.load(parsed.positionals, opts)
  if not config then
    write_out(err, "Error: " .. tostring(report_or_err))
    return 2
  end
  local report = report_or_err

  if cmd == "validate" then
    local fmt = parsed.format or "text"
    if fmt == "json" then
      write_out(out, cfgweave.to_json(report, { indent = parsed.indent }))
    elseif fmt == "text" then
      if report.ok then
        write_out(out, "Config is valid.")
      else
        write_out(out, cfgweave.format_errors(report.errors))
      end
      if #report.warnings > 0 then
        write_out(err, "Warnings:\n" .. cfgweave.format_errors(report.warnings))
      end
    else
      write_out(err, "Error: unsupported --format for validate: " .. fmt)
      return 2
    end
    return report.ok and 0 or 1
  end

  if not report.ok then
    write_out(err, cfgweave.format_errors(report.errors))
    return 1
  end
  if #report.warnings > 0 then
    write_out(err, "Warnings:\n" .. cfgweave.format_errors(report.warnings))
  end

  local fmt = parsed.format or "lua"
  if fmt == "json" then
    write_out(out, cfgweave.to_json(config, { indent = parsed.indent }))
  elseif fmt == "lua" then
    write_out(out, cfgweave.to_lua(config, { indent = parsed.indent, as_module = true }))
  else
    write_out(err, "Error: unsupported --format: " .. fmt)
    return 2
  end
  return 0
end

--- Executes the cfgweave CLI and returns a numeric exit code.
function M.run(args, out, err, env_override)
  out = out or io.stdout
  err = err or io.stderr
  args = args or {}

  if #args == 0 then
    write_out(err, M.USAGE)
    return 2
  end

  local cmd = args[1]
  if cmd == "--help" or cmd == "-h" then
    write_out(out, M.USAGE)
    return 0
  end
  if cmd == "--version" or cmd == "-v" then
    write_out(out, "cfgweave " .. cfgweave._VERSION)
    return 0
  end
  if cmd ~= "merge" and cmd ~= "validate" and cmd ~= "render" then
    write_out(err, "Unknown command: " .. tostring(cmd))
    write_out(err, M.USAGE)
    return 2
  end

  local rest = {}
  for i = 2, #args do
    rest[#rest + 1] = args[i]
  end

  local parsed, parse_err = parse_args(rest)
  if not parsed then
    write_out(err, "Error: " .. tostring(parse_err))
    return 2
  end

  if #parsed.positionals == 0 then
    write_out(err, "Error: at least one config file is required")
    return 2
  end

  local schema_tbl = nil
  if cmd == "validate" and not parsed.schema_path then
    write_out(err, "Error: validate requires --schema <schema.lua>")
    return 2
  end
  if parsed.schema_path then
    local loaded_schema, schema_err = cfgweave.load_file(parsed.schema_path)
    if not loaded_schema then
      write_out(err, "Error: " .. tostring(schema_err))
      return 2
    end
    schema_tbl = loaded_schema
  end

  local opts = {
    array_strategy = parsed.array_strategy,
    unknown_keys = parsed.unknown_keys,
    interpolate = parsed.interpolate,
    schema = schema_tbl,
    env = env_override,
  }

  return run_with_opts(cmd, parsed, opts, out, err)
end

return M
