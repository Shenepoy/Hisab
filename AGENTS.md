# Agent instructions

Product builds: **foss** (public local-only), **test** (staging cloud before
publish), **cloud** (production private backend).

Hosted IDs: **test** `com.shenepoy.hisab.debug`, **cloud** `com.shenepoy.hisab`.
Public HEAD foss uses those same base IDs. Overlay foss adds `.foss` so a
composed foss APK does not replace them.

Receipt / scanner AI ships in **test** and **cloud** only. Read
`hisab-cloud/docs/RECEIPT_AI.md` before changing OCR, Nano, or hosted AI.
PostHog ships in **test** and **cloud** only. Read
`hisab-cloud/docs/POSTHOG.md` before changing analytics or session replay.
In-app debug MCP: `hisab-cloud/docs/DEV_MCP.md`.
Receipt mode `cloud` is Hisab-hosted AI, not the cloud product. **foss** stays
`off` / `local`.

## PolyScreen emulator interaction

For emulator/device UI interaction and validation, use `polyscreen-mcp` according
to the inherited `Projects/AGENTS.md` rule:

- Discover the exact device with `mobile_devices_list` and the logical display
  with `mobile_displays_list`; pass that display ID to launch, UI, input, and
  capture operations.
- Prefer semantic PolyScreen UI tools: `mobile_app_launch`,
  `mobile_ui_find`/`mobile_ui_wait`, `mobile_input_tap`, `mobile_input_swipe`,
  `mobile_input_text`, and `mobile_screen_capture`.
- Use raw `adb` for build/install, diagnostics, or unsupported capabilities. If
  ADB performs UI interaction, record the fallback in validation notes.
