//
//  FlashServiceTests.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import XCTest
@testable import Calliope_App

@MainActor
final class FlashServiceTests: XCTestCase {

    private var connection: FakeDeviceConnection!
    private var device: FakeCalliope!
    private var service: FlashService!
    private var events: [String] = []

    override func setUp() {
        super.setUp()
        Calliope.isConnectionSwitching = false
        connection = FakeDeviceConnection()
        device = FakeCalliope()
        connection.currentCalliope = device
        service = FlashService(connection: connection)
        events = []
    }

    override func tearDown() {
        Calliope.isConnectionSwitching = false
        super.tearDown()
    }

    // MARK: - Tests

    func testSuccessfulFlashReportsProgressThenCompletion() {
        flash()
        device.reportProgress(50)
        device.reportState(.completed)

        XCTAssertEqual(receivedEvents(), ["progress(0.0)", "progress(0.5)", "completed"])
    }

    func testIncompatibleHexIsRejectedBeforeTouchingTheDevice() {
        flash(FakeHex(hexTypes: [.v2]))

        XCTAssertEqual(receivedEvents(), ["failed(incompatibleHex)"])
    }

    func testNewFlashIsRejectedWhileOneIsRunning() {
        var firstEvents: [String] = []
        service.flash(FakeHex()) { firstEvents.append($0.label) }

        flash()
        device.reportProgress(80)
        device.reportState(.completed)

        XCTAssertEqual(receivedEvents(), ["failed(alreadyFlashing)"])
        XCTAssertEqual(firstEvents, ["progress(0.0)", "progress(0.8)", "completed"])
    }

    func testNewFlashIsAcceptedOnceThePreviousOneEnded() {
        service.flash(FakeHex()) { _ in }
        device.reportState(.completed)

        flash()
        device.reportState(.completed)

        XCTAssertEqual(receivedEvents(), ["progress(0.0)", "completed"])
    }

    func testFlashIsRejectedWhileAnotherEntryPointIsFlashing() {
        connection.beginFlash()
        flash()

        XCTAssertEqual(receivedEvents(), ["failed(alreadyFlashing)"])
        XCTAssertTrue(connection.isFlashing)
    }

    func testFlashHoldsTheSharedLockUntilItEnds() {
        flash()
        XCTAssertTrue(connection.isFlashing)

        device.reportState(.completed)
        XCTAssertFalse(connection.isFlashing)
    }

    func testFailedFlashReleasesTheSharedLock() {
        flash()
        device.reportError("Device disconnected")

        XCTAssertFalse(connection.isFlashing)
    }

    func testLostConnectionReleasesTheSharedLock() {
        flash()
        connection.loseConnection()

        XCTAssertFalse(connection.isFlashing)
    }

    func testRejectedFlashDoesNotTakeTheSharedLock() {
        flash(FakeHex(hexTypes: [.v2]))

        XCTAssertFalse(connection.isFlashing)
    }

    func testConnectionLossEndsTheFlash() {
        flash()
        connection.loseConnection()
        device.reportState(.completed)

        XCTAssertEqual(receivedEvents(), ["progress(0.0)", "failed(connectionLost)"])
    }

    func testAbortDuringConnectionSwitchIsSuppressed() {
        flash()
        Calliope.isConnectionSwitching = true
        device.reportState(.aborted)

        XCTAssertEqual(receivedEvents(), ["progress(0.0)"])
    }

    func testDfuErrorIsReportedOnce() {
        flash()
        device.reportError("Device disconnected")
        device.reportState(.aborted)

        XCTAssertEqual(receivedEvents(), ["progress(0.0)", "failed(dfu)"])
    }

    func testFullDfuStatesAreReportedAsPhases() {
        flash()
        device.reportState(.starting)
        device.reportState(.enablingDfuMode)
        device.reportState(.uploading)
        device.reportState(.validating)
        device.reportState(.completed)

        XCTAssertEqual(receivedEvents(), [
            "progress(0.0)",
            "phase(preparing, full)",
            "phase(rebooting, full)",
            "phase(transferring, full)",
            "phase(validating, full)",
            "completed",
        ])
    }

    func testOnlyErrorLogsAreForwarded() {
        flash()
        device.reportLog(.info, "Connecting")
        device.reportLog(.error, "Remote DFU error")

        XCTAssertEqual(receivedEvents(), ["progress(0.0)", "log(error: Remote DFU error)"])
    }

    func testUSBRejectionAfterCompletionIsStillReported() {
        let usbDevice = FakeUSBCalliope()
        connection.currentCalliope = usbDevice
        flash()
        usbDevice.reportState(.completed)
        usbDevice.reportRejection("The hex file cannot be decoded.")

        XCTAssertEqual(receivedEvents(), ["progress(nil)", "completed", "failed(transferRejected)"])
    }

    // MARK: - Private Helpers

    private func flash(_ hex: Hex = FakeHex()) {
        service.flash(hex) { [unowned self] event in
            self.events.append(event.label)
        }
    }

    // Events are delivered asynchronously on the main queue.
    private func receivedEvents() -> [String] {
        let drained = expectation(description: "main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 1)
        return events
    }
}

private extension UploadEvent {
    var label: String {
        switch self {
        case .progress(let value):
            return "progress(\(value.map { String($0) } ?? "nil"))"
        case .phase(let phase, let fullDfu):
            return "phase(\(phase), \(fullDfu ? "full" : "partial"))"
        case .log(let message, let isError):
            return "log(\(isError ? "error" : "info"): \(message))"
        case .completed:
            return "completed"
        case .cancelled:
            return "cancelled"
        case .failed(let error):
            return "failed(\(error.label))"
        }
    }
}

private extension UploadError {
    var label: String {
        switch self {
        case .notConnected: return "notConnected"
        case .alreadyFlashing: return "alreadyFlashing"
        case .incompatibleHex: return "incompatibleHex"
        case .connectionLost: return "connectionLost"
        case .dfu: return "dfu"
        case .transferRejected: return "transferRejected"
        }
    }
}
