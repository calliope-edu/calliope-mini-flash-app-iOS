//
//  EditorImportFileScriptTests.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import XCTest
@testable import Calliope_App

final class EditorImportFileScriptTests: XCTestCase {

    private let data = Data("program".utf8)

    func testMakeCodeAndArcadeImportTheFileWithMakeCodesImportFile() throws {
        for editor: Editor in [MakeCode(url: nil), ArcadeEditor(url: nil)] {
            let script = try XCTUnwrap(editor.importFileScript(data: data, name: "my \"program\".hex"), editor.name)

            XCTAssertTrue(script.contains("editor.importFile(file)"), editor.name)
            XCTAssertTrue(script.contains(data.base64EncodedString()), editor.name)
            XCTAssertTrue(script.contains(#""my \"program\".hex""#), editor.name)
        }
    }

    func testMicroPythonImportsTheFileWithTheOpenInput() throws {
        let script = try XCTUnwrap(MicroPython(url: nil).importFileScript(data: data, name: "my \"program\".hex"))

        XCTAssertTrue(script.contains(#"input[type="file"][data-testid="open-input"]"#))
        XCTAssertTrue(script.contains("input.dispatchEvent(new Event('change', { bubbles: true }))"))
        XCTAssertTrue(script.contains(data.base64EncodedString()))
        XCTAssertTrue(script.contains(#""my \"program\".hex""#))
    }

    func testOtherEditorsCannotImportFiles() {
        for editor: Editor in [RobertaEditor(url: nil), CampusBlocksEditor(campusUrl: nil)] {
            XCTAssertNil(editor.importFileScript(data: data, name: "program.hex"), editor.name)
        }
    }
}
