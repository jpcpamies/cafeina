// Cafeína — keeps the Mac awake while active.
//
// - A click on the Dock icon only opens the panel; its switch turns caffeine ON or OFF.
// - ON: a `caffeinate -dims` child holds the system's power assertions, so the Mac
//   does not sleep, the display stays on (no screen saver, no lock) and disks do not idle.
// - OFF (or app quit): the child is stopped and macOS goes back to the user's own
//   Energy settings. Nothing is written with pmset, so there is nothing to restore.
// - The Dock icon shows a white plate with a dot: green = ON, red = OFF.
// - Every click also shows a small window listing what is blocked and what is back to
//   the user's own settings (read live from pmset and the screen saver preferences).
//
// Updates: Sparkle (Contents/Frameworks) reads the feed named in Info.plist at launch and
// once a day, shows the new version and replaces the app.
//
// Development helper:
//   Cafeina --snapshot out.png   draws the panel into a PNG and quits (no updates, no caffeinate).
import AppKit
import Sparkle
import SwiftUI

final class TileView: NSView {
    var active = false
    private let icon = NSApp.applicationIconImage!

    override func draw(_ dirtyRect: NSRect) {
        icon.draw(in: bounds)
        // Same badge as "Notas Notebook LM": white rounded plate, bottom right, dot inside.
        let s = bounds.width * 0.36
        let r = NSRect(x: bounds.maxX - s - bounds.width * 0.04, y: bounds.minY + bounds.width * 0.04, width: s, height: s)
        let plate = NSBezierPath(roundedRect: r, xRadius: s * 0.26, yRadius: s * 0.26)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowBlurRadius = s * 0.08
        shadow.shadowOffset = NSSize(width: 0, height: -s * 0.03)
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.set()
        NSColor.white.setFill()
        plate.fill()
        NSGraphicsContext.restoreGraphicsState()

        let d = s * 0.46
        let color = active
            ? NSColor(srgbRed: 0.16, green: 0.72, blue: 0.33, alpha: 1)   // green: caffeine ON
            : NSColor(srgbRed: 0.92, green: 0.22, blue: 0.20, alpha: 1)   // red: caffeine OFF
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: r.midX - d / 2, y: r.midY - d / 2, width: d, height: d)).fill()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation, SPUStandardUserDriverDelegate {
    /// Sparkle: looks for a newer version, shows its own window and replaces the app. Off in snapshots.
    private var updater: SPUStandardUpdaterController?
    private let tile = TileView()
    private var caffeinate: Process?
    private var isActive: Bool { caffeinate?.isRunning == true }

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.dockTile.contentView = tile
        buildMenu()
        updateTile(); showInfo()   // opening the app only shows the panel
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            return snapshot(to: CommandLine.arguments[i + 1])
        }
        ejectInstallerDisk()
        // Sparkle checks once a day on its own (Info.plist); this adds a quiet check at every launch.
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
        updater = controller
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if controller.updater.automaticallyChecksForUpdates { controller.updater.checkForUpdatesInBackground() } }
    }

    // MARK: updates

    @objc private func checkForUpdates() { panel?.close(); updater?.checkForUpdates(nil) }
    @objc private func toggleAutomaticUpdates() { updater?.updater.automaticallyChecksForUpdates.toggle() }

    /// The panel floats above every window: it steps aside so it never covers Sparkle's.
    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        panel?.close()
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(toggleAutomaticUpdates) {
            item.state = updater?.updater.automaticallyChecksForUpdates == true ? .on : .off
            return updater != nil
        }
        if item.action == #selector(checkForUpdates) { return updater != nil }
        return true
    }

    private func buildMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Acerca de Cafeína", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Buscar actualizaciones…", action: #selector(checkForUpdates), keyEquivalent: "")
        menu.addItem(withTitle: "Buscar actualizaciones automáticamente", action: #selector(toggleAutomaticUpdates), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Ocultar Cafeína", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        menu.addItem(withTitle: "Salir de Cafeína", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let bar = NSMenu(), item = NSMenuItem()
        item.submenu = menu
        bar.addItem(item)
        NSApp.mainMenu = bar
    }

    /// Once the app runs from somewhere else the installer disk is no longer needed, and while it
    /// stays mounted macOS lists the copy inside it as a second app. Sparkle's own mounts are hidden.
    private func ejectInstallerDisk() {
        let own = Bundle.main.bundleURL.resolvingSymlinksInPath().path
        let name = Bundle.main.bundleURL.lastPathComponent
        guard let id = Bundle.main.bundleIdentifier else { return }
        DispatchQueue.global(qos: .utility).async {
            let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeIsReadOnlyKey], options: [.skipHiddenVolumes]) ?? []
            for volume in volumes where volume.path.hasPrefix("/Volumes/") && !own.hasPrefix(volume.path + "/") {
                guard (try? volume.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly == true,
                      Bundle(url: volume.appendingPathComponent(name))?.bundleIdentifier == id else { continue }
                try? NSWorkspace.shared.unmountAndEjectDevice(at: volume)
            }
        }
    }

    private func snapshot(to path: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
            if let view = panel?.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            }
            NSApp.terminate(nil)
        }
    }

    // Click on the Dock icon while the app is open: show the panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showInfo()   // a click never toggles: the switch in the panel does
        return false
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let m = NSMenu()
        let status = NSMenuItem(title: isActive ? "Cafeína activa: el Mac no se duerme" : "Cafeína inactiva: ahorro de energía normal",
                                action: nil, keyEquivalent: "")
        status.isEnabled = false
        m.addItem(status)
        m.addItem(.separator())
        m.addItem(NSMenuItem(title: isActive ? "Desactivar" : "Activar", action: #selector(menuToggle), keyEquivalent: ""))
        return m
    }

    @objc private func menuToggle() { if isActive { deactivate() } else { activate() }; showInfo() }

    func applicationWillTerminate(_ n: Notification) { deactivate() }

    private func activate() {
        guard !isActive else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        // -d display, -i idle sleep, -m disks, -s system sleep on AC; -w: ends by itself if this app dies.
        p.arguments = ["-dims", "-w", String(ProcessInfo.processInfo.processIdentifier)]
        p.terminationHandler = { [weak self] _ in DispatchQueue.main.async { self?.updateTile() } }
        do { try p.run(); caffeinate = p } catch {
            caffeinate = nil
            let a = NSAlert()
            a.messageText = "No se ha podido activar Cafeína"
            a.informativeText = error.localizedDescription
            a.runModal()
        }
        updateTile()
    }

    private func deactivate() {
        if let p = caffeinate, p.isRunning { p.terminate(); p.waitUntilExit() }
        caffeinate = nil
        updateTile()
    }

    // MARK: info panel (SwiftUI, see InfoView)

    private let model = InfoModel()
    private var panel: NSPanel?

    private func run(_ tool: String, _ args: [String]) -> String {
        let p = Process(); p.executableURL = URL(fileURLWithPath: tool); p.arguments = args
        let out = Pipe(); p.standardOutput = out; p.standardError = out   // sysadminctl answers on stderr
        guard (try? p.run()) != nil else { return "" }
        let d = out.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        return String(data: d, encoding: .utf8) ?? ""
    }

    /// Reads the user's own settings live (pmset, screen saver preferences).
    private func readSettings() -> [SettingRow] {
        let pm = run("/usr/bin/pmset", ["-g"])
        func pmValue(_ key: String) -> Int? {
            for line in pm.split(separator: "\n") {
                let f = line.split(separator: " ")
                if f.count >= 2, f[0] == key { return Int(f[1]) }
            }
            return nil
        }
        func words(_ m: Int?) -> String { m.map { $0 == 0 ? "Nunca" : "\($0) min" } ?? "Según Ajustes" }
        let saver = Int(run("/usr/bin/defaults", ["-currentHost", "read", "com.apple.screensaver", "idleTime"])
            .trimmingCharacters(in: .whitespacesAndNewlines)).map { $0 / 60 }
        // System Settings panes where each setting lives (Battery on laptops, Energy on desktops).
        let lock = "com.apple.Lock-Screen-Settings.extension"
        let power = run("/usr/bin/pmset", ["-g", "batt"]).contains("InternalBattery")
            ? "com.apple.Battery-Settings.extension?options" : "com.apple.Energy-Settings.extension"  // ?options opens the Options sheet
        // Password delay after the screen saver starts or the display turns off.
        let lockOut = run("/usr/sbin/sysadminctl", ["-screenLock", "status"])
        var lockWords = "Según Ajustes"
        if lockOut.contains("is off") { lockWords = "Sin contraseña" }
        else if lockOut.contains("immediate") { lockWords = "Contraseña al instante" }
        else if let r = lockOut.range(of: #"delay is (\d+) seconds"#, options: .regularExpression),
                let secs = Int(lockOut[r].split(separator: " ")[2]) {
            lockWords = secs < 60 ? "Contraseña a los \(secs) s" : "Contraseña a los \(secs / 60) min"
        }
        return [
            SettingRow(symbol: "moon.zzz.fill", tint: .indigo, title: "Reposo del Mac", value: words(pmValue("sleep")), pane: power),
            SettingRow(symbol: "display", tint: .blue, title: "Apagado de la pantalla", value: words(pmValue("displaysleep")), pane: lock + "?DisplayOff"),
            SettingRow(symbol: "sparkles.tv.fill", tint: .teal, title: "Inicio del salvapantallas", value: words(saver), pane: "com.apple.Wallpaper-Settings.extension?ScreenSaver"),  // anchor opens the Screen Saver sheet
            SettingRow(symbol: "lock.fill", tint: .gray, title: "Bloqueo por inactividad", value: lockWords, pane: lock + "?Password"),
            SettingRow(symbol: "internaldrive.fill", tint: .orange, title: "Reposo de los discos", value: words(pmValue("disksleep")), pane: power),
        ]
    }

    private func showInfo() {
        model.rows = readSettings()
        model.active = isActive
        if panel == nil {
            model.onToggle = { [weak self] on in
                guard let self = self else { return }
                if on { self.activate() } else { self.deactivate() }
                self.model.active = self.isActive
            }
            model.onClose = { [weak self] in self?.panel?.close() }
            model.onUpdates = { [weak self] in self?.checkForUpdates() }
            let host = NSHostingController(rootView: InfoView(model: model))
            let p = NSPanel(contentViewController: host)
            p.styleMask = [.titled, .closable, .fullSizeContentView]
            p.titleVisibility = .hidden
            p.titlebarAppearsTransparent = true
            p.isMovableByWindowBackground = true
            p.isReleasedWhenClosed = false
            p.level = .floating
            p.backgroundColor = .clear
            p.standardWindowButton(.miniaturizeButton)?.isHidden = true
            p.standardWindowButton(.zoomButton)?.isHidden = true
            p.setContentSize(host.view.fittingSize)
            // While the panel is open, re-read the settings so changes made in System Settings show up live.
            Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                guard let self = self, self.panel?.isVisible == true else { return }
                let fresh = self.readSettings()
                if fresh.map(\.value) != self.model.rows.map(\.value) { self.model.rows = fresh }
            }
            p.center()
            panel = p
        }
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
    }

    private func updateTile() {
        tile.active = isActive
        NSApp.dockTile.display()
    }
}

