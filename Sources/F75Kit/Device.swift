import Foundation
import IOKit.hid

public enum F75Error: LocalizedError {
    case notConnected
    case openFailed(IOReturn)
    case transfer(IOReturn)
    case badReply(String)
    case refused(String)
    case verifyFailed(String)

    public var errorDescription: String? {
        switch self {
        case .notConnected:
            return "Teclado não conectado."
        case .openFailed(let r):
            return r == kIOReturnNotPermitted
                ? "O macOS bloqueou o acesso ao teclado. Libere o app em Ajustes do Sistema › Privacidade e Segurança › Monitoramento de Entrada."
                : String(format: "Não consegui abrir o teclado (0x%08x).", r)
        case .transfer(let r):
            return String(format: "Falha na comunicação USB (0x%08x).", r)
        case .badReply(let what):
            return "Resposta inválida do teclado ao ler \(what). Tente de novo."
        case .refused(let why):
            return "Escrita recusada por segurança: \(why)"
        case .verifyFailed(let what):
            return "O teclado não confirmou a gravação de \(what)."
        }
    }
}

/// The configuration channel of a wired AULA F75.
///
/// Not thread-safe: use it from one serial queue.
public final class F75Device: @unchecked Sendable {
    let device: IOHIDDevice

    init(device: IOHIDDevice) {
        self.device = device
    }

    func open() throws {
        let r = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        guard r == kIOReturnSuccess else { throw F75Error.openFailed(r) }
    }

    public func close() {
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    // MARK: Raw transfers

    private func setFeature(_ report: [UInt8]) throws {
        let r = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, CFIndex(F75.reportID), report, report.count)
        guard r == kIOReturnSuccess else { throw F75Error.transfer(r) }
    }

