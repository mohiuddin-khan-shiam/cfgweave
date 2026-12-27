# Contributing to cfgweave

Thank you for contributing to `cfgweave`!

## Guidelines

1. Keep runtime dependencies at zero — pure Lua standard library only.
2. Preserve compatibility across Lua 5.1, 5.2, 5.3, 5.4, and LuaJIT (avoid `goto`, bitwise operators, `//`, `math.type`, and `\x`/`\u`/`\z` escapes).
3. Keep `luacheck src spec bin/cfgweave examples` clean.
4. Keep `spec/test_cfgweave.lua` runnable both standalone (`lua spec/test_cfgweave.lua`) and under `busted`.
5. Update `README.md` and `CHANGELOG.md` for user-visible behavior changes.
