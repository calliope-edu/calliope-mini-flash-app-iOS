//
//  LogExport.swift
//  Calliope App
//
//  Copyright © 2026 calliope. All rights reserved.
//

import Foundation
import OSLog

struct LogLine: Equatable {
    let date: Date
    let category: String
    let level: OSLogEntryLog.Level
    let message: String
}

enum LogExport {
    static func currentLaunch() throws -> String {
        let store = try OSLogStore(scope: .currentProcessIdentifier)
        let predicate = NSPredicate(format: "subsystem == %@", Logger.subsystem)
        let lines = try store.getEntries(matching: predicate)
            .compactMap { $0 as? OSLogEntryLog }
            .filter { $0.level.rawValue >= OSLogEntryLog.Level.info.rawValue }
            .map { LogLine(date: $0.date, category: $0.category, level: $0.level, message: $0.composedMessage) }
        return format(lines)
    }

    static func format(_ lines: [LogLine], timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "HH:mm:ss.SSS"
        return lines
            .map { "\(formatter.string(from: $0.date)) [\($0.category)] \(name(of: $0.level)): \($0.message)" }
            .joined(separator: "\n")
    }

    private static func name(of level: OSLogEntryLog.Level) -> String {
        switch level {
        case .debug: return "debug"
        case .info: return "info"
        case .notice: return "notice"
        case .error: return "error"
        case .fault: return "fault"
        case .undefined: return "undefined"
        @unknown default: return "unknown"
        }
    }
}
