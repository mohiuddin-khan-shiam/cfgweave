-- cfgweave.schema: declarative config validation and default normalization
-- Compatible with Lua 5.1, 5.2, 5.3, 5.4, and LuaJIT.

local merge = require("cfgweave.merge")

local M = {}

local function add_issue(list, path, rule, message)
  list[#list + 1] = {
    path = path,
    rule = rule,
    message = message,
  }
end

local function join_path(parent, key)
  if type(key) == "number" then
    return parent .. "[" .. tostring(key) .. "]"
  end
  if parent == "" then
    return tostring(key)
  end
  return parent .. "." .. tostring(key)
end

local function matches_single_type(value, expected)
  if expected == "integer" then
    return merge.is_integer(value)
  elseif expected == "array" then
    return type(value) == "table" and (next(value) == nil or merge.is_array(value))
  elseif expected == "table" then
    return type(value) == "table"
  elseif expected == "nil" then
    return value == nil
  end
  return type(value) == expected
end

local function value_type_label(value)
  if value == nil then
    return "nil"
  end
  if merge.is_integer(value) then
    return "integer"
  end
  if type(value) == "table" and merge.is_array(value) then
    return "array"
  end
  return type(value)
end

local function check_type(value, spec)
  if type(spec) == "string" then
    return matches_single_type(value, spec), spec
  elseif type(spec) == "table" then
    for i = 1, #spec do
      if matches_single_type(value, spec[i]) then
        return true, nil
      end
    end
    return false, table.concat(spec, " | ")
  end
  return true, nil
end

local function contains_enum(enum_list, value)
  for i = 1, #enum_list do
    if enum_list[i] == value then
      return true
    end
  end
  return false
end

local function format_enum(enum_list)
  local parts = {}
  for i = 1, #enum_list do
    parts[i] = tostring(enum_list[i])
  end
  return table.concat(parts, ", ")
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

local validate_object
local validate_value

validate_value = function(value, rule, path, unknown_policy, errors, warnings)
  if value == nil then
    if rule.default ~= nil then
      value = merge.deep_copy(rule.default)
    elseif rule.required then
      add_issue(errors, path, "required", "missing required field")
      return nil
    else
      return nil
    end
  end

  if rule.type ~= nil then
    local ok, expected_label = check_type(value, rule.type)
    if not ok then
      add_issue(
        errors,
        path,
        "type",
        "expected " .. tostring(expected_label) .. ", got " .. value_type_label(value)
      )
      return value
    end
  end

  if rule.enum ~= nil and not contains_enum(rule.enum, value) then
    add_issue(
      errors,
      path,
      "enum",
      "value '" .. tostring(value) .. "' is not in allowed enum [" .. format_enum(rule.enum) .. "]"
    )
  end

  if type(value) == "number" then
    if rule.min ~= nil and value < rule.min then
      add_issue(errors, path, "min", "value " .. tostring(value) .. " is less than min " .. tostring(rule.min))
    end
    if rule.max ~= nil and value > rule.max then
      add_issue(errors, path, "max", "value " .. tostring(value) .. " exceeds max " .. tostring(rule.max))
    end
  elseif type(value) == "string" then
    if rule.min ~= nil and #value < rule.min then
      add_issue(errors, path, "min", "length " .. tostring(#value) .. " is less than min " .. tostring(rule.min))
    end
    if rule.max ~= nil and #value > rule.max then
      add_issue(errors, path, "max", "length " .. tostring(#value) .. " exceeds max " .. tostring(rule.max))
    end
    if rule.pattern ~= nil and not string.find(value, rule.pattern) then
      add_issue(
        errors,
        path,
        "pattern",
        "value '" .. value .. "' does not match pattern '" .. rule.pattern .. "'"
      )
    end
  elseif type(value) == "table" then
    if rule.items ~= nil then
      if rule.min ~= nil and #value < rule.min then
        add_issue(
          errors,
          path,
          "min",
          "array length " .. tostring(#value) .. " is less than min " .. tostring(rule.min)
        )
      end
      if rule.max ~= nil and #value > rule.max then
        add_issue(
          errors,
          path,
          "max",
          "array length " .. tostring(#value) .. " exceeds max " .. tostring(rule.max)
        )
      end
      for i = 1, #value do
        value[i] = validate_value(
          value[i],
          rule.items,
          join_path(path, i),
          unknown_policy,
          errors,
          warnings
        )
      end
    end
    local nested_schema = rule.properties or rule.fields
    if nested_schema ~= nil then
      local nested_policy = rule.unknown_keys or unknown_policy
      value = validate_object(value, nested_schema, path, nested_policy, errors, warnings)
    end
  end

  if rule.validator ~= nil then
    local ok, err_msg = rule.validator(value, path)
    if not ok then
      add_issue(errors, path, "validator", err_msg or "custom validator failed")
    end
  end

  return value
end

validate_object = function(obj, schema, path, unknown_policy, errors, warnings)
  local normalized = merge.deep_copy(obj)
  local schema_keys = sorted_keys(schema)

  for i = 1, #schema_keys do
    local key = schema_keys[i]
    local rule = schema[key]
    local field_path = join_path(path, key)
    normalized[key] = validate_value(
      normalized[key],
      rule,
      field_path,
      unknown_policy,
      errors,
      warnings
    )
  end

  if unknown_policy == "warn" or unknown_policy == "error" then
    local obj_keys = sorted_keys(normalized)
    for i = 1, #obj_keys do
      local key = obj_keys[i]
      if schema[key] == nil then
        local field_path = join_path(path, key)
        if unknown_policy == "error" then
          add_issue(errors, field_path, "unknown_key", "unknown configuration key")
        else
          add_issue(warnings, field_path, "unknown_key", "unknown configuration key")
        end
      end
    end
  end

  return normalized
end

--- Validates config table against a declarative schema map.
-- opts.unknown_keys: "allow" (default), "warn", or "error".
-- Returns: ok (boolean), errors (array), normalized (table), warnings (array).
function M.validate(config, schema, opts)
  if type(config) ~= "table" then
    error("cfgweave.validate: config must be a table", 2)
  end
  if type(schema) ~= "table" then
    error("cfgweave.validate: schema must be a table", 2)
  end
  local unknown_policy = (opts and opts.unknown_keys) or "allow"
  if unknown_policy ~= "allow" and unknown_policy ~= "warn" and unknown_policy ~= "error" then
    error("cfgweave.validate: invalid unknown_keys policy: " .. tostring(unknown_policy), 2)
  end
  local errors = {}
  local warnings = {}
  local normalized = validate_object(config, schema, "", unknown_policy, errors, warnings)
  return #errors == 0, errors, normalized, warnings
end

--- Formats a list of validation errors or warnings as readable lines.
function M.format_errors(issues)
  local lines = {}
  for i = 1, #issues do
    local issue = issues[i]
    lines[i] = "[" .. tostring(issue.rule) .. "] " .. tostring(issue.path) .. ": " .. tostring(issue.message)
  end
  return table.concat(lines, "\n")
end

return M
