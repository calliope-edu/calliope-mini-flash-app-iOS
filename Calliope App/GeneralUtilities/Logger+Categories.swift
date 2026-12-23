import Foundation
import os

// Levels: debug = per packet/block or repeated state, info = milestones, notice = session events (connect, flash done), error = failures.
extension Logger {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "cc.calliope.ios.flash"

    static let app = Logger(subsystem: subsystem, category: "App")
    static let ble = Logger(subsystem: subsystem, category: "BLE")
    static let flash = Logger(subsystem: subsystem, category: "Flash")
    static let editor = Logger(subsystem: subsystem, category: "Editor")
    static let hex = Logger(subsystem: subsystem, category: "Hex")
    static let usb = Logger(subsystem: subsystem, category: "USB")
    static let data = Logger(subsystem: subsystem, category: "Data")
}
