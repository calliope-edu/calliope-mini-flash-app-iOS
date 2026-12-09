//
//  FakeBluetoothCentral.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import CoreBluetooth
@testable import Calliope_App

final class FakePeripheral: Peripheral {
    let identifier = UUID()
    var name: String?
}

// Records what the discovery asks for; tests trigger the Bluetooth events.
final class FakeBluetoothCentral: BluetoothCentral {
    weak var delegate: BluetoothCentralDelegate?
    private(set) var state: CBManagerState = .unknown
    private(set) var isScanning = false
    private(set) var scanCount = 0
    private(set) var connectRequests: [UUID] = []
    private(set) var cancelRequests: [UUID] = []

    // MARK: - Driving the fake

    func changeState(to newState: CBManagerState) {
        state = newState
        delegate?.centralDidUpdateState(newState)
    }

    func advertise(_ peripheral: FakePeripheral, as localName: String) {
        delegate?.central(didDiscover: peripheral, advertisementData: [
            CBAdvertisementDataIsConnectable: NSNumber(value: true),
            CBAdvertisementDataLocalNameKey: localName,
        ])
    }

    func completeConnection(to peripheral: FakePeripheral) {
        delegate?.central(didConnect: peripheral)
    }

    // MARK: - BluetoothCentral

    func scanForPeripherals() {
        isScanning = true
        scanCount += 1
    }

    func stopScan() {
        isScanning = false
    }

    func connect(_ peripheral: Peripheral) {
        connectRequests.append(peripheral.identifier)
    }

    func cancelPeripheralConnection(_ peripheral: Peripheral) {
        cancelRequests.append(peripheral.identifier)
    }

    func retrievePeripheral(withIdentifier identifier: UUID) -> Peripheral? {
        nil
    }
}
