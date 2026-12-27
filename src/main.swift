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
//   Cafeina --snapshot out.png [--active] [--dark]   draws the panel (as active with --active,
//   in dark mode with --dark) into a PNG
//   and quits (no updates, no caffeinate).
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
            if CommandLine.arguments.contains("--active") { model.active = true }   // look only: no caffeinate
            panel?.appearance = NSAppearance(named: CommandLine.arguments.contains("--dark") ? .darkAqua : .aqua)   // pictures never depend on this Mac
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
        menu.addItem(withTitle: "Ocultar otros", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
            .keyEquivalentModifierMask = [.command, .option]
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
        m.addItem(.separator())
        m.addItem(NSMenuItem(title: "Buscar actualizaciones…", action: #selector(checkForUpdates), keyEquivalent: ""))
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
        if CommandLine.arguments.contains("--snapshot") { return sampleSettings() }   // pictures never show a real Mac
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
            SettingRow(symbol: "moon.zzz", title: "Reposo del Mac", value: words(pmValue("sleep")), pane: power),
            SettingRow(symbol: "display", title: "Apagado de la pantalla", value: words(pmValue("displaysleep")), pane: lock + "?DisplayOff"),
            SettingRow(symbol: "sparkles.tv", title: "Inicio del salvapantallas", value: words(saver), pane: "com.apple.Wallpaper-Settings.extension?ScreenSaver"),  // anchor opens the Screen Saver sheet
            SettingRow(symbol: "lock", title: "Bloqueo por inactividad", value: lockWords, pane: lock + "?Password"),
            SettingRow(symbol: "internaldrive", title: "Reposo de los discos", value: words(pmValue("disksleep")), pane: power),
        ]
    }

    /// Made-up values for the pictures in the README.
    private func sampleSettings() -> [SettingRow] {
        let power = "com.apple.Battery-Settings.extension?options", lock = "com.apple.Lock-Screen-Settings.extension"
        return [
            SettingRow(symbol: "moon.zzz", title: "Reposo del Mac", value: "1 h", pane: power),
            SettingRow(symbol: "display", title: "Apagado de la pantalla", value: "10 min", pane: lock + "?DisplayOff"),
            SettingRow(symbol: "sparkles.tv", title: "Inicio del salvapantallas", value: "5 min", pane: "com.apple.Wallpaper-Settings.extension?ScreenSaver"),
            SettingRow(symbol: "lock", title: "Bloqueo por inactividad", value: "Contraseña al instante", pane: lock + "?Password"),
            SettingRow(symbol: "internaldrive", title: "Reposo de los discos", value: "10 min", pane: power),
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
            p.backgroundColor = Style.windowNS   // follows the Mac's light or dark appearance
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

// MARK: - Look of the family

// Same colours, sizes and shapes as the other apps (Entornos, Proyectos, TeleProm, Archivador Skills):
// light, quiet and rounded. Each colour has a dark twin, so the panel follows the Mac's appearance
// and changes live when it switches.
enum Style {
    static let window = pair(0xFFFFFF, 0x1E1E20), card = pair(0xFFFFFF, 0x2A2A2D)
    static let text = pair(0x0D0D0D, 0xF2F2F4), muted = pair(0x6E6E73, 0xA1A1A8), faint = pair(0xA1A1A6, 0x6E6E75), icon = pair(0x5F5F66, 0xA8A8AF)
    static let hover = pair(0xF3F3F3, 0x343438), banner = pair(0xF6F6F7, 0x262629)
    static let line = pair(0xECECEC, 0x38383C), outline = pair(0xDEDEDE, 0x48484D)
    // The main button is black on light and white on dark, as the family's black pill turned over.
    static let ink = pair(0x0D0D0D, 0xF2F2F4), inkHover = pair(0x2A2A2A, 0xD8D8DC), onInk = pair(0xFFFFFF, 0x0D0D0D)
    static let accent = pair(0x6D5CF6, 0xA497FF), accentSoft = pair(0xEFECFF, 0x312B55), link = pair(0x4A3BD6, 0xA497FF)
    static let good = pair(0x25A565, 0x30B46E), bad = pair(0xD93025, 0xE5483D), switchOff = pair(0xE3E3E6, 0x4A4A4F)

    static let windowNS = nsPair(0xFFFFFF, 0x1E1E20)

    static func nsPair(_ light: Int, _ dark: Int) -> NSColor {
        NSColor(name: nil) { look in
            let v = look.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
        }
    }
    static func pair(_ light: Int, _ dark: Int) -> Color { Color(nsColor: nsPair(light, dark)) }
}

extension View {
    /// Nothing here is meant to get the blue keyboard-focus frame when the window opens.
    @ViewBuilder func unmarked() -> some View {
        if #available(macOS 14, *) { focusable(false).focusEffectDisabled() } else { focusable(false) }
    }
}

/// A rounded button: black for the main action, outlined for the others.
struct Pill: ButtonStyle {
    var primary = false

    func makeBody(configuration: Configuration) -> some View { Look(configuration: configuration, primary: primary) }

    private struct Look: View {
        let configuration: Configuration, primary: Bool
        @State private var hover = false

        var body: some View {
            configuration.label
                .font(.system(size: 14, weight: .medium)).lineLimit(1)
                .foregroundStyle(primary ? Style.onInk : Style.text)
                .padding(.horizontal, 18).frame(height: 36)
                .background(Capsule().fill(primary ? (hover ? Style.inkHover : Style.ink) : hover ? Style.hover : Style.card))
                .overlay { if !primary { Capsule().strokeBorder(Style.outline) } }
                .opacity(configuration.isPressed ? 0.8 : 1)
                .contentShape(Capsule()).onHover { hover = $0 }
        }
    }
}

/// The on/off switch, drawn so it looks the same in every window state: green when on, as the Dock dot.
struct FamilySwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Capsule().fill(configuration.isOn ? Style.good : Style.switchOff)
            .frame(width: 50, height: 30)
            .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                Circle().fill(.white).frame(width: 26, height: 26).padding(2)
                    .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
            }
            .animation(.easeInOut(duration: 0.18), value: configuration.isOn)
            .contentShape(Capsule())
            .onTapGesture { configuration.isOn.toggle() }
    }
}

