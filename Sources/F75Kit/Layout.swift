import Foundation

/// One physical key: its matrix index (keymap and colour table share it), its
/// legend, and its rectangle in the official app's 600x231 canvas.
public struct KeyCap: Identifiable, Hashable, Sendable {
    public let id: Int
    public let legend: String
    public let x1: Double, y1: Double, x2: Double, y2: Double

    public var centerX: Double { (x1 + x2) / 2 }
    public var centerY: Double { (y1 + y2) / 2 }
    public var row: Int { Int(((y1 - 30) / 38).rounded()) }
}

public enum Layout {
    /// Canvas bounds of the key rectangles.
    public static let minX = 30.0, minY = 30.0, maxX = 630.0, maxY = 261.0

    /// Positions from the official app's KB.ini. Index 53 is Fn and 59 is
    /// right Ctrl, as this keyboard's own keymap says.
    public static let keys: [KeyCap] = [
        k(0, "Esc", 30, 30, 55, 57), k(12, "F1", 107, 30, 132, 57), k(18, "F2", 144, 30, 169, 57),
        k(24, "F3", 183, 30, 208, 57), k(30, "F4", 222, 30, 247, 57), k(36, "F5", 269, 30, 294, 57),
        k(42, "F6", 305, 30, 330, 57), k(48, "F7", 343, 30, 368, 57), k(54, "F8", 388, 30, 413, 57),
        k(60, "F9", 439, 30, 464, 57), k(66, "F10", 477, 30, 502, 57), k(72, "F11", 516, 30, 541, 57),
        k(78, "F12", 555, 30, 580, 57),
        k(1, "`", 31, 81, 56, 108), k(7, "1", 70, 81, 95, 108), k(13, "2", 108, 81, 133, 108),
        k(19, "3", 147, 81, 172, 108), k(25, "4", 184, 81, 209, 108), k(31, "5", 223, 81, 248, 108),
        k(37, "6", 262, 81, 287, 108), k(43, "7", 300, 81, 325, 108), k(49, "8", 338, 81, 363, 108),
        k(55, "9", 377, 81, 402, 108), k(61, "0", 416, 81, 441, 108), k(67, "-", 453, 81, 478, 108),
        k(73, "=", 491, 81, 516, 108), k(79, "⌫", 531, 81, 591, 108), k(85, "Del", 604, 81, 629, 108),
        k(2, "Tab", 34, 120, 78, 147), k(8, "Q", 89, 119, 114, 146), k(14, "W", 127, 119, 152, 146),
        k(20, "E", 165, 119, 190, 146), k(26, "R", 204, 119, 229, 146), k(32, "T", 242, 119, 267, 146),
        k(38, "Y", 280, 119, 305, 146), k(44, "U", 318, 119, 343, 146), k(50, "I", 356, 119, 381, 146),
        k(56, "O", 395, 119, 420, 146), k(62, "P", 433, 119, 458, 146), k(68, "[", 471, 119, 496, 146),
        k(74, "]", 509, 119, 534, 146), k(80, "\\", 549, 119, 593, 146), k(86, "PgUp", 605, 120, 630, 147),
        k(3, "Caps", 33, 158, 85, 185), k(9, "A", 98, 158, 123, 185), k(15, "S", 136, 158, 161, 185),
        k(21, "D", 174, 158, 199, 185), k(27, "F", 213, 158, 238, 185), k(33, "G", 252, 158, 277, 185),
        k(39, "H", 290, 158, 315, 185), k(45, "J", 327, 158, 352, 185), k(51, "K", 366, 158, 391, 185),
        k(57, "L", 405, 158, 430, 185), k(63, ";", 443, 158, 468, 185), k(69, "'", 481, 158, 506, 185),
        k(81, "Enter", 521, 158, 591, 185), k(87, "PgDn", 604, 159, 629, 186),
        k(4, "Shift", 33, 195, 105, 222), k(10, "Z", 116, 195, 141, 222), k(16, "X", 155, 195, 180, 222),
        k(22, "C", 193, 195, 218, 222), k(28, "V", 232, 195, 257, 222), k(34, "B", 270, 195, 295, 222),
        k(40, "N", 309, 195, 334, 222), k(46, "M", 347, 195, 372, 222), k(52, ",", 384, 195, 409, 222),
        k(58, ".", 424, 195, 449, 222), k(64, "/", 463, 195, 488, 222), k(70, "Shift", 502, 195, 558, 222),
        k(82, "↑", 567, 195, 592, 222), k(88, "End", 605, 195, 630, 222),
        k(5, "Ctrl", 34, 234, 69, 261), k(11, "Win", 79, 234, 114, 261), k(17, "Alt", 122, 234, 157, 261),
        k(35, "Espaço", 174, 234, 400, 261), k(53, "Fn", 414, 234, 449, 261), k(59, "Ctrl", 463, 234, 497, 261),
        k(77, "←", 529, 234, 554, 261), k(83, "↓", 568, 234, 593, 261), k(89, "→", 605, 234, 630, 261),
    ]

