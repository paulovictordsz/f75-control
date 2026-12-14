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
    /// Battery over Bluetooth / 2.4 GHz (read only); nil when not on a radio link.
    @Published private(set) var battery: BatteryStatus?

    // Colour patterns, stored on this Mac.
    @Published var patterns: [ColorPattern] = [] { didSet { savePatterns() } }
    @Published var defaultPatternID: UUID? { didSet { savePatterns() } }
    @Published var autoApplyDefault: Bool { didSet { UserDefaults.standard.set(autoApplyDefault, forKey: "autoApplyDefault") } }
    @Published var editorColors: [RGB] = PatternPresets.solid(RGB(0, 120, 255))

    @Published private(set) var originalBackup: F75Device.Backup?

    private let monitor = KeyboardMonitor()
    private let batteryMonitor = BatteryMonitor()
    private var device: F75Device?
    private let queue = DispatchQueue(label: "f75.hid", qos: .userInitiated)
    /// Brightness writes are "latest wins": a write still waiting in the queue
    /// is dropped when a newer one arrives, so the keyboard saves (and blinks) once.
    private let dimToken = LatestToken()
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
    private var dimURL: URL { Self.supportDir.appendingPathComponent("brilho.json") }

    /// Full-strength colours behind what is written dimmed (see Dimming).
    struct DimState: Codable {
        var customScale: Double = 1
        var baseColors: [RGB]?
        var paletteBase: [String: RGB] = [:]
        var paletteScale: [String: Double] = [:]
    }
    private var dim = DimState() { didSet { saveDim() } }

    init() {
        autoApplyDefault = UserDefaults.standard.bool(forKey: "autoApplyDefault")
        loadPatterns()
        originalBackup = Self.loadBackup(from: backupURL)
        if let data = try? Data(contentsOf: dimURL), let d = try? JSONDecoder().decode(DimState.self, from: data) { dim = d }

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
        batteryMonitor.onUpdate = { [weak self] status in
            Task { @MainActor in self?.battery = status }
        }
        batteryMonitor.start()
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

    func refreshBattery() { batteryMonitor.refresh() }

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

    // MARK: Fine brightness (percent)

    private enum DimTarget { case custom, palette(Int), levelsOnly }

    private func dimTarget(_ l: LightingBlock) -> DimTarget {
        let e = l.effect
        if e == Effect.custom { return .custom }
        if Effect.named(e)?.hasColor == true, l.colorIndex(of: e) < 7 { return .palette(l.colorIndex(of: e)) }
        return .levelsOnly
    }

    /// Whether the current effect can go below the firmware's minimum.
    var canDimBelowMinimum: Bool {
        guard let l = lighting else { return false }
        if case .levelsOnly = dimTarget(l) { return false }
        return true
    }

    var brightnessPercent: Int {
        guard let l = lighting else { return 0 }
        let level = l.brightness(of: l.effect)
        switch dimTarget(l) {
        case .custom: return Dimming.percent(level: level, scale: dim.customScale, scalable: true)
        case .palette(let c): return Dimming.percent(level: level, scale: dim.paletteScale["\(l.effect)-\(c)"] ?? 1, scalable: true)
        case .levelsOnly: return Dimming.percent(level: level, scale: 1, scalable: false)
        }
    }

    /// The per-key colours at full strength: the stored base if the keyboard
    /// still shows it dimmed, otherwise what the keyboard shows.
    var fullCustomColors: [RGB] {
        if let b = dim.baseColors, b.map({ Dimming.scale($0, dim.customScale) }) == deviceColors { return b }
        return deviceColors
    }

    func setBrightnessPercent(_ p: Int) {
        guard let l = lighting, let palette else { return }
        let e = l.effect
        let target = dimTarget(l)
        let isScalable: Bool = { if case .levelsOnly = target { return false }; return true }()
        let (level, scale) = Dimming.plan(percent: p, scalable: isScalable)

        // Work out every write first, then send them as ONE job that only runs
        // if no newer brightness change has arrived in the meantime.
        var perKey: [RGB]?
        var palettePage: [UInt8]?
        switch target {
        case .custom:
            let base = fullCustomColors
            if scale != dim.customScale || dim.baseColors != base {
                dim.baseColors = base
                dim.customScale = scale
                perKey = base.map { Dimming.scale($0, scale) }
            }
        case .palette(let c):
            let key = "\(e)-\(c)"
            guard let current = Palette.color(in: palette, effect: e, color: c) else { break }
            let oldScale = dim.paletteScale[key] ?? 1
            // If the palette changed elsewhere, take what it holds now as full strength.
            var base = current
            if let b = dim.paletteBase[key], Dimming.scale(b, oldScale) == current { base = b }
            dim.paletteBase[key] = base
            dim.paletteScale[key] = scale
            let out = Dimming.scale(base, scale)
            if out != current, let page = Palette.setting(out, in: palette, effect: e, color: c) {
                palettePage = page
                self.palette = page
            }
        case .levelsOnly:
            break
        }
        let levelChanges = l.brightness(of: e) != level
        if levelChanges {
            var after = l
            after.setBrightness(level, of: e)
            lighting = after
        }
        guard perKey != nil || palettePage != nil || levelChanges else { return }

        let token = dimToken.next()
        run({ [dimToken] dev -> (LightingBlock, [UInt8], [RGB])? in
            guard dimToken.isLatest(token) else { return nil }
            if let perKey { try dev.writePerKey(perKey) }
            if let palettePage { try dev.writePalette(palettePage) }
            if levelChanges {
                var fresh = try dev.readLighting()
                fresh.setBrightness(level, of: e)
                try dev.writeLighting(fresh)
            }
            return (try dev.readLighting(), try dev.readPalette(), try dev.readPerKey())
        }, done: { [weak self] result in
            guard let self, let (l, p, c) = result else { return }
            self.lighting = l
            self.palette = p
            self.deviceColors = c
        })
    }

    private func saveDim() {
        try? JSONEncoder().encode(dim).write(to: dimURL, options: .atomic)
    }

    /// Full-strength colour of a palette slot (what the swatch should show).
    func fullPaletteColor(effect: Int, index: Int) -> RGB? {
        guard let current = paletteColor(effect: effect, index: index) else { return nil }
        let key = "\(effect)-\(index)"
        if let b = dim.paletteBase[key], Dimming.scale(b, dim.paletteScale[key] ?? 1) == current { return b }
        return current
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
        let key = "\(e)-\(c)"
        dim.paletteBase[key] = rgb
        let target = Dimming.scale(rgb, dim.paletteScale[key] ?? 1)
        guard c < 7, let page = Palette.setting(target, in: palette, effect: e, color: c) else { return }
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
        dim.baseColors = colors
        let out = colors.map { Dimming.scale($0, dim.customScale) }
        run({ dev in
            try dev.writePerKey(out)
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

/// Thread-safe counter: each new request takes a token; only the newest is current.
final class LatestToken: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func next() -> Int { lock.lock(); defer { lock.unlock() }; value += 1; return value }
    func isLatest(_ t: Int) -> Bool { lock.lock(); defer { lock.unlock() }; return t == value }
}
