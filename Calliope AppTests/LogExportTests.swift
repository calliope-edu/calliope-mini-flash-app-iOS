//
//  LogExportTests.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import OSLog
import XCTest
@testable import Calliope_App

final class LogExportTests: XCTestCase {

    private let utc = TimeZone(identifier: "UTC")!

    func testLineShowsTimeCategoryLevelAndMessage() {
        let line = LogLine(date: Date(timeIntervalSince1970: 43_421.25), category: "Flash", level: .notice, message: "Partial flashing done in 7.51s")

        XCTAssertEqual(LogExport.format([line], timeZone: utc), "12:03:41.250 [Flash] notice: Partial flashing done in 7.51s")
    }

    func testLinesKeepTheirOrderOnePerLine() {
        let lines = [
            LogLine(date: Date(timeIntervalSince1970: 0), category: "BLE", level: .info, message: "connected"),
            LogLine(date: Date(timeIntervalSince1970: 1), category: "USB", level: .error, message: "transfer failed"),
        ]

        XCTAssertEqual(LogExport.format(lines, timeZone: utc), "00:00:00.000 [BLE] info: connected\n00:00:01.000 [USB] error: transfer failed")
    }

    func testNoLinesGiveAnEmptyLog() {
        XCTAssertEqual(LogExport.format([], timeZone: utc), "")
    }
}