    private static func k(_ i: Int, _ l: String, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> KeyCap {
        KeyCap(id: i, legend: l, x1: x1, y1: y1, x2: x2, y2: y2)
    }

    public static func key(_ index: Int) -> KeyCap? { keys.first { $0.id == index } }

    public static let wasd: Set<Int> = [14, 9, 15, 21]
    public static let arrows: Set<Int> = [82, 77, 83, 89]
    public static let functionRow: Set<Int> = [0, 12, 18, 24, 30, 36, 42, 48, 54, 60, 66, 72, 78]
    public static let modifiers: Set<Int> = [2, 3, 4, 5, 11, 17, 53, 59, 70, 79, 81]
    public static let navigation: Set<Int> = [85, 86, 87, 88]
}

// MARK: - Remap targets

public struct RemapOption: Identifiable, Hashable, Sendable {
    public var id: String { name }
    public let name: String
    public let action: KeyAction
}

public struct RemapGroup: Identifiable, Sendable {
    public var id: String { name }
    public let name: String
    public let options: [RemapOption]
}

public enum Keycodes {
    static let usageNames: [UInt8: String] = {
        var m: [UInt8: String] = [:]
        for (i, c) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ".enumerated() { m[UInt8(0x04 + i)] = String(c) }
        for (i, c) in "1234567890".enumerated() { m[UInt8(0x1e + i)] = String(c) }
        for i in 1...12 { m[UInt8(0x3a + i - 1)] = "F\(i)" }
        for i in 13...20 { m[UInt8(0x68 + i - 13)] = "F\(i)" }
        let extra: [UInt8: String] = [
            0x28: "Enter", 0x29: "Esc", 0x2a: "⌫", 0x2b: "Tab", 0x2c: "Espaço", 0x2d: "-", 0x2e: "=",
            0x2f: "[", 0x30: "]", 0x31: "\\", 0x32: "#", 0x33: ";", 0x34: "'", 0x35: "`", 0x36: ",",
            0x37: ".", 0x38: "/", 0x39: "Caps", 0x46: "PrtSc", 0x47: "ScrLk", 0x48: "Pause",
            0x49: "Ins", 0x4a: "Home", 0x4b: "PgUp", 0x4c: "Del", 0x4d: "End", 0x4e: "PgDn",
            0x4f: "→", 0x50: "←", 0x51: "↓", 0x52: "↑", 0x64: "ISO \\", 0x65: "Menu",
        ]
        m.merge(extra) { a, _ in a }
        return m
    }()

    static let consumerNames: [UInt16: String] = [
        0xcd: "⏯", 0xb5: "⏭", 0xb6: "⏮", 0xe2: "Mudo", 0xe9: "Vol+", 0xea: "Vol−",
        0x6f: "Brilho+", 0x70: "Brilho−", 0x223: "Início", 0x18a: "Mail", 0x192: "Calc",
    ]

