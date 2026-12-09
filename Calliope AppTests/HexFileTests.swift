//
//  HexFileTests.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import XCTest
@testable import Calliope_App

final class HexFileTests: XCTestCase {

    private var directory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
        try super.tearDownWithError()
    }

    // MARK: - calliopeV3Bin

    func testV3BinIsEmptyWhenTheHexHasNoDataInTheV3Range() throws {
        let file = try makeHexFile([
            record(type: 0x04, address: 0x0000, data: [0x00, 0x01]),
            record(type: 0x00, address: 0x8000, data: [UInt8](repeating: 0xAA, count: 16)),
            record(type: 0x01, address: 0x0000, data: []),
        ])

        XCTAssertEqual(file.calliopeV3Bin, Data())
    }

    func testV3BinSkipsBlankLines() throws {
        let file = try makeHexFile([
            "",
            record(type: 0x04, address: 0x0000, data: [0x00, 0x01]),
            record(type: 0x00, address: 0xC000, data: [0x01, 0x02]),
            record(type: 0x01, address: 0x0000, data: []),
        ])

        XCTAssertEqual(file.calliopeV3Bin, Data([0x01, 0x02]))
    }

    // MARK: - Helpers

    private func makeHexFile(_ records: [String]) throws -> HexFile {
        let url = directory.appendingPathComponent("Program.hex")
        try Data((records.joined(separator: "\n") + "\n").utf8).write(to: url)
        return HexFile(url: url, name: "Program", date: Date())
    }

    /// Builds an Intel HEX record including its checksum.
    private func record(type: UInt8, address: UInt16, data: [UInt8]) -> String {
        let bytes = [UInt8(data.count), UInt8(address >> 8), UInt8(address & 0xFF), type] + data
        let checksum = UInt8(truncatingIfNeeded: 0x100 - Int(bytes.reduce(0) { $0 &+ $1 }))
        return ":" + (bytes + [checksum]).map { String(format: "%02X", $0) }.joined()
    }
}
