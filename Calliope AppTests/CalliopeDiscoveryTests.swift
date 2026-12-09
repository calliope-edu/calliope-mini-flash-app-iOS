//
//  CalliopeDiscoveryTests.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import XCTest
@testable import Calliope_App

final class CalliopeDiscoveryTests: XCTestCase {

    private let miniName = Matrix.heights2friendly([1, 2, 3, 4, 5])!
    private var central: FakeBluetoothCentral!
    private var scheduler: FakeScheduler!
    private var settings: FakeSettingsStore!
    private var discovery: CalliopeDiscovery!

    override func setUp() {
        super.setUp()
        central = FakeBluetoothCentral()
        scheduler = FakeScheduler()
        settings = FakeSettingsStore()
        discovery = CalliopeDiscovery(
            { peripheral, name in FakeBLEDevice(peripheral: peripheral, name: name) },
            settings: settings,
            centralManager: central,
            mainScheduler: scheduler,
            bluetoothScheduler: scheduler)
    }

    func testConnectingToAnAdvertisedMiniConnectsIt() throws {
        let peripheral = FakePeripheral()
        central.changeState(to: .poweredOn)
        scheduler.advance()
        central.advertise(peripheral, as: "Calliope mini [\(miniName)]")
        scheduler.advance()
        let device = try XCTUnwrap(discovery.discoveredCalliopes[miniName])

        discovery.connectToCalliope(device)
        central.completeConnection(to: peripheral)
        scheduler.advance()

        XCTAssertEqual(central.connectRequests, [peripheral.identifier])
        XCTAssertEqual(discovery.state, .connected)
        XCTAssertTrue(discovery.connectedBLEDevice === device)
        XCTAssertEqual(device.state, .connected)
        XCTAssertEqual(settings.lastConnectedDevice, LastConnectedDevice(uuid: peripheral.identifier, name: miniName))
    }
}
