# MK-Agent

A modern ChatGPT-style Glass UI AI Chatbot and autonomous agent for Roblox executors. Modular Luau: `loader.lua` + `UI.lua` + `Providers.lua` + `Tools.lua` + `Agent.lua` + `Cleanup.lua` + `Config.lua` + `Http.lua`.

## Quick start (local workspace)

1. Copy the `MK-Agent/` folder into your executor `workspace/` folder.
2. Run `MK-Agent/loader.lua` (or paste its contents into your executor). It prefers local files when `USE_LOCAL_IF_AVAILABLE = true`.
3. Open the UI with the toggle key (default RightShift). Complete onboarding, add an API key in Settings > Providers, Fetch Models, pick a model, then chat.

## GitHub hosting

1. Push this repo with the `MK-Agent/` folder at the root of a branch (e.g. `main`).
2. In `loader.lua`, set the single value `GITHUB_DIR_URL` to your directory URL, e.g. `https://github.com/YOURNAME/YOURREPO/tree/main/MK-Agent`.
3. Run the loader from your executor. It converts the URL to the GitHub contents API, downloads each `.lua` via its raw URL, and falls back to a built-in module list if the API is rate-limited. It always skips `loader.lua` itself and guards against double-mount with `getgenv().MKAgent_Loading`.

## Executor sandbox notes

- Filesystem access is sandboxed to `workspace/`. `listfiles`, `readfile`, `writefile`, `makefolder`, etc. only see `workspace/`. Config persists to `MK-Agent/config.json`.
- HTTP uses the first available executor request API (`syn.request`, `http.request`, `http_request`, `fluxus.request`, `request`) and falls back to `HttpService`. Some executors block `HttpService`; an executor HTTP API is recommended.
- `decompile`, `VirtualInputManager`, `mouse1click`/`mousemoveabs` are capability-gated. Tools report clearly when real input is unavailable instead of faking success.
- Icons load from WindUI Footagesus/Icons `Main-v2.lua` (fallback `Main.lua`) and render as `ImageLabel` only.

## Features

- 12 Glass themes, 6 WindUI icon packs (lucide, gravity, geist, solar, craft, sfsymbols), resizable/draggable window, floating pill with stacked badges (blue count 9+, red error, amber pending), 3x3 smooth-fade typing/thinking indicator (0.25s per cell, 0.5s standalone loop delay).
- Providers: 3 locked defaults (OpenAI, Google DeepMind, Anthropic), 7 one-click presets (OpenRouter, Groq, DeepSeek, Mistral, xAI, Together AI, NVIDIA NIM), custom cards with Pencil/X edit mode, auto model fetching, per-model thinking discovery (provider metadata, then models.dev, then Model default), RPM/RPD/RPMonth limits enforced before dispatch.
- Tools: native JSON tool calls plus inline `<TOOL_USE>` blocks in thinking or text, parallel execution, continuous/Unlimited loops, ask-user, chat-compaction, DuckDuckGo search, Roblox Docs, Computer-Use with visible AI cursor. Custom `.json` tools load from `MK-Agent/tools/`.
- Multi-Agent Orchestration (warning-gated): Agent A drafts, Agent B reviews/finalizes, direct agent-to-agent communication on one or two providers.
- Cleanup & Optimizer: `Optimize()` prunes dead connections, finished tweens, orphaned refs and stale caches; `DestroyAll()` tears down on close/re-execution.

## Files

- `loader.lua` - single-URL loader, local fallback, double-mount guard, teardown of previous instance.
- `UI.lua` - all visuals: window, sidebar, feed, composer, settings, provider cards, onboarding, notifications, cursor, indicator, badges.
- `Providers.lua` - registry, presets, rate limits, model fetching, thinking discovery, OpenAI/Gemini/Anthropic adapters.
- `Tools.lua` - 24 built-in tools, JSON schema loading, TOOL_USE parser, parallel execution, device input.
- `Agent.lua` - chat loop, multi-step orchestration, multi-agent flow, compaction.
- `Cleanup.lua` - connection/tween/instance/cache tracking, Optimize, DestroyAll.
- `Config.lua` - JSON persistence, defaults-only-fill loading.
- `Http.lua` - unified executor HTTP wrapper.
- `tools/*.json` - tool schemas (auto-generated if missing).
