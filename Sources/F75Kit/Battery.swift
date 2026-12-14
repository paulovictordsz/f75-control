import Foundation
import IOKit.hid

/// Battery level over the wireless links (Bluetooth `3554:FA07`, 2.4 GHz receiver
/// `3554:FA09`). The cable link has no battery query, and while charging the
/// firmware reports 100 anyway.
///
/// READ ONLY, on purpose: this type can only send the battery read request
/// `0x4A`. Writes over the radio have reportedly left an F75 unable to type until
/// its firmware was reflashed, so no other command is ever built here.
///
/// Request: report 0x13, 20 bytes `13 4A 00 … 00 5D` (last byte = sum of bytes 0-18).
/// Reply:   `13 4A 01 00 02 <level 1-100> <state> 00 … <sum>`, state 0x01 on
/// battery, 0x10 with external power. Checked on this keyboard over Bluetooth:
/// `13 4A 01 00 02 64 01 … C5` (100%, on battery).
public struct BatteryStatus: Equatable, Sendable {
    public let level: Int
    public let externalPower: Bool
    public let link: String
}

public final class BatteryMonitor {
    public static let vendorID = 0x3554
    private static let reportID: UInt8 = 0x13
    private static let readStatus: UInt8 = 0x4A
    private static let length = 20

    private let manager: IOHIDManager
    private var device: IOHIDDevice?
    private var link = ""
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    private var timer: Timer?

    /// Called on the main thread with each valid reading, or nil when the
    /// keyboard is not reachable over the radio.
    public var onUpdate: ((BatteryStatus?) -> Void)?

    public init() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: Self.vendorID] as CFDictionary)
    }

    deinit { buffer.deallocate() }

    public func start(every interval: TimeInterval = 120) {
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, d in
            guard let ctx else { return }
            Unmanaged<BatteryMonitor>.fromOpaque(ctx).takeUnretainedValue().matched(d)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, d in
            guard let ctx else { return }
            Unmanaged<BatteryMonitor>.fromOpaque(ctx).takeUnretainedValue().removed(d)
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in self?.refresh() }
    }

    /// Ask the keyboard for its level (a single read request).
    public func refresh() {
        guard let device else { return }
        var req = [UInt8](repeating: 0, count: Self.length)
        req[0] = Self.reportID
        req[1] = Self.readStatus
        req[Self.length - 1] = UInt8(req[0..<(Self.length - 1)].reduce(0) { ($0 + Int($1)) & 0xFF })
        _ = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(Self.reportID), req, req.count)
    }

    private static func hasVendorChannel(_ d: IOHIDDevice) -> Bool {
        let pairs = (IOHIDDeviceGetProperty(d, kIOHIDDeviceUsagePairsKey as CFString) as? [[String: Int]]) ?? []
        return pairs.contains { $0[kIOHIDDeviceUsagePageKey] == 0xFF02 && $0[kIOHIDDeviceUsageKey] == 0x02 }
    }

    private func matched(_ d: IOHIDDevice) {
        guard device == nil, Self.hasVendorChannel(d) else { return }
        guard IOHIDDeviceOpen(d, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else { return }
        let transport = IOHIDDeviceGetProperty(d, kIOHIDTransportKey as CFString) as? String ?? ""
        let pid = IOHIDDeviceGetProperty(d, kIOHIDProductIDKey as CFString) as? Int ?? 0
        link = transport.localizedCaseInsensitiveContains("bluetooth") ? "Bluetooth" : (pid == 0xFA09 ? "2.4 GHz" : "sem fio")
        device = d
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(d, buffer, 64, { ctx, _, _, _, _, report, len in
            guard let ctx else { return }
            Unmanaged<BatteryMonitor>.fromOpaque(ctx).takeUnretainedValue().received(report, len)
        }, ctx)
        IOHIDDeviceScheduleWithRunLoop(d, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        // Give the link a moment before the first request.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.refresh() }
    }

    private func removed(_ d: IOHIDDevice) {
        guard let device, CFEqual(device, d) else { return }
        self.device = nil
        onUpdate?(nil)
    }

    private func received(_ report: UnsafeMutablePointer<UInt8>, _ len: CFIndex) {
        guard len >= Self.length, report[0] == Self.reportID, report[1] & 0x7F == Self.readStatus else { return }
        let sum = (0..<(Self.length - 1)).reduce(0) { ($0 + Int(report[$1])) & 0xFF }
        guard sum == Int(report[Self.length - 1]) else { return }
        let level = Int(report[5]), state = report[6]
        guard (1...100).contains(level) else { return }
        onUpdate?(BatteryStatus(level: level, externalPower: state == 0x10, link: link))
    }
}
