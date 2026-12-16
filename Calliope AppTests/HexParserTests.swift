//
//  HexParserTests.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import XCTest
@testable import Calliope_App

final class HexParserTests: XCTestCase {

    // MARK: - makeCodeTarget

    func testMakeCodeTargetOfMakeCodePrograms() {
        XCTAssertEqual(HexParser(url: HexFixture.makeCodeV12.url).makeCodeTarget(), "calliopemini")
        XCTAssertEqual(HexParser(url: HexFixture.makeCodeV3.url).makeCodeTarget(), "calliopemini")
    }

    func testMakeCodeTargetOfAnArcadeProgram() {
        XCTAssertEqual(HexParser(url: HexFixture.arcade.url).makeCodeTarget(), "arcade")
    }

    func testMakeCodeTargetIsNilWithoutAnEmbeddedProject() {
        XCTAssertNil(HexParser(url: HexFixture.microPython.url).makeCodeTarget())
    }

    func testMakeCodeTargetIsNilWhenTheMetadataIsCutOff() throws {
        let lines = try String(contentsOf: HexFixture.makeCodeV3.url, encoding: .utf8).components(separatedBy: "\n")
        let magicLine = try XCTUnwrap(lines.firstIndex { $0.contains("41140E2FB82FA2BB") })
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).hex")
        try lines[...magicLine].joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }

        XCTAssertNil(HexParser(url: url).makeCodeTarget())
    }
}
