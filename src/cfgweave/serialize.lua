-- cfgweave.serialize: deterministic pretty Lua and RFC 8259 JSON serializers
-- Compatible with Lua 5.1, 5.2, 5.3, 5.4, and LuaJIT.

local merge = require("cfgweave.merge")

local M = {}

local LUA_KEYWORDS = {
  ["and"] = true, ["break"] = true, ["do"] = true, ["else"] = true,
  ["elseif"] = true, ["end"] = true, ["false"] = true, ["for"] = true,
  ["function"] = true, ["goto"] = true, ["if"] = true, ["in"] = true,
  ["local"] = true, ["nil"] = true, ["not"] = true, ["or"] = true,
  ["repeat"] = true, ["return"] = true, ["then"] = true, ["true"] = true,
  ["until"] = true, ["while"] = true,
}

local function is_valid_ident(key)
  return type(key) == "string"
    and string.match(key, "^[A-Za-z_][A-Za-z0-9_]*$") ~= nil
    and not LUA_KEYWORDS[key]
end

local function is_finite_number(n)
  return type(n) == "number" and n == n and n > -math.huge and n < math.huge
end

local function format_number(n)
  if not is_finite_number(n) then
    error("cfgweave.serialize: cannot serialize non-finite number (NaN/inf)", 0)
  end
  if merge.is_integer(n) then
    return string.format("%.0f", n)
  end
  return string.format("%.14g", n)
end

local function escape_string(str, json_mode)
  local out = { '"' }
  for i = 1, #str do
    local ch = string.sub(str, i, i)
    local b = string.byte(ch)
    if ch == "\\" then
      out[#out + 1] = "\\\\"
    elseif ch == '"' then
      out[#out + 1] = '\\"'
    elseif ch == "\n" then
      out[#out + 1] = "\\n"
    elseif ch == "\r" then
      out[#out + 1] = "\\r"
    elseif ch == "\t" then
      out[#out + 1] = "\\t"
    elseif b < 32 then
      if json_mode then
        if b == 8 then
          out[#out + 1] = "\\b"
        elseif b == 12 then
          out[#out + 1] = "\\f"
        else
          out[#out + 1] = string.format("\\u%04x", b)
        end
      else
        out[#out + 1] = string.format("\\%03d", b)
      end
    else
      out[#out + 1] = ch
    end
  end
  out[#out + 1] = '"'
  return table.concat(out)
end

local function sorted_keys(tbl)
  local keys = {}
  for k, _ in pairs(tbl) do
    keys[#keys + 1] = k
  end
  table.sort(keys, function(a, b)
    local ta, tb = type(a), type(b)
    if ta == tb and (ta == "string" or ta == "number") then
      return a < b
    end
    return tostring(a) < tostring(b)
  end)
  return keys
end

local function encode_lua(value, indent_unit, depth, seen)
  local t = type(value)
  if t == "nil" then
    return "nil"
  elseif t == "boolean" then
    return value and "true" or "false"
  elseif t == "number" then
    return format_number(value)
  elseif t == "string" then
    return escape_string(value, false)
  elseif t ~= "table" then
    error("cfgweave.to_lua: unsupported value type '" .. t .. "'", 0)
  end

  if seen[value] then
    error("cfgweave.to_lua: circular table reference detected", 0)
  end
  if next(value) == nil then
    return "{}"
  end

  seen[value] = true
  local pad = string.rep(indent_unit, depth + 1)
  local close_pad = string.rep(indent_unit, depth)
  local lines = {}

  if merge.is_array(value) then
    for i = 1, #value do
      lines[i] = pad .. encode_lua(value[i], indent_unit, depth + 1, seen) .. ","
    end
  else
    local keys = sorted_keys(value)
    for i = 1, #keys do
      local k = keys[i]
      local key_expr
      if is_valid_ident(k) then
        key_expr = k
      else
        key_expr = "[" .. encode_lua(k, indent_unit, depth + 1, seen) .. "]"
      end
      lines[i] = pad .. key_expr .. " = " .. encode_lua(value[k], indent_unit, depth + 1, seen) .. ","
    end
  end

  seen[value] = nil
  return "{\n" .. table.concat(lines, "\n") .. "\n" .. close_pad .. "}"
end

--- Serializes a Lua value into deterministic pretty-printed Lua source.
-- opts.indent: number of spaces (default 2).
-- opts.as_module: prefix with "return " when true.
function M.to_lua(value, opts)
  local indent = (opts and opts.indent) or 2
  local indent_unit = string.rep(" ", indent)
  local body = encode_lua(value, indent_unit, 0, {})
  if opts and opts.as_module then
    return "return " .. body .. "\n"
  end
  return body
end

local function encode_json(value, indent_unit, depth, seen)
  local t = type(value)
  if t == "nil" then
    return "null"
  elseif t == "boolean" then
    return value and "true" or "false"
  elseif t == "number" then
    return format_number(value)
  elseif t == "string" then
    return escape_string(value, true)
  elseif t ~= "table" then
    error("cfgweave.to_json: unsupported value type '" .. t .. "'", 0)
  end

  if seen[value] then
    error("cfgweave.to_json: circular table reference detected", 0)
  end
  if next(value) == nil then
    return "{}"
  end

  seen[value] = true
  local pretty = indent_unit ~= ""
  local pad = pretty and string.rep(indent_unit, depth + 1) or ""
  local close_pad = pretty and string.rep(indent_unit, depth) or ""
  local sep = pretty and ",\n" or ","
  local kv_sep = pretty and ": " or ":"
  local lines = {}

  if merge.is_array(value) then
    for i = 1, #value do
      lines[i] = pad .. encode_json(value[i], indent_unit, depth + 1, seen)
    end
    seen[value] = nil
    if pretty then
      return "[\n" .. table.concat(lines, sep) .. "\n" .. close_pad .. "]"
    end
    return "[" .. table.concat(lines, sep) .. "]"
  else
    local keys = sorted_keys(value)
    for i = 1, #keys do
      local k = keys[i]
      if type(k) ~= "string" then
        seen[value] = nil
        error("cfgweave.to_json: object keys must be strings, got " .. type(k), 0)
      end
      lines[i] = pad .. escape_string(k, true) .. kv_sep .. encode_json(value[k], indent_unit, depth + 1, seen)
    end
    seen[value] = nil
    if pretty then
      return "{\n" .. table.concat(lines, sep) .. "\n" .. close_pad .. "}"
    end
    return "{" .. table.concat(lines, sep) .. "}"
  end
end

--- Serializes a Lua value into deterministic RFC 8259 JSON.
-- opts.indent: number of spaces (default 2; use 0 for compact output).
function M.to_json(value, opts)
  local indent = 2
  if opts and opts.indent ~= nil then
    indent = opts.indent
  end
  local indent_unit = indent > 0 and string.rep(" ", indent) or ""
  return encode_json(value, indent_unit, 0, {})
end

return M
