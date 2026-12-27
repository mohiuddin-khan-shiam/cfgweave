-- cfgweave.merge: deep copy, array detection, and layered deep merge
-- Compatible with Lua 5.1, 5.2, 5.3, 5.4, and LuaJIT.

local M = {}

local function is_positive_integer(n)
  return type(n) == "number"
    and n >= 1
    and n == math.floor(n)
    and n < math.huge
end

--- Returns true if value is a non-empty dense 1..n integer-keyed table.
function M.is_array(value)
  if type(value) ~= "table" then
    return false
  end
  local count = 0
  local max_index = 0
  for k, _ in pairs(value) do
    if not is_positive_integer(k) then
      return false
    end
    count = count + 1
    if k > max_index then
      max_index = k
    end
  end
  return count > 0 and count == max_index
end

--- Returns true if value is an integer number (compatible with Lua 5.1-5.4).
function M.is_integer(value)
  return type(value) == "number"
    and value == math.floor(value)
    and value > -math.huge
    and value < math.huge
end

local function copy_value(value, seen)
  if type(value) ~= "table" then
    return value
  end
  if seen[value] then
    error("cfgweave: circular table reference detected during deep_copy", 0)
  end
  local copy = {}
  seen[value] = true
  for k, v in pairs(value) do
    local ck = copy_value(k, seen)
    local cv = copy_value(v, seen)
    copy[ck] = cv
  end
  seen[value] = nil
  return copy
end

--- Creates a deep copy of a Lua value, rejecting cyclic tables.
function M.deep_copy(value)
  return copy_value(value, {})
end

local function merge_tables(base, override, array_strategy, seen_base, seen_over)
  if seen_base[base] or seen_over[override] then
    error("cfgweave: circular table reference detected during deep_merge", 0)
  end
  seen_base[base] = true
  seen_over[override] = true

  local result = M.deep_copy(base)
  for k, v in pairs(override) do
    local existing = result[k]
    if type(existing) == "table" and type(v) == "table" then
      local existing_arr = M.is_array(existing)
      local override_arr = M.is_array(v)
      if existing_arr and override_arr then
        if array_strategy == "append" then
          local combined = M.deep_copy(existing)
          for i = 1, #v do
            combined[#combined + 1] = M.deep_copy(v[i])
          end
          result[k] = combined
        else
          result[k] = M.deep_copy(v)
        end
      elseif not existing_arr and not override_arr then
        result[k] = merge_tables(existing, v, array_strategy, seen_base, seen_over)
      else
        result[k] = M.deep_copy(v)
      end
    else
      result[k] = M.deep_copy(v)
    end
  end

  seen_base[base] = nil
  seen_over[override] = nil
  return result
end

--- Deeply merges two tables without mutating either input.
-- opts.array_strategy: "replace" (default) or "append".
function M.deep_merge(base, override, opts)
  if type(base) ~= "table" then
    error("cfgweave.deep_merge: base must be a table", 2)
  end
  if type(override) ~= "table" then
    error("cfgweave.deep_merge: override must be a table", 2)
  end
  local strategy = (opts and opts.array_strategy) or "replace"
  if strategy ~= "replace" and strategy ~= "append" then
    error("cfgweave.deep_merge: unsupported array_strategy: " .. tostring(strategy), 2)
  end
  return merge_tables(base, override, strategy, {}, {})
end

--- Merges an ordered array of layer tables from lowest to highest precedence.
function M.merge_all(layers, opts)
  if type(layers) ~= "table" then
    error("cfgweave.merge_all: layers must be a table", 2)
  end
  local acc = {}
  for i = 1, #layers do
    acc = M.deep_merge(acc, layers[i], opts)
  end
  return acc
end

return M