    private func getFeature() throws -> [UInt8] {
        var buf = [UInt8](repeating: 0, count: F75.reportLength)
        var len = CFIndex(buf.count)
        let r = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, CFIndex(F75.reportID), &buf, &len)
        guard r == kIOReturnSuccess else { throw F75Error.transfer(r) }
        return Array(buf.prefix(Int(len)))
    }

    /// Read one table. The firmware sometimes answers with a truncated or
    /// zeroed buffer while busy, so the reply is validated and retried.
    func read(_ cmd: UInt8, sub: UInt8 = 0, length: Int, what: String, valid: ([UInt8]) -> Bool = { _ in true }) throws -> [UInt8] {
        var lastError: Error = F75Error.badReply(what)
        for attempt in 0..<6 {
            if attempt > 0 { usleep(attempt < 3 ? 60_000 : 200_000) }
            do {
                try setFeature(F75.request(cmd, sub: sub, length: length))
                usleep(25_000)
                let reply = try getFeature()
                guard reply.count >= F75.headerLength + length, reply[1] == cmd, reply[2] == sub else { continue }
                let data = Array(reply[F75.headerLength..<F75.headerLength + length])
                if valid(data) { return data }
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    /// Write one table, wait for the firmware, then read it back and compare.
    func write(_ cmd: UInt8, sub: UInt8 = 0, data: [UInt8], what: String, readBack: () throws -> [UInt8]) throws {
        try setFeature(F75.request(cmd, sub: sub, length: data.count, payload: data))
        usleep(F75.settleMicroseconds)
        for attempt in 0..<3 {
            if attempt > 0 { usleep(300_000) }
            if (try? readBack()) == data { return }
        }
        throw F75Error.verifyFailed(what)
    }

    // MARK: Tables

    public func readLighting() throws -> LightingBlock {
        let raw = try read(F75.Command.readLighting, length: F75.lightingLength, what: "a iluminação", valid: LightingBlock.isValid)
        return LightingBlock(raw: raw)!
    }

    /// Write the lighting block, allowing only bytes whose meaning is known to change.
    public func writeLighting(_ block: LightingBlock) throws {
        let current = try readLighting()
        if current == block { return }
        let changed = (0..<F75.lightingLength).filter { current.raw[$0] != block.raw[$0] }
        let unknown = changed.filter { !LightingBlock.writable.contains($0) }
        guard unknown.isEmpty else { throw F75Error.refused("bytes desconhecidos \(unknown) mudariam.") }
        try write(F75.Command.writeLighting, data: block.raw, what: "a iluminação") { try readLighting().raw }
    }

    public func readPerKey() throws -> [RGB] {
        PerKeyTable.decode(try readPerKeyRaw())
    }

    func readPerKeyRaw() throws -> [UInt8] {
        try read(F75.Command.readPerKey, length: F75.perKeyLength, what: "as cores por tecla")
    }

    /// Store per-key colours (persist on the keyboard). Shown while effect 32 is active.
    public func writePerKey(_ colors: [RGB]) throws {
        let data = PerKeyTable.encode(colors)
        if (try? readPerKeyRaw()) == data { return }
        try write(F75.Command.writePerKey, data: data, what: "as cores por tecla") { try readPerKeyRaw() }
    }

    public func readPalette() throws -> [UInt8] {
        try read(F75.Command.readPalette, length: F75.paletteLength, what: "as paletas", valid: Palette.isValid)
    }

    /// Write the palette page, then re-send the unchanged lighting block so the
    /// firmware applies it (what the official app does).
    public func writePalette(_ page: [UInt8]) throws {
        guard Palette.isValid(page) else { throw F75Error.refused("paleta danificada.") }
        let current = try readPalette()
        if current == page { return }
        // Only the 490 palette bytes may change; padding and signature go back as read.
        guard page[490...] == current[490...] else { throw F75Error.refused("a escrita mudaria o fim da página de paletas.") }
        let lighting = try readLighting()
        try write(F75.Command.writePalette, data: page, what: "a paleta") { try readPalette() }
        try write(F75.Command.writeLighting, data: lighting.raw, what: "a iluminação") { try readLighting().raw }
    }

    public func readKeymap(layer: UInt8 = 0) throws -> [UInt8] {
        try read(F75.Command.readKeymap, sub: layer, length: F75.keymapLength, what: "o mapa de teclas", valid: Keymap.isValid)
    }

    /// Write the base keymap layer. The Fn layer is never written.
    public func writeKeymap(_ page: [UInt8]) throws {
        guard Keymap.isValid(page) else { throw F75Error.refused("mapa de teclas danificado.") }
        guard Keymap.action(in: page, index: F75.fnIndex).isFn else { throw F75Error.refused("a tecla Fn precisa continuar no lugar.") }
        let current = try readKeymap()
        if current == page { return }
        try write(F75.Command.writeKeymap, data: page, what: "o mapa de teclas") { try readKeymap() }
    }

    // MARK: Backup

    public struct Backup: Codable, Equatable, Sendable {
        public var created: Date
        public var lighting: String
        public var keymap: String
        public var keymapFn: String
        public var perKey: String
        public var palette: String
    }

    public func backup() throws -> Backup {
        func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02x", $0) }.joined() }
        return Backup(
            created: Date(),
            lighting: hex(try readLighting().raw),
            keymap: hex(try readKeymap(layer: 0)),
            keymapFn: hex(try readKeymap(layer: 1)),
            perKey: hex(try readPerKeyRaw()),
            palette: hex(try readPalette())
        )
    }

    /// Restore the base keymap, colours, palettes and lighting from a backup.
    /// The Fn layer is read-only and is not restored.
    public func restore(_ b: Backup) throws {
        func bytes(_ s: String) -> [UInt8] {
            var out: [UInt8] = []
            var i = s.startIndex
            while i < s.endIndex, let j = s.index(i, offsetBy: 2, limitedBy: s.endIndex) {
                out.append(UInt8(s[i..<j], radix: 16) ?? 0)
                i = j
            }
            return out
        }
        try writeKeymap(bytes(b.keymap))
        let perKey = bytes(b.perKey)
        guard perKey.count == F75.perKeyLength else { throw F75Error.refused("backup de cores inválido.") }
        try writePerKey(PerKeyTable.decode(perKey))
        try writePalette(bytes(b.palette))
        guard let lighting = LightingBlock(raw: bytes(b.lighting)) else { throw F75Error.refused("backup de iluminação inválido.") }
        try writeLighting(lighting)
    }
}

/// Watches for the wired F75 being plugged in and out.
public final class KeyboardMonitor {
    private let manager: IOHIDManager
    private var current: IOHIDDevice?
    public var onConnect: ((F75Device) -> Void)?
    public var onDisconnect: (() -> Void)?
    public var onError: ((Error) -> Void)?

    public init() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDVendorIDKey: F75.vendorID,
            kIOHIDProductIDKey: F75.productID,
        ] as CFDictionary)
    }

    /// Ask macOS for Input Monitoring access, needed to open a keyboard's HID device.
    public static func requestAccess() -> Bool {
        if IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted { return true }
        return IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    }

    public func start() {
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, device in
            guard let ctx else { return }
            Unmanaged<KeyboardMonitor>.fromOpaque(ctx).takeUnretainedValue().matched(device)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, device in
            guard let ctx else { return }
            Unmanaged<KeyboardMonitor>.fromOpaque(ctx).takeUnretainedValue().removed(device)
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    }

    /// The vendor collection is the interface that declares the 520-byte feature report.
    private static func isConfigInterface(_ device: IOHIDDevice) -> Bool {
        (IOHIDDeviceGetProperty(device, kIOHIDMaxFeatureReportSizeKey as CFString) as? Int ?? 0) >= F75.reportLength
    }

    private func matched(_ device: IOHIDDevice) {
        guard current == nil, Self.isConfigInterface(device) else { return }
        let dev = F75Device(device: device)
        do {
            try dev.open()
            current = device
            onConnect?(dev)
        } catch {
            onError?(error)
        }
    }

    private func removed(_ device: IOHIDDevice) {
        guard let current, CFEqual(current, device) else { return }
        self.current = nil
        onDisconnect?()
    }

    /// Synchronous one-shot lookup, for the command line tool.
    public static func openFirst() throws -> F75Device {
        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(mgr, [kIOHIDVendorIDKey: F75.vendorID, kIOHIDProductIDKey: F75.productID] as CFDictionary)
        let devices = (IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice>) ?? []
        guard let device = devices.first(where: isConfigInterface) else { throw F75Error.notConnected }
        let dev = F75Device(device: device)
        try dev.open()
        return dev
    }
}
