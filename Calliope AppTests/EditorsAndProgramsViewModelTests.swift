//
//  EditorsAndProgramsViewModelTests.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import Combine
import UIKit
import XCTest
@testable import Calliope_App

@MainActor
final class EditorsAndProgramsViewModelTests: XCTestCase {

    private var settings: FakeSettingsStore!
    private var notificationCenter: NotificationCenter!
    private var coordinator: RootCoordinator!

    override func setUp() {
        super.setUp()
        settings = FakeSettingsStore()
        notificationCenter = NotificationCenter()
        coordinator = RootCoordinator()
    }

    // MARK: - Tests

    func testAllEditorsAreShownWhenEnabled() {
        let viewModel = makeViewModel()

        XCTAssertEqual(viewModel.editors.map(\.name), ["Calliope mini Blocks", "MakeCode", "Scan", "Micropython", "Arcade", "Open Roberta Lab"])
    }

    func testDisabledMakeCodeHidesMakeCodeAndScan() {
        settings.isMakeCodeEnabled = false

        let viewModel = makeViewModel()

        XCTAssertEqual(viewModel.editors.map(\.name), ["Calliope mini Blocks", "Micropython", "Arcade", "Open Roberta Lab"])
    }

    func testDisabledArcadeAndRobertaAreHidden() {
        settings.isArcadeEnabled = false
        settings.isRobertaEnabled = false

        let viewModel = makeViewModel()

        XCTAssertEqual(viewModel.editors.map(\.name), ["Calliope mini Blocks", "MakeCode", "Scan", "Micropython"])
    }

    func testDisabledBlocksIsHidden() {
        settings.isBlocksMiniEditorEnabled = false

        let viewModel = makeViewModel()

        XCTAssertEqual(viewModel.editors.map(\.name), ["MakeCode", "Scan", "Micropython", "Arcade", "Open Roberta Lab"])
    }

    func testDisabledMicroPythonIsHidden() {
        settings.isMicroPythonEnabled = false

        let viewModel = makeViewModel()

        XCTAssertEqual(viewModel.editors.map(\.name), ["Calliope mini Blocks", "MakeCode", "Scan", "Arcade", "Open Roberta Lab"])
    }

    func testChangedSettingsUpdateTheEditors() {
        let viewModel = makeViewModel()
        let updated = expectation(description: "editors updated")
        let observer = viewModel.$editors.dropFirst().sink { editors in
            XCTAssertFalse(editors.map(\.name).contains("Arcade"))
            updated.fulfill()
        }

        settings.isArcadeEnabled = false
        notificationCenter.post(name: UserDefaults.didChangeNotification, object: nil)

        wait(for: [updated], timeout: 1)
        observer.cancel()
    }

    func testReturningToTheAppUpdatesTheEditors() {
        let viewModel = makeViewModel()
        let updated = expectation(description: "editors updated")
        let observer = viewModel.$editors.dropFirst().sink { editors in
            XCTAssertFalse(editors.map(\.name).contains("Micropython"))
            updated.fulfill()
        }

        settings.isMicroPythonEnabled = false
        notificationCenter.post(name: UIApplication.willEnterForegroundNotification, object: nil)

        wait(for: [updated], timeout: 1)
        observer.cancel()
    }

    func testOpeningAFileInMakeCodeNavigatesToMakeCodeWithACopyOfTheFile() throws {
        let file = HexFixture.makeCodeV3.url
        let viewModel = makeViewModel()

        viewModel.openFile(result: .success(file))
        XCTAssertNil(openAction(in: "Arcade", of: viewModel))
        XCTAssertNil(openAction(in: "MicroPython", of: viewModel))
        try XCTUnwrap(openAction(in: "MakeCode", of: viewModel)).execute()

        XCTAssertEqual(coordinator.selectedTab, 1)
        guard case .makeCodeWithFile(let copy) = coordinator.pendingEditorsRoute else {
            return XCTFail("Expected MakeCode with a file, got \(String(describing: coordinator.pendingEditorsRoute))")
        }
        try assertIsCopy(copy, of: file)
    }

    func testOpeningAFileInArcadeNavigatesToArcadeWithACopyOfTheFile() throws {
        let file = HexFixture.arcade.url
        let viewModel = makeViewModel()

        viewModel.openFile(result: .success(file))
        XCTAssertNil(openAction(in: "MakeCode", of: viewModel))
        XCTAssertNil(openAction(in: "MicroPython", of: viewModel))
        try XCTUnwrap(openAction(in: "Arcade", of: viewModel)).execute()

        XCTAssertEqual(coordinator.selectedTab, 1)
        guard case .arcadeWithFile(let copy) = coordinator.pendingEditorsRoute else {
            return XCTFail("Expected Arcade with a file, got \(String(describing: coordinator.pendingEditorsRoute))")
        }
        try assertIsCopy(copy, of: file)
    }

