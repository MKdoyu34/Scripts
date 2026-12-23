# OpenCode AI v2 (Modular Roblox Luau AI Agent)

## Folder Contents
- `loader.lua` — Main entry point where you connect your raw GitHub/CDN `loadstring` URLs (or run directly from executor `workspace/OpenCodeAI_v2/`).
- `themes.lua` — 12 Glass UI themes (`Dark` default, `Light`, `Crimson`, `Sunrise`, `MoonLight`, `Midnight OLED`, `Ocean Glass`, `Emerald`, `Dracula`, `Nord`, `Rose Glass`, `Cyberpunk`).
- `icons.lua` — WindUI (`Footagesus/Icons`) loader for `lucide`, `gravity`, `geist`, `solar`, `craft`, and `sfsymbols` with **no Unicode/text fallbacks**.
- `tools.lua` — JSON tool schemas + DuckDuckGo no-key search, `roblox_docs_search`, `get_game_info`, `get_player_info`, `get_performance_stats`, `search_game_instances`, `inspect_instance`, `get_script_source`, `run_luau`, `math_eval`, `format_json`, full filesystem CRUD, and visible virtual mouse Computer-Use (`computer_mouse`, `computer_key`).
- `providers.lua` — Default Pokemon-card providers (`OpenAI`, `Google DeepMind`, `Anthropic`), Custom providers, auto model fetching, presets, and LLM API adapters.
- `cleanup.lua` — Tracks connections, tweens, instances, and caches to prevent stacking/lag, plus automatic teardown on close or re-execution.
- `ui.lua` — Glass UI frontend with File Attachment Picker (far-left paperclip button), Multi-Agent Orchestration warning modal, Settings, and Pokemon-card providers.

## How to Run
### Option A: Local (Executor Workspace)
1. Extract the `OpenCodeAI_v2/` folder into your executor's `workspace/` folder.
2. Execute `loader.lua` (`USE_LOCAL_IF_AVAILABLE = true` is already enabled).

### Option B: Hosted (`loadstring` links)
1. Upload the `.lua` files to your GitHub repo.
2. Replace the `YOUR_USER/YOUR_REPO` URLs in `loader.lua`.
3. Run:
   ```lua
   loadstring(game:HttpGet("https://raw.githubusercontent.com/YOUR_USER/YOUR_REPO/main/loader.lua"))()
   ```

## Executor Notes
- **File Picker (`paperclip` button)**: Roblox executors sandbox filesystem access to their `workspace/` directory (they cannot read OS `Downloads/` outside the workspace unless moved in).
- **`get_script_source`**: Requires an executor with `decompile()`.
- **Computer-Use (`computer_mouse` / `computer_key`)**: The visible glowing `AI Cursor` always animates smoothly on screen; real OS/game input dispatch uses `VirtualInputManager` or `mouse1click` when supported.
