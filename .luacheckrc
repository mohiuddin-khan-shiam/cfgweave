std = "lua54"
max_line_length = 120
allow_defined_top = true

files["spec/**/*.lua"] = {
  globals = {
    "describe",
    "it",
    "assert",
  },
}

files["bin/cfgweave"] = {
  read_globals = {
    "arg",
  },
}

files["src/cfgweave.lua"] = {
  read_globals = {
    "loadstring",
    "setfenv",
  },
}
