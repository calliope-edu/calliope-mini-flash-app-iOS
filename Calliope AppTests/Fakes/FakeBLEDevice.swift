//
//  FakeBLEDevice.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import Foundation
@testable import Calliope_App

// A Bluetooth device for the discovery that needs no CBPeripheral.
final class FakeBLEDevice: DiscoveredDevice, ConnectableBLEDevice {
    let connectablePeripheral: Peripheral

    init(peripheral: Peripheral, name: String) {
        connectablePeripheral = peripheral
        super.init(name: name)
    }

    func shouldReconnectAfterReboot() -> Bool {
        false
    }

    // The real one starts a service discovery, which would move the device on by itself.
    override func evaluateMode() {}
}
