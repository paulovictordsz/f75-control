import Foundation

/// AULA F75 wired protocol (USB 258a:010c, Sinowealth).
///
/// Every exchange is one 520-byte HID feature report, report ID 0x06:
///
///     [0] 0x06  [1] command  [2] sub  [3] 0  [4] 1 (pages)  [5] 0 (page index)
///     [6..7] payload length, little endian   [8..] payload (max 512)
///
/// Reads are "set the request, wait ~20 ms, get the reply"; the reply echoes the
/// header. Writes are not acknowledged, so every write is read back.
/// See docs/PROTOCOLO.md for sources and the hardware checks done on this keyboard.
public enum F75 {
    public static let vendorID = 0x258a
    public static let productID = 0x010c

    public static let reportID: UInt8 = 0x06
    public static let reportLength = 520
    public static let headerLength = 8

    public enum Command {
        public static let readLighting: UInt8 = 0x84
        public static let writeLighting: UInt8 = 0x04
        public static let readKeymap: UInt8 = 0x83
        public static let writeKeymap: UInt8 = 0x03
        public static let readPerKey: UInt8 = 0x86
        public static let writePerKey: UInt8 = 0x06
        public static let readPalette: UInt8 = 0x8a
        public static let writePalette: UInt8 = 0x0a
    }

    public static let lightingLength = 128
    public static let keymapLength = 512
    public static let perKeyLength = 378
    public static let paletteLength = 512
    /// Matrix slots. The same index addresses a key in the keymap and in the colour table.
    public static let slots = 126

    /// The firmware repaints and is busy for a while after a write.
    public static let settleMicroseconds: UInt32 = 420_000

    /// Index of the physical Fn key in the matrix (read from this keyboard's keymap).
    public static let fnIndex = 53

    static func request(_ cmd: UInt8, sub: UInt8 = 0, length: Int, payload: [UInt8]? = nil) -> [UInt8] {
        var p = [UInt8](repeating: 0, count: reportLength)
        p[0] = reportID
        p[1] = cmd
        p[2] = sub
        p[4] = 1
        p[6] = UInt8(length & 0xff)
        p[7] = UInt8(length >> 8)
        if let payload {
            p.replaceSubrange(headerLength..<headerLength + payload.count, with: payload)
        }
        return p
    }
}

// MARK: - Lighting block

/// Firmware lighting effects. Numbers are the firmware's own (the official app's
/// numbering differs); each one was checked on a real F75 by the projects cited
/// in docs/PROTOCOLO.md.
public struct Effect: Identifiable, Hashable, Sendable {
    public let id: Int
    public let name: String
    public let symbol: String
    public let hasSpeed: Bool
    public let hasColor: Bool

    public static let custom = 32

    public static let all: [Effect] = [
        Effect(id: 1, name: "Fixo", symbol: "square.fill", hasSpeed: false, hasColor: true),
        Effect(id: 2, name: "Respiração", symbol: "wind", hasSpeed: true, hasColor: true),
        Effect(id: 3, name: "Espectro", symbol: "rainbow", hasSpeed: true, hasColor: false),
        Effect(id: 6, name: "Onda", symbol: "water.waves", hasSpeed: true, hasColor: true),
        Effect(id: 13, name: "Onda do centro", symbol: "arrow.left.and.right", hasSpeed: true, hasColor: true),
        Effect(id: 11, name: "Fluxo", symbol: "arrow.right", hasSpeed: true, hasColor: true),
        Effect(id: 15, name: "Roda arco-íris", symbol: "circle.hexagonpath", hasSpeed: true, hasColor: false),
        Effect(id: 16, name: "Cascata", symbol: "arrow.down.to.line", hasSpeed: true, hasColor: false),
        Effect(id: 5, name: "Gotas de chuva", symbol: "drop", hasSpeed: true, hasColor: true),
        Effect(id: 8, name: "Estrelas", symbol: "sparkles", hasSpeed: true, hasColor: true),
        Effect(id: 10, name: "Cobrinha", symbol: "scribble", hasSpeed: true, hasColor: true),
        Effect(id: 17, name: "Florescer", symbol: "burst", hasSpeed: true, hasColor: true),
        Effect(id: 12, name: "Reação ao toque", symbol: "hand.tap", hasSpeed: true, hasColor: true),
        Effect(id: 4, name: "Ondulação na linha", symbol: "line.3.horizontal", hasSpeed: true, hasColor: true),
        Effect(id: 7, name: "Ondulação", symbol: "dot.radiowaves.left.and.right", hasSpeed: true, hasColor: true),
        Effect(id: custom, name: "Por tecla", symbol: "keyboard", hasSpeed: false, hasColor: false),
    ]

    public static func named(_ id: Int) -> Effect? { all.first { $0.id == id } }
}

public enum OSMode: Int, CaseIterable, Sendable {
    case windows = 0, android = 1, mac = 2
    public var label: String {
        switch self {
        case .windows: return "Windows"
        case .android: return "Android"
        case .mac: return "Mac"
        }
    }
}

