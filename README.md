# cfgweave

Lightweight, zero-dependency, embeddable Lua configuration loader, layered table deep-merger, `${ENV:default}` interpolator, declarative schema validator, and deterministic Lua/JSON serializer — compatible across **Lua 5.1, 5.2, 5.3, 5.4, and LuaJIT**.

> **Verification Status:** `NOT EXECUTED LOCALLY (Lua SDK unavailable — CI-pending)`. All source, test, rockspec, and workflow files were authored and hand-audited carefully; execution of `luacheck` and `lua spec/test_cfgweave.lua` across Lua versions will occur in GitHub Actions CI.

## Features

- **Sandboxed Config Loading (`load_file`, `load`):** Rejects binary Lua bytecode (`\027`) and executes config files inside an empty environment table using `loadstring`+`setfenv` on Lua 5.1/LuaJIT and `load(..., "t", env)` on Lua 5.2–5.4.
- **Layered Deep Merging (`deep_merge`, `merge_all`, `deep_copy`):** Recursively merges map tables without mutating inputs, detects circular references, and supports `array_strategy = "replace"` or `"append"`.
- **Environment Interpolation (`interpolate_string`, `interpolate_table`):** Single-pass scanner supporting `${VAR}`, `${VAR:default}`, `${VAR:-default}` (treats empty string as missing), colons inside defaults (e.g., URLs), and escaped `\${VAR}`.
- **Declarative Schema Validator (`validate`, `format_errors`):** Supports `type` (`string`, `number`, `integer`, `boolean`, `table`, `array`, or union arrays), `required`, `default`, `min`/`max` (value or length), `enum`, `pattern`, `items`, nested `properties`, custom `validator`, and `unknown_keys` policy (`allow`, `warn`, `error`).
- **Deterministic Serializers (`to_lua`, `to_json`):** Sorted-key pretty Lua (`return { ... }`) and RFC 8259 JSON serializers with version-independent escaping and cycle / `NaN` / `inf` rejection. *(Empty Lua tables serialize as `{}` in JSON.)*
- **CLI (`bin/cfgweave`):** `merge`, `validate`, and `render` commands with CI-friendly exit codes (`0` valid, `1` validation error, `2` usage/file/syntax error).

## Quick Start

```bash
# Run standalone tests (zero external frameworks required; also busted-compatible)
lua spec/test_cfgweave.lua

# Lint with luacheck
luacheck src spec bin/cfgweave examples

# Validate layered example configs
lua bin/cfgweave validate examples/base.lua examples/prod.lua --schema examples/schema.lua --unknown error

# Render merged config as JSON
APP_HOST=10.0.0.5 lua bin/cfgweave render examples/base.lua examples/prod.lua --schema examples/schema.lua --format json
```

## Library Usage

```lua
local cfgweave = require("cfgweave")

local schema = cfgweave.load_file("examples/schema.lua")
local config, report = cfgweave.load(
  { "examples/base.lua", "examples/prod.lua" },
  {
    schema = schema,
    unknown_keys = "error",
    array_strategy = "replace",
  }
)

if not report.ok then
  io.stderr:write(cfgweave.format_errors(report.errors) .. "\n")
  os.exit(1)
end

print(cfgweave.to_json(config, { indent = 2 }))
```

## Project Layout

```text
cfgweave-0.1.0-1.rockspec   LuaRocks package spec
bin/cfgweave                CLI entrypoint
src/cfgweave.lua            Public module & sandboxed loader
src/cfgweave/
  merge.lua                 deep_copy, is_array, is_integer, deep_merge, merge_all
  interpolate.lua           ${VAR}, ${VAR:default}, ${VAR:-default} scanner
  schema.lua                Declarative schema validator & error formatter
  serialize.lua             Deterministic Lua & RFC 8259 JSON serializers
  cli.lua                   CLI subcommands & exit codes
spec/test_cfgweave.lua      Standalone & busted-compatible test suite
examples/                   base.lua, prod.lua, schema.lua
```

## License

MIT — Copyright (c) 2026 S. M. Mohiuddin Khan Shiam. See [LICENSE](LICENSE).