// MARK: - Info panel

struct SettingRow: Identifiable {
    let id = UUID()
    let symbol: String, title: String, value: String, pane: String
}

final class InfoModel: ObservableObject {
    @Published var active = false
    @Published var rows: [SettingRow] = []
    var onToggle: (Bool) -> Void = { _ in }
    var onClose: () -> Void = {}
    var onUpdates: () -> Void = {}
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
}

/// One setting: a click opens its place in System Settings (the panel stays open).
struct SettingRowView: View {
    let row: SettingRow
    let active: Bool
    @State private var hover = false

    var body: some View {
        Button {
            if let url = URL(string: "x-apple.systempreferences:" + row.pane) { NSWorkspace.shared.open(url) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: row.symbol).font(.system(size: 14)).foregroundStyle(Style.icon).frame(width: 20)
                Text(row.title).font(.system(size: 14)).foregroundStyle(Style.text).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 8)
                if active {
                    Text("En pausa").font(.system(size: 12.5, weight: .medium)).foregroundStyle(Style.accent)
                        .padding(.horizontal, 10).frame(height: 24)
                        .background(Capsule().fill(Style.accentSoft))
                } else {
                    Text(row.value).font(.system(size: 13.5)).foregroundStyle(Style.muted).lineLimit(1)
                }
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Style.faint)
            }
            .padding(.horizontal, 16).frame(height: 46)
            .background(hover ? Style.hover : Style.card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).unmarked()
        .onHover { hover = $0 }
        .help("Abrir este ajuste en Ajustes del Sistema")
    }
}

struct InfoView: View {
    @ObservedObject var model: InfoModel
    @State private var linkHover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header: icon, name, state and the switch.
            HStack(spacing: 14) {
                // The drawing alone, without the icon's plate, beside the title.
                if let cup = Bundle.main.image(forResource: "dibujo") {
                    Image(nsImage: cup).resizable().aspectRatio(contentMode: .fit).frame(width: 52, height: 52)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Cafeína").font(.system(size: 26, weight: .bold)).tracking(-0.3).foregroundStyle(Style.text)
                    HStack(spacing: 7) {
                        Circle().fill(model.active ? Style.good : Style.bad).frame(width: 7, height: 7)
                        Text(model.active ? "Activa · el Mac no se duerme" : "Inactiva · mandan tus ajustes")
                            .font(.system(size: 13.5)).foregroundStyle(Style.muted)
                    }
                }
                Spacer(minLength: 12)
                Toggle("", isOn: Binding(get: { model.active }, set: { model.onToggle($0) }))
                    .toggleStyle(FamilySwitch()).labelsHidden().unmarked()
                    .help(model.active ? "Desactivar Cafeína" : "Activar Cafeína")
            }
            .padding(.bottom, 24)

            // The settings, in one rounded card.
            VStack(spacing: 0) {
                ForEach(Array(model.rows.enumerated()), id: \.element.id) { i, row in
                    SettingRowView(row: row, active: model.active)
                    if i < model.rows.count - 1 { Rectangle().fill(Style.line).frame(height: 1).padding(.leading, 48) }
                }
            }
            .background(Style.card)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Style.line))

            // What the switch means, as the notes of the other apps.
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: model.active ? "pause.circle" : "info.circle").font(.system(size: 14)).foregroundStyle(Style.icon)
                Text(model.active
                     ? "Tus ajustes no cambian: quedan en pausa mientras Cafeína está activa. Haz clic en uno para abrirlo."
                     : "Mandan tus ajustes. Haz clic en uno para abrirlo en Ajustes del Sistema y cambiarlo.")
                    .font(.system(size: 13)).foregroundStyle(Style.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Style.banner))
            .padding(.top, 14)

            // Footer: version and updates on the left, as in Entornos; the main action on the right.
            HStack(spacing: 6) {
                Text("\(model.version) ·").foregroundStyle(Style.faint)
                Button("Buscar actualizaciones") { model.onUpdates() }
                    .buttonStyle(.plain).foregroundStyle(Style.link).underline(linkHover)
                    .onHover { linkHover = $0 }.unmarked()
                Spacer()
                Button("Listo") { model.onClose() }
                    .buttonStyle(Pill(primary: true)).keyboardShortcut(.defaultAction).unmarked()
            }
            .font(.system(size: 13.5))
            .padding(.top, 22)
        }
        .padding(.horizontal, 28).padding(.top, 40).padding(.bottom, 24)
        .frame(width: 480)
        .background(Style.window)
        .animation(.easeInOut(duration: 0.2), value: model.active)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