    /// Mac-style modifier glyphs. The F75 sends standard HID modifiers:
    /// the "Win" key is ⌘ Command and "Alt" is ⌥ Option on a Mac.
    static func modifierText(_ bits: UInt8) -> String {
        var s = ""
        if bits & 0x11 != 0 { s += "⌃" }
        if bits & 0x44 != 0 { s += "⌥" }
        if bits & 0x22 != 0 { s += "⇧" }
        if bits & 0x88 != 0 { s += "⌘" }
        return s
    }

    /// Short label for what a key currently does.
    public static func label(_ a: KeyAction) -> String {
        let b = a.bytes
        switch b[0] {
        case 0x00:
            if b == [0, 0, 0, 0] { return "—" }
            let mods = modifierText(b[1])
            if b[3] == 0 { return mods.isEmpty ? "?" : mods }
            return mods + (usageNames[b[3]] ?? String(format: "%02X", b[3]))
        case 0x02:
            return consumerNames[UInt16(b[2]) << 8 | UInt16(b[3])] ?? "Mídia"
        case 0x03: return "Macro"
        case 0x0d: return "Fn"
        default: return "Esp."
        }
    }

    public static let groups: [RemapGroup] = {
        var letters: [RemapOption] = []
        for (i, c) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ".enumerated() { letters.append(.init(name: String(c), action: .key(UInt8(0x04 + i)))) }
        var numbers: [RemapOption] = []
        for (i, c) in "1234567890".enumerated() { numbers.append(.init(name: String(c), action: .key(UInt8(0x1e + i)))) }
        var fkeys: [RemapOption] = []
        for i in 1...12 { fkeys.append(.init(name: "F\(i)", action: .key(UInt8(0x3a + i - 1)))) }
        for i in 13...19 { fkeys.append(.init(name: "F\(i)", action: .key(UInt8(0x68 + i - 13)))) }

        return [
            RemapGroup(name: "Modificadores", options: [
                .init(name: "⌘ Command (esq.)", action: .modifier(0x08)),
                .init(name: "⌥ Option (esq.)", action: .modifier(0x04)),
                .init(name: "⌃ Control (esq.)", action: .modifier(0x01)),
                .init(name: "⇧ Shift (esq.)", action: .modifier(0x02)),
                .init(name: "⌘ Command (dir.)", action: .modifier(0x80)),
                .init(name: "⌥ Option (dir.)", action: .modifier(0x40)),
                .init(name: "⌃ Control (dir.)", action: .modifier(0x10)),
                .init(name: "⇧ Shift (dir.)", action: .modifier(0x20)),
            ]),
            RemapGroup(name: "Atalhos do Mac", options: [
                .init(name: "Spotlight (⌘ Espaço)", action: .key(0x2c, modifiers: 0x08)),
                .init(name: "Mission Control (⌃ ↑)", action: .key(0x52, modifiers: 0x01)),
                .init(name: "Captura de tela (⌘⇧4)", action: .key(0x21, modifiers: 0x0a)),
                .init(name: "Gravar tela (⌘⇧5)", action: .key(0x22, modifiers: 0x0a)),
                .init(name: "Bloquear tela (⌃⌘Q)", action: .key(0x14, modifiers: 0x09)),
                .init(name: "Trocar app (⌘ Tab)", action: .key(0x2b, modifiers: 0x08)),
                .init(name: "Copiar (⌘C)", action: .key(0x06, modifiers: 0x08)),
                .init(name: "Colar (⌘V)", action: .key(0x19, modifiers: 0x08)),
                .init(name: "Desfazer (⌘Z)", action: .key(0x1d, modifiers: 0x08)),
            ]),
            RemapGroup(name: "Mídia", options: [
                .init(name: "Tocar / pausar", action: .consumer(0xcd)),
                .init(name: "Próxima faixa", action: .consumer(0xb5)),
                .init(name: "Faixa anterior", action: .consumer(0xb6)),
                .init(name: "Mudo", action: .consumer(0xe2)),
                .init(name: "Volume +", action: .consumer(0xe9)),
                .init(name: "Volume −", action: .consumer(0xea)),
                .init(name: "Brilho da tela +", action: .consumer(0x6f)),
                .init(name: "Brilho da tela −", action: .consumer(0x70)),
            ]),
            RemapGroup(name: "Teclas especiais", options: [
                .init(name: "Esc", action: .key(0x29)), .init(name: "Enter", action: .key(0x28)),
                .init(name: "Tab", action: .key(0x2b)), .init(name: "Espaço", action: .key(0x2c)),
                .init(name: "Backspace ⌫", action: .key(0x2a)), .init(name: "Delete", action: .key(0x4c)),
                .init(name: "Caps Lock", action: .key(0x39)), .init(name: "Home", action: .key(0x4a)),
                .init(name: "End", action: .key(0x4d)), .init(name: "Page Up", action: .key(0x4b)),
                .init(name: "Page Down", action: .key(0x4e)), .init(name: "Insert", action: .key(0x49)),
                .init(name: "Print Screen", action: .key(0x46)),
                .init(name: "↑", action: .key(0x52)), .init(name: "↓", action: .key(0x51)),
                .init(name: "←", action: .key(0x50)), .init(name: "→", action: .key(0x4f)),
                .init(name: "Desativar tecla", action: .none),
            ]),
            RemapGroup(name: "Funções F1–F19", options: fkeys),
            RemapGroup(name: "Letras", options: letters),
            RemapGroup(name: "Números", options: numbers),
            RemapGroup(name: "Símbolos", options: [
                .init(name: "`", action: .key(0x35)), .init(name: "-", action: .key(0x2d)),
                .init(name: "=", action: .key(0x2e)), .init(name: "[", action: .key(0x2f)),
                .init(name: "]", action: .key(0x30)), .init(name: "\\", action: .key(0x31)),
                .init(name: ";", action: .key(0x33)), .init(name: "'", action: .key(0x34)),
                .init(name: ",", action: .key(0x36)), .init(name: ".", action: .key(0x37)),
                .init(name: "/", action: .key(0x38)),
            ]),
        ]
    }()
}

// MARK: - Colour patterns

public struct ColorPattern: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var colors: [RGB]

