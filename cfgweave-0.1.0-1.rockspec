rockspec_format = "3.0"
package = "cfgweave"
version = "0.1.0-1"

source = {
  url = "git+https://github.com/smmohiuddinkhanshiam/cfgweave.git",
  tag = "v0.1.0",
}

description = {
  summary = "Embeddable Lua config loader, layered deep-merger, schema validator, env interpolator, and Lua/JSON serializer",
  detailed = [[
    cfgweave is a lightweight, zero-dependency Lua library and CLI for loading
    sandboxed Lua config layers, deep-merging tables, interpolating ${ENV:default}
    placeholders, validating against declarative schemas, and serializing
    normalized output as deterministic Lua or JSON. Compatible with Lua 5.1,
    5.2, 5.3, 5.4, and LuaJIT.
  ]],
  homepage = "https://github.com/smmohiuddinkhanshiam/cfgweave",
  license = "MIT",
}

dependencies = {
  "lua >= 5.1, < 5.5",
}

build = {
  type = "builtin",
  modules = {
    ["cfgweave"] = "src/cfgweave.lua",
    ["cfgweave.merge"] = "src/cfgweave/merge.lua",
    ["cfgweave.interpolate"] = "src/cfgweave/interpolate.lua",
    ["cfgweave.schema"] = "src/cfgweave/schema.lua",
    ["cfgweave.serialize"] = "src/cfgweave/serialize.lua",
    ["cfgweave.cli"] = "src/cfgweave/cli.lua",
  },
  install = {
    bin = {
      cfgweave = "bin/cfgweave",
    },
  },
}