// MARK: - Info panel

struct SettingRow: Identifiable {
    let id = UUID()
    let symbol: String, tint: Color, title: String, value: String, pane: String
}

final class InfoModel: ObservableObject {
    @Published var active = false
    @Published var rows: [SettingRow] = []
    var onToggle: (Bool) -> Void = { _ in }
    var onClose: () -> Void = {}
    var onUpdates: () -> Void = {}
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
}

/// Window background: the system's translucent material, like a native panel.
struct Glass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .popover; v.blendingMode = .behindWindow; v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

/// One setting: a click opens its pane in System Settings (the panel stays open).
struct SettingRowView: View {
    let row: SettingRow
    let active: Bool
    @State private var hover = false

    var body: some View {
        Button {
            if let url = URL(string: "x-apple.systempreferences:" + row.pane) { NSWorkspace.shared.open(url) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: row.symbol)
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(row.tint.gradient))
                Text(row.title).font(.system(size: 13)).lineLimit(1)
                Spacer()
                if active {
                    Label("En pausa", systemImage: "pause.fill")
                        .labelStyle(.titleAndIcon).font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.orange)
                } else {
                    Text(row.value).font(.system(size: 13)).foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12).frame(height: 40)
            .background(Color.primary.opacity(hover ? 0.06 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(false)
        .onHover { hover = $0 }
        .help("Abrir este ajuste en Ajustes del Sistema")
    }
}

struct InfoView: View {
    @ObservedObject var model: InfoModel