public enum SideLight: Int, CaseIterable, Sendable {
    case off = 0, fill = 1, breathing = 2, steady = 3
    public var label: String {
        switch self {
        case .off: return "Desligada"
        case .fill: return "Preencher"
        case .breathing: return "Respiração"
        case .steady: return "Fixa"
        }
    }
}

public enum KnobMode: Int, CaseIterable, Sendable {
    case media = 0, lighting = 1
    public var label: String { self == .media ? "Volume / mídia" : "Iluminação" }
}

/// The 128-byte lighting/settings block (read 0x84, write 0x04).
public struct LightingBlock: Equatable, Sendable {
    public var raw: [UInt8]

    public static let colorNames = ["Vermelho", "Verde", "Azul", "Amarelo", "Roxo", "Ciano", "Branco", "Multicolor"]

    static let effectOffset = 10
    static let winLockOffset = 15
    static let sideLightOffset = 18
    static let sleepOffset = 24
    static let knobOffset = 26
    static let osOffset = 27
    static let slotsOffset = 58
    static let slotCount = 34

    /// The only bytes this app ever changes; anything else differing is refused.
    static let writable: Set<Int> = {
        var s: Set<Int> = [effectOffset, winLockOffset, sideLightOffset, sleepOffset, knobOffset, osOffset]
        for i in slotsOffset..<(slotsOffset + 2 * slotCount) { s.insert(i) }
        return s
    }()

    public init?(raw: [UInt8]) {
        guard LightingBlock.isValid(raw) else { return nil }
        self.raw = raw
    }

    public static func isValid(_ raw: [UInt8]) -> Bool {
        raw.count == F75.lightingLength && raw[126] == 0x5a && raw[127] == 0xa5
    }

    public var effect: Int {
        get { Int(raw[Self.effectOffset]) }
        set { raw[Self.effectOffset] = UInt8(newValue) }
    }

    public var winLock: Bool {
        get { raw[Self.winLockOffset] != 0 }
        set { raw[Self.winLockOffset] = newValue ? 1 : 0 }
    }

    public var sideLight: SideLight {
        get { SideLight(rawValue: Int(raw[Self.sideLightOffset])) ?? .off }
        set { raw[Self.sideLightOffset] = UInt8(newValue.rawValue) }
    }

    /// Sleep timer in seconds (stored in units of 30 s; 0 = never). Applies on battery.
    public var sleepSeconds: Int {
        get { Int(raw[Self.sleepOffset]) * 30 }
        set { raw[Self.sleepOffset] = UInt8(min(255, max(0, newValue / 30))) }
    }

    public var knob: KnobMode {
        get { KnobMode(rawValue: Int(raw[Self.knobOffset])) ?? .media }
        set { raw[Self.knobOffset] = UInt8(newValue.rawValue) }
    }

    public var os: OSMode {
        get { OSMode(rawValue: Int(raw[Self.osOffset])) ?? .windows }
        set { raw[Self.osOffset] = UInt8(newValue.rawValue) }
    }

    func slotOffset(_ effect: Int) -> Int? {
        guard (1...Self.slotCount).contains(effect) else { return nil }
        return Self.slotsOffset + 2 * (effect - 1)
    }

    /// Brightness 0-9 of an effect.
    public func brightness(of effect: Int) -> Int {
        guard let o = slotOffset(effect) else { return 0 }
        return Int(raw[o])
    }

    public mutating func setBrightness(_ value: Int, of effect: Int) {
        guard let o = slotOffset(effect) else { return }
        raw[o] = UInt8(min(9, max(0, value)))
    }

    /// Speed 0-4 of an effect.
    public func speed(of effect: Int) -> Int {
        guard let o = slotOffset(effect) else { return 0 }
        return Int(raw[o + 1] >> 4)
    }

    public mutating func setSpeed(_ value: Int, of effect: Int) {
        guard let o = slotOffset(effect) else { return }
        raw[o + 1] = (UInt8(min(4, max(0, value))) << 4) | (raw[o + 1] & 0x0f)
    }

    /// Colour 0-6 (palette slot) or 7 (multicolour).
    public func colorIndex(of effect: Int) -> Int {
        guard let o = slotOffset(effect) else { return 0 }
        return Int(raw[o + 1] & 0x0f)
    }

    public mutating func setColorIndex(_ value: Int, of effect: Int) {
        guard let o = slotOffset(effect) else { return }
        raw[o + 1] = (raw[o + 1] & 0xf0) | UInt8(min(7, max(0, value)))
    }
}

// MARK: - Colours

public struct RGB: Codable, Hashable, Sendable {
    public var r: UInt8
    public var g: UInt8
    public var b: UInt8

    public init(_ r: UInt8, _ g: UInt8, _ b: UInt8) {
        self.r = r; self.g = g; self.b = b
    }

    public static let black = RGB(0, 0, 0)
    public static let white = RGB(255, 255, 255)

