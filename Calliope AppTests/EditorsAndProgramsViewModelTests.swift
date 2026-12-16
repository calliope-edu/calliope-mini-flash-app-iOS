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
        let contents = ":020000040000FA\n:00000001FF\n"
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("open-in-makecode-test.hex")
        try contents.write(to: file, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
        let viewModel = makeViewModel()

        viewModel.openFile(result: .success(file))
        let action = try XCTUnwrap(viewModel.alert?.actions.first { $0.title == NSLocalizedString("Open in MakeCode", comment: "") })
        action.execute()

        XCTAssertEqual(coordinator.selectedTab, 1)
        guard case .makeCodeWithFile(let copy) = coordinator.pendingEditorsRoute else {
            return XCTFail("Expected MakeCode with a file, got \(String(describing: coordinator.pendingEditorsRoute))")
        }
        XCTAssertNotEqual(copy, file)
        XCTAssertEqual(copy.lastPathComponent, file.lastPathComponent)
        XCTAssertEqual(try String(contentsOf: copy, encoding: .utf8), contents)
    }

    // MARK: - Helpers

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
