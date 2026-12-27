# Changelog

All notable changes to `cfgweave` will be documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-12-27

### Added
- Zero-dependency Lua 5.1–5.4/LuaJIT library (`cfgweave`) and CLI (`bin/cfgweave`).
- Sandboxed config loader rejecting binary bytecode chunks across Lua 5.1–5.4 and LuaJIT.
- Layered deep-merge engine with cycle protection and `replace`/`append` array strategies.
- Single-pass `${VAR}`, `${VAR:default}`, and `${VAR:-default}` environment interpolator.
- Declarative schema validator (`type`, `required`, `default`, `min`/`max`, `enum`, `pattern`, `items`, nested `properties`, custom `validator`, `unknown_keys`).
- Deterministic pretty Lua and RFC 8259 JSON serializers.
- Standalone and `busted`-compatible test suite, example configs, LuaRocks rockspec, `.luacheckrc`, and GitHub Actions CI/maintenance workflows.
