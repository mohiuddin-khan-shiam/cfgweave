-- cfgweave.interpolate: safe ${ENV}, ${ENV:default}, and ${ENV:-default} expansion
-- Compatible with Lua 5.1, 5.2, 5.3, 5.4, and LuaJIT.

local M = {}

local function make_env_lookup(env_opt)
  if type(env_opt) == "function" then
    return env_opt
  end
  if type(env_opt) == "table" then
    return function(name)
      return env_opt[name]
    end
  end
  return function(name)
    return os.getenv(name)
  end
end

local function is_var_char(ch)
  local b = string.byte(ch)
  if not b then
    return false
  end
  return (b >= 65 and b <= 90)   -- A-Z
    or (b >= 97 and b <= 122)    -- a-z
    or (b >= 48 and b <= 57)     -- 0-9
    or b == 95                   -- _
end

local function find_matching_brace(str, start_pos)
  local len = #str
  local depth = 1
  local i = start_pos
  while i <= len do
    local ch = string.sub(str, i, i)
    if ch == "{" then
      depth = depth + 1
    elseif ch == "}" then
      depth = depth - 1
      if depth == 0 then
        return i
      end
    end
    i = i + 1
  end
  return nil
end

local function parse_expr(expr)
  local colon = string.find(expr, ":", 1, true)
  if not colon then
    return expr, false, false, nil
  end
  local name = string.sub(expr, 1, colon - 1)
  local rest = string.sub(expr, colon + 1)
  if string.sub(rest, 1, 1) == "-" then
    return name, true, true, string.sub(rest, 2)
  end
  return name, true, false, rest
end

local function valid_var_name(name)
  if #name == 0 then
    return false
  end
  local first = string.byte(name, 1)
  if not ((first >= 65 and first <= 90) or (first >= 97 and first <= 122) or first == 95) then
    return false
  end
  for i = 2, #name do
    if not is_var_char(string.sub(name, i, i)) then
      return false
    end
  end
  return true
end

--- Interpolates ${VAR}, ${VAR:default}, and ${VAR:-default} inside a string.
-- Escaped \${VAR} sequences emit literal ${VAR}.
-- Returns: interpolated_string, errors_list (nil if none).
function M.interpolate_string(str, opts)
  if type(str) ~= "string" then
    return str, nil
  end
  local lookup = make_env_lookup(opts and opts.env)
  local allow_missing = (opts and opts.allow_missing) == true
  local out = {}
  local errors = {}
  local len = #str
  local i = 1

  while i <= len do
    local ch = string.sub(str, i, i)
    if ch == "\\" and string.sub(str, i + 1, i + 2) == "${" then
      out[#out + 1] = "${"
      i = i + 3
    elseif ch == "$" and string.sub(str, i + 1, i + 1) == "{" then
      local close_pos = find_matching_brace(str, i + 2)
      if not close_pos then
        errors[#errors + 1] = "unclosed interpolation placeholder at index " .. tostring(i)
        out[#out + 1] = string.sub(str, i)
        break
      end
      local expr = string.sub(str, i + 2, close_pos - 1)
      local name, has_default, empty_is_missing, default_val = parse_expr(expr)
      if not valid_var_name(name) then
        errors[#errors + 1] = "invalid environment variable name '" .. expr .. "'"
        out[#out + 1] = string.sub(str, i, close_pos)
      else
        local val = lookup(name)
        local missing = (val == nil) or (empty_is_missing and val == "")
        if not missing then
          out[#out + 1] = tostring(val)
        elseif has_default then
          out[#out + 1] = default_val
        elseif allow_missing then
          out[#out + 1] = string.sub(str, i, close_pos)
        else
          errors[#errors + 1] = "missing required environment variable '" .. name .. "'"
          out[#out + 1] = string.sub(str, i, close_pos)
        end
      end
      i = close_pos + 1
    else
      out[#out + 1] = ch
      i = i + 1
    end
  end

  if #errors > 0 then
    return table.concat(out), errors
  end
  return table.concat(out), nil
end

local function walk_table(value, path, opts, errors, seen)
  local t = type(value)
  if t == "string" then
    local expanded, str_errs = M.interpolate_string(value, opts)
    if str_errs then
      for i = 1, #str_errs do
        errors[#errors + 1] = {
          path = path,
          message = str_errs[i],
        }
      end
    end
    return expanded
  end
  if t ~= "table" then
    return value
  end
  if seen[value] then
    errors[#errors + 1] = {
      path = path,
      message = "circular table reference detected",
    }
    return {}
  end
  seen[value] = true
  local out = {}
  for k, v in pairs(value) do
    local child_path
    if type(k) == "number" then
      child_path = path .. "[" .. tostring(k) .. "]"
    elseif path == "$" then
      child_path = "$." .. tostring(k)
    else
      child_path = path .. "." .. tostring(k)
    end
    out[k] = walk_table(v, child_path, opts, errors, seen)
  end
  seen[value] = nil
  return out
end

--- Recursively interpolates all string values in a config table.
-- Does not mutate input. Returns: expanded_table, errors_list (nil if none).
function M.interpolate_table(tbl, opts)
  if type(tbl) ~= "table" then
    error("cfgweave.interpolate_table: expected table", 2)
  end
  local errors = {}
  local result = walk_table(tbl, "$", opts, errors, {})
  if #errors > 0 then
    return result, errors
  end
  return result, nil
end

return M