    var body: some View {
        VStack(spacing: 0) {
            // Header: icon, name, state and the switch.
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Cafeína").font(.system(size: 17, weight: .semibold))
                    HStack(spacing: 6) {
                        Circle().fill(model.active ? Color.green : Color.red).frame(width: 8, height: 8)
                        Text(model.active ? "Activa · el Mac no se duerme" : "Inactiva · mandan tus ajustes")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 12)
                Toggle("", isOn: Binding(get: { model.active }, set: { model.onToggle($0) }))
                    .toggleStyle(.switch).controlSize(.large).labelsHidden().focusable(false)
            }
            .padding(.horizontal, 20).padding(.top, 30).padding(.bottom, 18)

            // Settings list, grouped like System Settings.
            VStack(spacing: 0) {
                ForEach(Array(model.rows.enumerated()), id: \.element.id) { i, row in
                    SettingRowView(row: row, active: model.active)
                    if i < model.rows.count - 1 { Divider().padding(.leading, 46) }
                }
            }
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
            .padding(.horizontal, 20)

            Text(model.active
                 ? "Cafeína no cambia tus ajustes: los deja en pausa mientras está activa. Haz clic en uno para abrirlo en Ajustes del Sistema."
                 : "Mandan tus ajustes. Haz clic en uno para abrirlo en Ajustes del Sistema y cambiarlo.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24).padding(.top, 8)

            HStack(spacing: 6) {
                Text("Versión \(model.version) ·").foregroundStyle(.secondary)
                Button("Buscar actualizaciones") { model.onUpdates() }
                    .buttonStyle(.plain).foregroundStyle(Color.accentColor).focusable(false)
                Spacer()
                Button("Listo") { model.onClose() }
                    .keyboardShortcut(.defaultAction).controlSize(.large)
            }
            .font(.system(size: 11))
            .padding(20)
        }
        .frame(width: 420)
        .animation(.easeInOut(duration: 0.2), value: model.active)
        .background(Glass().ignoresSafeArea())
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
