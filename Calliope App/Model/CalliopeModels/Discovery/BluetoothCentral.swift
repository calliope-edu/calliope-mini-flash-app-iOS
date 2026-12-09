//
//  BluetoothCentral.swift
//  Calliope App
//
//  Copyright © 2026 calliope. All rights reserved.
//

import CoreBluetooth

/// The part of a peripheral the discovery needs, so tests can use peripherals without Bluetooth.
protocol Peripheral: AnyObject {
    var identifier: UUID { get }
    var name: String? { get }
}

extension CBPeripheral: Peripheral {}

protocol BluetoothCentralDelegate: AnyObject {
    func centralDidUpdateState(_ state: CBManagerState)
    func central(didDiscover peripheral: Peripheral, advertisementData: [String: Any])
    func central(didConnect peripheral: Peripheral)
    func central(didDisconnect peripheral: Peripheral, error: Error?)
    func central(didFailToConnect peripheral: Peripheral, error: Error?)
}

/// The part of `CBCentralManager` the discovery uses, so tests can replace it.
protocol BluetoothCentral: AnyObject {
    var delegate: BluetoothCentralDelegate? { get set }
    var state: CBManagerState { get }
    var isScanning: Bool { get }
    func scanForPeripherals()
    func stopScan()
    func connect(_ peripheral: Peripheral)
    func cancelPeripheralConnection(_ peripheral: Peripheral)
    func retrievePeripheral(withIdentifier identifier: UUID) -> Peripheral?
}

final class CoreBluetoothCentral: NSObject, BluetoothCentral, CBCentralManagerDelegate {

    private let manager: CBCentralManager

    // The manager only gets a delegate while this has one, like when the discovery was its delegate.
    weak var delegate: BluetoothCentralDelegate? {
        didSet {
            manager.delegate = delegate == nil ? nil : self
        }
    }

    init(queue: DispatchQueue) {
        manager = CBCentralManager(delegate: nil, queue: queue)
        super.init()
    }

    var state: CBManagerState {
        manager.state
    }

    var isScanning: Bool {
        manager.isScanning
    }

    func scanForPeripherals() {
        manager.scanForPeripherals(withServices: nil, options: nil)
    }

    func stopScan() {
        manager.stopScan()
    }

    // Every peripheral the discovery gets comes from this central, so it is a CBPeripheral.
    func connect(_ peripheral: Peripheral) {
        manager.connect(peripheral as! CBPeripheral, options: nil)
    }

    func cancelPeripheralConnection(_ peripheral: Peripheral) {
        manager.cancelPeripheralConnection(peripheral as! CBPeripheral)
    }

    func retrievePeripheral(withIdentifier identifier: UUID) -> Peripheral? {
        manager.retrievePeripherals(withIdentifiers: [identifier]).first
    }

    // MARK: CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        delegate?.centralDidUpdateState(central.state)
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        delegate?.central(didDiscover: peripheral, advertisementData: advertisementData)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        delegate?.central(didConnect: peripheral)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        delegate?.central(didDisconnect: peripheral, error: error)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        delegate?.central(didFailToConnect: peripheral, error: error)
    }
}