    func testOpeningAFileInMicroPythonNavigatesToMicroPythonWithACopyOfTheFile() throws {
        let file = HexFixture.microPython.url
        let viewModel = makeViewModel()

        viewModel.openFile(result: .success(file))
        XCTAssertNil(openAction(in: "MakeCode", of: viewModel))
        XCTAssertNil(openAction(in: "Arcade", of: viewModel))
        try XCTUnwrap(openAction(in: "MicroPython", of: viewModel)).execute()

        XCTAssertEqual(coordinator.selectedTab, 1)
        guard case .microPythonWithFile(let copy) = coordinator.pendingEditorsRoute else {
            return XCTFail("Expected MicroPython with a file, got \(String(describing: coordinator.pendingEditorsRoute))")
        }
        try assertIsCopy(copy, of: file)
    }

    func testFilesWithoutAnEmbeddedProjectCannotBeOpenedInAnEditor() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).hex")
        try ":020000040000FA\n:00000001FF\n".write(to: file, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
        let viewModel = makeViewModel()

        viewModel.openFile(result: .success(file))

        XCTAssertNotNil(viewModel.alert)
        XCTAssertNil(openAction(in: "MakeCode", of: viewModel))
        XCTAssertNil(openAction(in: "Arcade", of: viewModel))
        XCTAssertNil(openAction(in: "MicroPython", of: viewModel))
    }

    func testOpenRobertaProgramsCannotBeOpenedInAnEditor() {
        for fixture in [HexFixture.nepoV12, .nepoV3] {
            let viewModel = makeViewModel()

            viewModel.openFile(result: .success(fixture.url))

            XCTAssertNotNil(viewModel.alert, fixture.rawValue)
            XCTAssertNil(openAction(in: "MakeCode", of: viewModel), fixture.rawValue)
            XCTAssertNil(openAction(in: "Arcade", of: viewModel), fixture.rawValue)
            XCTAssertNil(openAction(in: "MicroPython", of: viewModel), fixture.rawValue)
        }
    }

    func testFilesCannotBeOpenedInDisabledEditors() {
        let cases: [(setting: ReferenceWritableKeyPath<FakeSettingsStore, Bool>, fixture: HexFixture, editorName: String)] = [
            (\.isMakeCodeEnabled, .makeCodeV3, "MakeCode"),
            (\.isArcadeEnabled, .arcade, "Arcade"),
            (\.isMicroPythonEnabled, .microPython, "MicroPython"),
        ]
        for (setting, fixture, editorName) in cases {
            settings = FakeSettingsStore()
            settings[keyPath: setting] = false
            let viewModel = makeViewModel()

            viewModel.openFile(result: .success(fixture.url))

            XCTAssertNotNil(viewModel.alert, editorName)
            XCTAssertNil(openAction(in: editorName, of: viewModel), editorName)
        }
    }

    // MARK: - Helpers

    private func openAction(in editorName: String, of viewModel: EditorsAndProgramsViewModel) -> StandardAlertAction? {
        let title = String(format: NSLocalizedString("Open in %@", comment: ""), editorName)
        return viewModel.alert?.actions.first { $0.title == title }
    }

    private func assertIsCopy(_ copy: URL, of file: URL, line: UInt = #line) throws {
        XCTAssertNotEqual(copy, file, line: line)
        XCTAssertEqual(copy.lastPathComponent, file.lastPathComponent, line: line)
        XCTAssertEqual(try Data(contentsOf: copy), try Data(contentsOf: file), line: line)
    }

    private func makeViewModel() -> EditorsAndProgramsViewModel {
        let connection = FakeDeviceConnection()
        let usbPolicy = USBTransferPolicy(isSharedIPad: false, systemMajorVersion: 26)
        let uploadViewModel = UploadViewModel(
            flashService: FlashService(connection: connection),
            connection: connection,
            connectionPanel: MatrixConnectionViewModel(connection: PreviewDeviceConnectionService(), usbPolicy: usbPolicy),
            usbPolicy: usbPolicy
        )
        return EditorsAndProgramsViewModel(uploadViewModel: uploadViewModel, settings: settings, coordinator: coordinator, notificationCenter: notificationCenter)
    }
}
