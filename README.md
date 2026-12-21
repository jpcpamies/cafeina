# Cafeína

Small macOS app that keeps the Mac awake while it is active.

- A click on the Dock icon opens the panel; its switch turns caffeine on or off.
- On: a `caffeinate -dims` child process blocks system sleep, display sleep, the screen saver and disk idle. Off: macOS follows the user's own settings again. Nothing is written with `pmset`.
- The Dock icon shows a white plate with a dot: green = on, red = off.
- Each row of the panel shows the live system setting and deep-links to its exact place in System Settings.

## Build and install

```bash
./build.sh
```

Compiles `main.swift`, generates the icon from `icon.swift`, signs with the local "Jordi Local Code Signing" identity (ad hoc if missing) and installs `Cafeína.app` in `/Applications`.

## Files

- `main.swift` — app, Dock tile badge and SwiftUI panel.
- `icon.swift` — icon generator (Jordi's icon style: white tile, lilac-to-blue coffee bean, glass groove).
- `Info.plist`, `build.sh`.
