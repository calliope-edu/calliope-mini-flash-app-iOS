//
//  HexFileStoreDialogTests.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import XCTest
@testable import Calliope_App

@MainActor
final class HexFileStoreDialogTests: XCTestCase {

    private var directory: URL!
    private var connection: FakeDeviceConnection!

    override func setUpWithError() throws {
        try super.setUpWithError()
        Calliope.isConnectionSwitching = false
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        connection = FakeDeviceConnection()
        connection.currentCalliope = FakeCalliope()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
        Calliope.isConnectionSwitching = false
        try super.tearDownWithError()
    }

    // MARK: - Tests

    // A file opened from outside the app is only readable while its security scope lasts,
    // which a test cannot take away. Deleting the original stands in for losing that access.
    func testOpenedFileCanBeTransferredAfterAccessToTheOriginalIsLost() throws {
        let original = try makeV3HexFile()
        let alertPublisher = RootAlertPublisher()
        let uploadViewModel = makeUploadViewModel()

        HexFileStoreDialog.showStoreHexUI(
            alertPublisher: alertPublisher,
            uploadViewModel: uploadViewModel,
            hexFile: original,
            notSaved: { _ in }
        )
        try FileManager.default.removeItem(at: original)
        try XCTUnwrap(alertPublisher.alert?.actions.first).handler()
        try XCTUnwrap(uploadViewModel.alert?.actions.first).handler()
        drainMainQueue()

        XCTAssertTrue(uploadViewModel.isUploading, "the flash did not start")
        XCTAssertNil(uploadViewModel.transferResult)
    }

    // MARK: - Helpers

    private func makeV3HexFile() throws -> URL {
        let url = directory.appendingPathComponent("Program.hex")
        let lines = [HexParser.HexVersion.v3.rawValue, ":00000001FF"]
        try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: url)
        return url
    }

    private func makeUploadViewModel() -> UploadViewModel {
        let usbPolicy = USBTransferPolicy(isSharedIPad: false, systemMajorVersion: 26)
        return UploadViewModel(
            flashService: FlashService(connection: connection),
            connection: connection,
            connectionPanel: MatrixConnectionViewModel(connection: PreviewDeviceConnectionService(), usbPolicy: usbPolicy),
            usbPolicy: usbPolicy,
            resultDisplayDuration: 60
        )
    }

    // Flash events are delivered asynchronously on the main queue.
    private func drainMainQueue() {
        let drained = expectation(description: "main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 1)
    }
}