    public init(id: UUID = UUID(), name: String, colors: [RGB]) {
        self.id = id
        self.name = name
        self.colors = colors
    }
}

public enum PatternPresets {
    static func fill(_ f: (KeyCap) -> RGB) -> [RGB] {
        var out = Array(repeating: RGB.black, count: F75.slots)
        for k in Layout.keys { out[k.id] = f(k) }
        return out
    }

    static func t(_ k: KeyCap) -> Double { (k.centerX - Layout.minX) / (Layout.maxX - Layout.minX) }

    public static func solid(_ c: RGB) -> [RGB] { fill { _ in c } }

    public static func gradient(_ a: RGB, _ b: RGB) -> [RGB] { fill { a.mix(b, t($0)) } }

    public static func vertical(_ a: RGB, _ b: RGB) -> [RGB] {
        fill { a.mix(b, Double($0.row) / 5) }
    }

    public static func rainbow() -> [RGB] { fill { RGB(hue: t($0) * 0.85) } }

    public static func gamer(base: RGB, accent: RGB) -> [RGB] {
        fill { Layout.wasd.contains($0.id) || Layout.arrows.contains($0.id) ? accent : base }
    }

    public static func twoTone(base: RGB, accent: RGB) -> [RGB] {
        fill { Layout.modifiers.contains($0.id) || Layout.functionRow.contains($0.id) || Layout.navigation.contains($0.id) || Layout.arrows.contains($0.id) ? accent : base }
    }
}
