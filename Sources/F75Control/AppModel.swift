import AppKit
import F75Kit
import Foundation

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    // Keyboard state, as last read from the device.
    @Published private(set) var connected = false
    @Published private(set) var lighting: LightingBlock?
    @Published private(set) var keymap: [UInt8]?
    @Published private(set) var palette: [UInt8]?
    @Published private(set) var deviceColors: [RGB] = []
    @Published private(set) var pendingJobs = 0
    @Published private(set) var message: String?
    @Published private(set) var messageIsError = false
    @Published private(set) var needsPermission = false

    // Colour patterns, stored on this Mac.
    @Published var patterns: [ColorPattern] = [] { didSet { savePatterns() } }
    @Published var defaultPatternID: UUID? { didSet { savePatterns() } }
    @Published var autoApplyDefault: Bool { didSet { UserDefaults.standard.set(autoApplyDefault, forKey: "autoApplyDefault") } }
    @Published var editorColors: [RGB] = PatternPresets.solid(RGB(0, 120, 255))

    @Published private(set) var originalBackup: F75Device.Backup?

    private let monitor = KeyboardMonitor()
    private var device: F75Device?
    private let queue = DispatchQueue(label: "f75.hid", qos: .userInitiated)
    private var messageTimer: Timer?

    var busy: Bool { pendingJobs > 0 }

    static let supportDir: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("F75Control", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private var patternsURL: URL { Self.supportDir.appendingPathComponent("padroes.json") }
    private var backupURL: URL { Self.supportDir.appendingPathComponent("backup-original.json") }

    init() {
        autoApplyDefault = UserDefaults.standard.bool(forKey: "autoApplyDefault")
        loadPatterns()
        originalBackup = Self.loadBackup(from: backupURL)

        monitor.onConnect = { [weak self] dev in
            Task { @MainActor in self?.didConnect(dev) }
        }
        monitor.onDisconnect = { [weak self] in
            Task { @MainActor in self?.didDisconnect() }
        }
        monitor.onError = { [weak self] error in
            Task { @MainActor in
                if case F75Error.openFailed(let r) = error, r == kIOReturnNotPermitted { self?.needsPermission = true }
                self?.show(error)
            }
        }
        needsPermission = !KeyboardMonitor.requestAccess()
        monitor.start()
    }

    // MARK: Connection

    private func didConnect(_ dev: F75Device) {
        device = dev
        connected = true
        needsPermission = false
        show("F75 conectado.")
        refresh { [weak self] in
            guard let self else { return }
            self.ensureOriginalBackup()
            if self.autoApplyDefault, let pattern = self.defaultPattern {
                self.applyColors(pattern.colors, note: "Padrão \"\(pattern.name)\" aplicado.")
            }
        }
    }

    private func didDisconnect() {
        device?.close()
        device = nil
        connected = false
        lighting = nil
        keymap = nil
        palette = nil
        show("F75 desconectado.")
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Run device work on the serial HID queue and deliver the result on the main actor.
    private func run<T>(_ work: @escaping (F75Device) throws -> T, done: @escaping (T) -> Void = { _ in }) {
        guard let dev = device else { show(F75Error.notConnected); return }
        pendingJobs += 1
        queue.async {
            let result = Result { try work(dev) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.pendingJobs -= 1
                    switch result {
                    case .success(let value): done(value)
                    case .failure(let error):
                        self.show(error)
                        self.refresh()
                    }
                }
            }
        }
    }

    func refresh(then: (() -> Void)? = nil) {
        run({ dev in
            (try dev.readLighting(), try dev.readKeymap(), try dev.readPalette(), try dev.readPerKey())
        }, done: { [weak self] l, k, p, c in
            guard let self else { return }
            self.lighting = l
            self.keymap = k
            self.palette = p
            self.deviceColors = c
            then?()
        })
    }

    // MARK: Messages

    func show(_ text: String, error: Bool = false) {
        message = text
        messageIsError = error
        messageTimer?.invalidate()
        messageTimer = Timer.scheduledTimer(withTimeInterval: error ? 8 : 3, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.message = nil }
        }
    }

    func show(_ error: Error) {
        show(error.localizedDescription, error: true)
    }

    // MARK: Lighting

    private func updateLighting(_ change: (inout LightingBlock) -> Void, note: String? = nil) {
        guard let before = lighting else { return }
        var after = before
        change(&after)
        guard after != before else { return }
        lighting = after
        let changed = (0..<F75.lightingLength).filter { before.raw[$0] != after.raw[$0] }
        run({ dev in
            // Re-apply only the bytes this action changed, on a fresh read, so a
            // stale copy never undoes what the knob or Fn shortcuts changed.
            var fresh = try dev.readLighting()
            for i in changed { fresh.raw[i] = after.raw[i] }
            try dev.writeLighting(fresh)
            return try dev.readLighting()
        }, done: { [weak self] l in
            self?.lighting = l
            if let note { self?.show(note) }
        })
    }

    func setEffect(_ id: Int) {
        updateLighting { l in
            l.effect = id
            if id == Effect.custom, l.brightness(of: id) == 0 { l.setBrightness(5, of: id) }
        }
    }

    func setBrightness(_ v: Int) {
        guard let e = lighting?.effect else { return }
        updateLighting { $0.setBrightness(v, of: e) }
    }

    func setSpeed(_ v: Int) {
        guard let e = lighting?.effect else { return }
        updateLighting { $0.setSpeed(v, of: e) }
    }

    func setColorIndex(_ v: Int) {
        guard let e = lighting?.effect else { return }
        updateLighting { $0.setColorIndex(v, of: e) }
    }

    func setOS(_ os: OSMode) { updateLighting({ $0.os = os }, note: "Modo \(os.label) ativado.") }
    func setWinLock(_ on: Bool) { updateLighting { $0.winLock = on } }
    func setKnob(_ k: KnobMode) { updateLighting { $0.knob = k } }
    func setSideLight(_ s: SideLight) { updateLighting { $0.sideLight = s } }
    func setSleep(_ seconds: Int) { updateLighting { $0.sleepSeconds = seconds } }

    /// Colour of a palette slot of the current effect.
    func paletteColor(effect: Int, index: Int) -> RGB? {
        guard let palette else { return nil }
        return Palette.color(in: palette, effect: effect, color: index)
    }

    /// Change one of the 7 palette colours of the current effect to any RGB value.
    func setPaletteColor(_ rgb: RGB) {
        guard let l = lighting, let palette else { return }
        let e = l.effect, c = l.colorIndex(of: e)
        guard c < 7, let page = Palette.setting(rgb, in: palette, effect: e, color: c) else { return }
        self.palette = page
        run({ dev in
            try dev.writePalette(page)
            return try dev.readPalette()
        }, done: { [weak self] p in
            self?.palette = p
            self?.show("Cor aplicada.")
        })
    }

    // MARK: Per-key colours

    func applyColors(_ colors: [RGB], note: String = "Cores aplicadas no teclado.") {
        run({ dev in
            try dev.writePerKey(colors)
            var l = try dev.readLighting()
            if l.effect != Effect.custom || l.brightness(of: Effect.custom) == 0 {
                l.effect = Effect.custom
                if l.brightness(of: Effect.custom) == 0 { l.setBrightness(5, of: Effect.custom) }
                try dev.writeLighting(l)
            }
            return (try dev.readLighting(), try dev.readPerKey())
        }, done: { [weak self] l, c in
            self?.lighting = l
            self?.deviceColors = c
            self?.show(note)
        })
    }

    var defaultPattern: ColorPattern? { patterns.first { $0.id == defaultPatternID } }

    func saveCurrentPattern(named name: String) {
        let clean = name.trimmingCharacters(in: .whitespaces)
        let pattern = ColorPattern(name: clean.isEmpty ? "Padrão \(patterns.count + 1)" : clean, colors: editorColors)
        patterns.append(pattern)
        if defaultPatternID == nil { defaultPatternID = pattern.id }
        show("Padrão \"\(pattern.name)\" salvo.")
    }

    func deletePattern(_ p: ColorPattern) {
        patterns.removeAll { $0.id == p.id }
        if defaultPatternID == p.id { defaultPatternID = patterns.first?.id }
    }

    private func loadPatterns() {
        struct Stored: Codable { var patterns: [ColorPattern]; var defaultID: UUID? }
        guard let data = try? Data(contentsOf: patternsURL), let s = try? JSONDecoder().decode(Stored.self, from: data) else { return }
        patterns = s.patterns
        defaultPatternID = s.defaultID
        if let d = defaultPattern { editorColors = d.colors }
    }

    private func savePatterns() {
        struct Stored: Codable { var patterns: [ColorPattern]; var defaultID: UUID? }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted]
        try? enc.encode(Stored(patterns: patterns, defaultID: defaultPatternID)).write(to: patternsURL, options: .atomic)
    }

    // MARK: Keymap

    func action(at index: Int) -> KeyAction? {
        keymap.map { Keymap.action(in: $0, index: index) }
    }

    func originalAction(at index: Int) -> KeyAction? {
        guard let hex = originalBackup?.keymap else { return nil }
        return Keymap.action(in: Self.bytes(hex), index: index)
    }

    func remap(_ index: Int, to action: KeyAction) {
        remap([(index, action)])
    }

    func remap(_ changes: [(Int, KeyAction)], note: String = "Tecla atualizada.") {
        guard var page = keymap else { return }
        for (i, a) in changes {
            guard let p = Keymap.setting(a, in: page, index: i) else {
                show(F75Error.refused("essa tecla não pode ser alterada."))
                return
            }
            page = p
        }
        keymap = page
        let target = page
        run({ dev in
            try dev.writeKeymap(target)
            return try dev.readKeymap()
        }, done: { [weak self] k in
            self?.keymap = k
            self?.show(note)
        })
    }

    func restoreAllKeys() {
        guard let hex = originalBackup?.keymap else { return }
        let page = Self.bytes(hex)
        guard Keymap.isValid(page) else { return }
        run({ dev in
            try dev.writeKeymap(page)
            return try dev.readKeymap()
        }, done: { [weak self] k in
            self?.keymap = k
            self?.show("Teclas restauradas.")
        })
    }

    /// Mac order of the left modifiers: Control, Option, Command next to the space bar.
    var macModifierOrder: Bool {
        action(at: 11) == .modifier(0x04) && action(at: 17) == .modifier(0x08)
    }

    func setMacModifierOrder(_ on: Bool) {
        remap([(11, .modifier(on ? 0x04 : 0x08)), (17, .modifier(on ? 0x08 : 0x04))],
              note: on ? "Ordem Mac ativada: ⌃ ⌥ ⌘." : "Ordem original: ⌃ ⌘ ⌥.")
    }

    // MARK: Backup

    private func ensureOriginalBackup() {
        guard originalBackup == nil else { return }
        run({ dev in try dev.backup() }, done: { [weak self] b in
            guard let self else { return }
            Self.write(b, to: self.backupURL)
            self.originalBackup = b
        })
    }

    func saveBackupNow() {
        run({ dev in try dev.backup() }, done: { [weak self] b in
            guard let self else { return }
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd-HHmmss"
            let url = Self.supportDir.appendingPathComponent("backup-\(f.string(from: Date())).json")
            Self.write(b, to: url)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            self.show("Backup salvo.")
        })
    }

    func restoreOriginal() {
        guard let b = originalBackup else { return }
        run({ dev in try dev.restore(b) }, done: { [weak self] in
            self?.show("Estado original restaurado.")
            self?.refresh()
        })
    }

    func revealSupportFolder() {
        NSWorkspace.shared.open(Self.supportDir)
    }

    private static func write(_ b: F75Device.Backup, to url: URL) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        try? enc.encode(b).write(to: url, options: .atomic)
    }

    private static func loadBackup(from url: URL) -> F75Device.Backup? {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return (try? Data(contentsOf: url)).flatMap { try? dec.decode(F75Device.Backup.self, from: $0) }
    }

    static func bytes(_ hex: String) -> [UInt8] {
        var out: [UInt8] = []
        var i = hex.startIndex
        while let j = hex.index(i, offsetBy: 2, limitedBy: hex.endIndex), i < hex.endIndex {
            out.append(UInt8(hex[i..<j], radix: 16) ?? 0)
            i = j
        }
        return out
    }
}