    public init(hue: Double, saturation: Double = 1, value: Double = 1) {
        let h = (hue.truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1) * 6
        let c = value * saturation
        let x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1))
        let m = value - c
        let (r, g, b): (Double, Double, Double)
        switch Int(h) {
        case 0: (r, g, b) = (c, x, 0)
        case 1: (r, g, b) = (x, c, 0)
        case 2: (r, g, b) = (0, c, x)
        case 3: (r, g, b) = (0, x, c)
        case 4: (r, g, b) = (x, 0, c)
        default: (r, g, b) = (c, 0, x)
        }
        self.init(UInt8(((r + m) * 255).rounded()), UInt8(((g + m) * 255).rounded()), UInt8(((b + m) * 255).rounded()))
    }

    public init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(UInt8(v >> 16 & 0xff), UInt8(v >> 8 & 0xff), UInt8(v & 0xff))
    }

    public var hex: String { String(format: "#%02X%02X%02X", r, g, b) }

    public func mix(_ other: RGB, _ t: Double) -> RGB {
        func m(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8((Double(a) + (Double(b) - Double(a)) * t).rounded()) }
        return RGB(m(r, other.r), m(g, other.g), m(b, other.b))
    }
}

public enum PerKeyTable {
    /// The table is planar: 126 red bytes, then 126 green, then 126 blue.
    public static func decode(_ raw: [UInt8]) -> [RGB] {
        let n = F75.slots
        guard raw.count >= 3 * n else { return Array(repeating: .black, count: n) }
        return (0..<n).map { RGB(raw[$0], raw[n + $0], raw[2 * n + $0]) }
    }

    public static func encode(_ colors: [RGB]) -> [UInt8] {
        let n = F75.slots
        var out = [UInt8](repeating: 0, count: 3 * n)
        for i in 0..<min(n, colors.count) {
            out[i] = colors[i].r
            out[n + i] = colors[i].g
            out[2 * n + i] = colors[i].b
        }
        return out
    }
}

/// Effect palettes (read 0x8a, write 0x0a): one 512-byte page; effect n owns the
/// 7 colours at offset n*21. The page ends with 5a a5 at 506.
public enum Palette {
    public static func isValid(_ page: [UInt8]) -> Bool {
        page.count == F75.paletteLength && page[506] == 0x5a && page[507] == 0xa5
    }

    static func offset(effect: Int, color: Int) -> Int? {
        guard (1...22).contains(effect), (0...6).contains(color) else { return nil }
        return effect * 21 + color * 3
    }

    public static func color(in page: [UInt8], effect: Int, color: Int) -> RGB? {
        guard isValid(page), let o = offset(effect: effect, color: color) else { return nil }
        return RGB(page[o], page[o + 1], page[o + 2])
    }

    public static func setting(_ rgb: RGB, in page: [UInt8], effect: Int, color: Int) -> [UInt8]? {
        guard isValid(page), let o = offset(effect: effect, color: color) else { return nil }
        var p = page
        p[o] = rgb.r; p[o + 1] = rgb.g; p[o + 2] = rgb.b
        return p
    }
}

// MARK: - Keymap

/// One 4-byte keymap record: [type, modifiers, byte2, byte3].
public struct KeyAction: Hashable, Sendable {
    public var bytes: [UInt8]

    public init(_ b0: UInt8, _ b1: UInt8, _ b2: UInt8, _ b3: UInt8) { bytes = [b0, b1, b2, b3] }
    public init(bytes: [UInt8]) { self.bytes = Array(bytes.prefix(4)) + Array(repeating: 0, count: max(0, 4 - bytes.count)) }

    public static let none = KeyAction(0, 0, 0, 0)
    public static func key(_ usage: UInt8, modifiers: UInt8 = 0) -> KeyAction { KeyAction(0, modifiers, 0, usage) }
    public static func modifier(_ bits: UInt8) -> KeyAction { KeyAction(0, bits, 0, 0) }
    public static func consumer(_ usage: UInt16) -> KeyAction { KeyAction(2, 0, UInt8(usage >> 8), UInt8(usage & 0xff)) }

    public var isFn: Bool { bytes[0] == 0x0d }
}

public enum Keymap {
    public static func isValid(_ page: [UInt8]) -> Bool {
        page.count == F75.keymapLength && page[510] == 0x5a && page[511] == 0xa5
    }

    public static func action(in page: [UInt8], index: Int) -> KeyAction {
        guard page.count >= 4 * (index + 1) else { return .none }
        return KeyAction(bytes: Array(page[4 * index..<4 * index + 4]))
    }

    public static func setting(_ action: KeyAction, in page: [UInt8], index: Int) -> [UInt8]? {
        // Index 127 is the page trailer, and the Fn key must stay where it is or
        // the Fn layer (and every hardware shortcut) becomes unreachable.
        guard isValid(page), (0..<F75.slots).contains(index), index != F75.fnIndex, !action.isFn else { return nil }
        var p = page
        p.replaceSubrange(4 * index..<4 * index + 4, with: action.bytes)
        return p
    }
}
