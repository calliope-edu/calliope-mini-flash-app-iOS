//
//  HardwareFlashTests.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import Combine
import XCTest
@testable import Calliope_App

/// Flashes a real Calliope over Bluetooth. The Mac it is plugged into (tools/hardware-fixture/server.py)
/// resets it to a known program and reads its serial output to check which program runs afterwards.
///
/// Skipped unless CALLIOPE_FIXTURE_URL and CALLIOPE_NAME (e.g. "zuvat") are set.
/// xcodebuild passes them on when prefixed with TEST_RUNNER_.
@MainActor
final class HardwareFlashTests: XCTestCase {

    private var fixture: HardwareFixture!
    private var calliopeName: String!
    private var connection: CalliopeConnectionService!
    private var flashService: FlashService!
    private var subscriptions: Set<AnyCancellable> = []

    override func setUpWithError() throws {
        try super.setUpWithError()
        let environment = ProcessInfo.processInfo.environment
        guard let fixtureURL = environment["CALLIOPE_FIXTURE_URL"].flatMap(URL.init(string:)),
              let name = environment["CALLIOPE_NAME"]
        else {
            throw XCTSkip("Hardware test: set CALLIOPE_FIXTURE_URL and CALLIOPE_NAME to run it")
        }
        fixture = HardwareFixture(baseURL: fixtureURL)
        calliopeName = name.lowercased()
        connection = CalliopeConnectionService(
            usbPolicy: USBTransferPolicy(isSharedIPad: false, systemMajorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion),
            usbDestinationPicker: FakeUSBDestinationPicker(),
            // No remembered mini, so the connection only goes to the one this test selects.
            settings: FakeSettingsStore()
        )
        flashService = FlashService(connection: connection)
    }

    override func tearDown() {
        connection?.suspendBluetooth()
        subscriptions = []
        super.tearDown()
    }

    /// Full DFU needs a paired connection in pairing mode. Pair the Calliope with the iPad once by hand;
    /// the pairing survives the pyocd reset, and the fixture restarts the Calliope in pairing mode.
    /// The fixture files are V3, so they require a Calliope V3.
    func testFlashedProgramRunsAfterFullDfu() async throws {
        try await fixture.flash("HardwareBuildA")
        try await fixture.waitForSerial("BUILD=A")

        try await fixture.enterPairingMode()
        connection.start()
        connection.select(matrix: Matrix.friendly2Matrix(calliopeName))
        try await waitUntilReady(timeout: 60)

        let calliope = try XCTUnwrap(connection.currentCalliope as? FlashableBLECalliope, "No Bluetooth Calliope connected")
        calliope.forceFullDfuForNextUpload = true
        try await flash(bundledHex("HardwareBuildB"), timeout: 300)
        try await fixture.waitForSerial("BUILD=B", timeout: 60)
    }

    // MARK: - Helpers

    private func waitUntilReady(timeout: TimeInterval) async throws {
        let ready = expectation(description: "connected to \(calliopeName!)")
        var states: [DeviceConnectionState] = []
        connection.stateChanges
            .sink { state in
                states.append(state)
                if state == .ready {
                    ready.fulfill()
                }
            }
            .store(in: &subscriptions)
        await fulfillment(of: [ready], timeout: timeout)
        subscriptions = []
        guard states.contains(.ready) else {
            throw HardwareTestError("Not connected to \(calliopeName!), states: \(states)")
        }
    }

    private func flash(_ hex: Hex, timeout: TimeInterval) async throws {
        let finished = expectation(description: "flash finished")
        var outcome: UploadEvent?
        flashService.flash(hex) { event in
            if case .progress = event {
                return
            }
            // USB can report .failed after .completed; only the first outcome counts.
            guard outcome == nil else {
                return
            }
            outcome = event
            finished.fulfill()
        }
        await fulfillment(of: [finished], timeout: timeout)
        guard case .completed = outcome else {
            throw HardwareTestError("Flash did not complete: \(String(describing: outcome))")
        }
    }

    private func bundledHex(_ name: String) throws -> HexFile {
        let url = try XCTUnwrap(
            Bundle(for: Self.self).url(forResource: name, withExtension: "hex"),
            "\(name).hex is missing from the test bundle"
        )
        return HexFile(url: url, name: name, date: Date())
    }
}

/// Client for tools/hardware-fixture/server.py.
private struct HardwareFixture {
    let baseURL: URL

    func flash(_ hex: String) async throws {
        try await request("flash", method: "POST", query: ["hex": hex], timeout: 120)
    }

    func enterPairingMode() async throws {
        try await request("pairing-mode", method: "POST", query: [:], timeout: 60)
    }

    func waitForSerial(_ pattern: String, timeout: TimeInterval = 30) async throws {
        // The server holds the request until the pattern shows up, so the request needs a longer timeout.
        try await request("serial/wait", query: ["pattern": pattern, "timeout": "\(Int(timeout))"], timeout: timeout + 10)
    }

    private func request(_ path: String, method: String = "GET", query: [String: String], timeout: TimeInterval) async throws {
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        var request = URLRequest(url: components.url!, timeoutInterval: timeout)
        request.httpMethod = method
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            throw HardwareTestError("\(method) /\(path) returned \(status): \(String(decoding: data, as: UTF8.self))")
        }
    }
}

private struct HardwareTestError: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}
