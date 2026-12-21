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

    // MARK: - hasMicroPythonProgram

    func testHasMicroPythonProgramForAMicroPythonProgram() {
        XCTAssertTrue(HexParser(url: HexFixture.microPython.url).hasMicroPythonProgram())
    }

    func testHasNoMicroPythonProgramForMakeCodeAndArcadePrograms() {
        XCTAssertFalse(HexParser(url: HexFixture.makeCodeV12.url).hasMicroPythonProgram())
        XCTAssertFalse(HexParser(url: HexFixture.makeCodeV3.url).hasMicroPythonProgram())
        XCTAssertFalse(HexParser(url: HexFixture.arcade.url).hasMicroPythonProgram())
    }

    func testHasNoMicroPythonProgramForOpenRobertaPrograms() {
        XCTAssertFalse(HexParser(url: HexFixture.nepoV12.url).hasMicroPythonProgram())
        // Has a main.py, but in a plain Intel Hex the Python editor cannot read
        XCTAssertFalse(HexParser(url: HexFixture.nepoV3.url).hasMicroPythonProgram())
    }

    func testHasNoMicroPythonProgramWithoutMainPy() throws {
        let contents = try String(contentsOf: HexFixture.microPython.url, encoding: .utf8)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).hex")
        // Drops the records starting main.py (FE 43 07 "main.py"), leaving only the MicroPython runtime
        let lines = contents.components(separatedBy: "\n").filter { !$0.contains("FE43076D61696E2E7079") }
        XCTAssertLessThan(lines.count, contents.components(separatedBy: "\n").count)
        try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }

        XCTAssertFalse(HexParser(url: url).hasMicroPythonProgram())
    }
}
