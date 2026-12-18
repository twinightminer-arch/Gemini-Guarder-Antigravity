# Gemini Guarder for Antigravity 0.1.4

- Support Antigravity 2.41.3.0 Hub SPA routes (`/c/...`, `/customizations`, `/sidecars`, etc.) in `cdp.mjs` while keeping loopback origin and non-auth safeguards, and reuse the CDP session across SPA navigation without flickering the docked Gemini window.
- Fix Antigravity 2.41.3.0 smart titlebar adaptation (`@container/titlebar`), top-right `[data-testid="window-controls-reserve"]` and `bg-[var(--shell-canvas)]` purple bleed, bottom composer fade mask, and transparent video wallpaper backdrop on Plugins (`/customizations`) and Automations (`/sidecars`).
- Fix React Portal menus, dialogs, and cards (`body > .agy-overlay`, `[role="dialog"]`, `[role="menu"]`, `[role="listbox"]`, `.settings-modal-container`) so light-purple/white low-contrast text is eliminated across all host themes.
- Add `assets/logo.png` to `antigravity-plugin/plugin.json` for official Plugins list icon display, and sync `run.mjs` with `%USERPROFILE%\.gemini\config\config.json` so disabling `gemini-guarder` cleanly detaches and restores the original host UI.
- Expand `dictionary.tsv` to 344 validated entries covering Plugins and Automations views, and add `ANTIGRAVITY_HANDOFF.md`.
