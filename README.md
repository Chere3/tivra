# FocusFlow

Native macOS Pomodoro app (SwiftUI) with:
- Raycast Focus integration (deeplinks)
- Do Not Disturb integration via Apple Shortcuts

## Why this architecture

- **Native SwiftUI app** for macOS UX conventions.
- **Services abstraction** (`RaycastFocusControlling`, `DNDControlling`) for testability and future extension.
- **Feature-first folders** (`Features/Timer`, `Features/Settings`) for maintainability.

## Requirements

- macOS 14+
- Xcode 16+
- Raycast installed (with Focus enabled)

## Setup

1. Generate project:
   ```bash
   cd /Users/diego/Documents/Proyectos/focusflow
   xcodegen generate
   ```
2. Open `FocusFlow.xcodeproj` in Xcode.
3. Create two Shortcuts in Apple Shortcuts:
   - `Focus On`  -> Set Focus / Do Not Disturb ON
   - `Focus Off` -> Set Focus / Do Not Disturb OFF
4. Build and run.

## Raycast deeplink behavior

The app uses:
- `raycast://focus/start?...`
- `raycast://focus/complete`

Reference: https://manual.raycast.com/focus

## Roadmap

- [ ] Menu bar app mode
- [ ] Session history + stats
- [ ] Local notifications for phase changes
- [ ] Custom presets (25/5, 50/10, etc.)
- [ ] Automatic persistence of settings

## Notes

If app opens but doesn't control DND, verify shortcut names in Settings match exactly.
