//
//  CalliopeConnectionService.swift
//  Calliope App
//
//  Copyright © 2026 calliope. All rights reserved.
//

import Combine
import CoreBluetooth
import UIKit
import os

final class CalliopeConnectionService: ConnectionControl, CalliopeDiscoveryContext {

    private let makeDiscovery: DeviceDiscovery.Factory
    private let usbPolicy: USBTransferPolicy
    private let usbDestinationPicker: USBDestinationPicker
    private let settings: SettingsStore
    private let stateSubject = CurrentValueSubject<DeviceConnectionState, Never>(.idle)
    private let matrixSubject = CurrentValueSubject<[[Bool]], Never>(Array(repeating: Array(repeating: false, count: 5), count: 5))
    private let usbModeSubject = CurrentValueSubject<Bool, Never>(false)
    private let eventSubject = PassthroughSubject<DeviceConnectionEvent, Never>()
    private let connectionLostSubject = PassthroughSubject<Void, Never>()
    private let deviceDisconnectedSubject = PassthroughSubject<String, Never>()

    private let restoreLastMatrixEnabled: Bool
    private var isStarted = false
    private var isInDfuMode = false
    private(set) var isFlashing = false
    private var hasEverConnected = false

    private var connector: DeviceDiscovery {
        didSet {
            changedConnector(oldValue)
        }
    }

    init(
        usbPolicy: USBTransferPolicy,
        usbDestinationPicker: USBDestinationPicker,
        settings: SettingsStore,
        makeDiscovery: @escaping DeviceDiscovery.Factory = { CalliopeDiscovery($0, context: $1, settings: $2) }
    ) {
        self.usbPolicy = usbPolicy
        self.usbDestinationPicker = usbDestinationPicker
        self.settings = settings
        restoreLastMatrixEnabled = settings.restoresLastMatrix
        self.makeDiscovery = makeDiscovery
        connector = makeDiscovery(Self.buildBLEDevice, nil, settings)
        connector.context = self
        forwardDisconnects(of: connector)
    }

    // MARK: - State

    var state: DeviceConnectionState {
        stateSubject.value
    }

    var stateChanges: AnyPublisher<DeviceConnectionState, Never> {
        stateSubject.eraseToAnyPublisher()
    }

    var matrix: [[Bool]] {
        matrixSubject.value
    }

    var matrixChanges: AnyPublisher<[[Bool]], Never> {
        matrixSubject.eraseToAnyPublisher()
    }

    var isUsbMode: Bool {
        usbModeSubject.value
    }

    var usbModeChanges: AnyPublisher<Bool, Never> {
        usbModeSubject.eraseToAnyPublisher()
    }

    var events: AnyPublisher<DeviceConnectionEvent, Never> {
        eventSubject.eraseToAnyPublisher()
    }

    var currentCalliope: Calliope? {
        isUsbMode ? connector.connectedUSBDevice?.usageReadyCalliope : connector.connectedBLEDevice?.usageReadyCalliope
    }

    var bleCalliope: Calliope? {
        connector.connectedBLEDevice?.usageReadyCalliope
    }

    var isUsbConnected: Bool {
        isUsbMode && connector.discoveredCalliopes[Self.usbDeviceName] != nil
    }

    // TODO: Find a better measure of whether bluetooth is enabled
    var isBluetoothAvailable: Bool {
        connector.state != .initialized
    }

    var deviceDisconnected: AnyPublisher<String, Never> {
        deviceDisconnectedSubject.eraseToAnyPublisher()
    }

    var connectionLost: AnyPublisher<Void, Never> {
        connectionLostSubject.eraseToAnyPublisher()
    }

    var isConnectionEnabled: Bool {
        isStarted
    }

    var matrixString: String {
        matrix.flatMap { $0 }.map { $0 ? "1" : "0" }.joined()
    }

    private var selectedDevice: DiscoveredDevice? {
        if isUsbMode {
            return connector.discoveredCalliopes[Self.usbDeviceName]
        } else {
            return connector.discoveredCalliopes[Matrix.matrix2friendly(matrix) ?? ""]
        }
    }

    // MARK: - Lifecycle

    func start() {
        guard !isStarted else {
            return
        }
        isStarted = true
        connector = makeDiscovery(Self.buildBLEDevice, self, settings)
    }

    func enterForeground() {
        connector.isInBackground = false
        connector.startCalliopeDiscovery()
    }

    func enterBackground() {
        connector.isInBackground = true
        connector.stopCalliopeDiscovery()
    }

    func suspendBluetooth() {
        connector.updateBlock = {}
        connector.isInBackground = true
        connector.stopCalliopeDiscovery()
        connector.disconnectFromCalliope()
    }

    func resumeBluetooth() {
        connector.updateBlock = updateDiscoveryState
        connector.isInBackground = false
        connect()
    }

    // MARK: - Selecting a device

    func select(matrix: [[Bool]]) {
        matrixSubject.send(matrix)
        // A changed selection always drops the current device.
        connector.disconnectFromCalliope()
        connector.startCalliopeDiscovery()
        updateDiscoveryState()
    }

    func setMatrixString(pattern: String) {
        guard pattern.count == 25 else {
            return
        }
        let cells = pattern.map { $0 == "1" }
        select(matrix: (0..<5).map { row in Array(cells[(row * 5)..<(row * 5 + 5)]) })
    }

    func setUsbMode(_ enabled: Bool) {
        usbModeSubject.send(enabled)
        connector.disconnectFromCalliope()
    }

    func connect() {
        if connector.state == .initialized && !isUsbMode
            || selectedDevice == nil && connector.state == .discoveredAll
        {
            connector.startCalliopeDiscovery()
        } else if let calliope = selectedDevice {
            if isUsbMode && connector.state == .usbConnected && calliope.state == .usageReady {
                return  // fine for USB, as no reconnect after transfer like BLE
            } else if calliope.state == .discovered {
                calliope.updateBlock = updateDiscoveryState
                calliope.errorBlock = error
                Logger.ble.info("Connecting to \(calliope, privacy: .public)")
                connector.connectToCalliope(calliope)
            } else if calliope.state == .connected {
                calliope.evaluateMode()
            } else {
                Logger.ble.debug("Connect should not be possible in this state (\(String(describing: self.connector.state), privacy: .public), \(String(describing: self.selectedDevice?.state), privacy: .public))")
            }
        } else {
            Logger.ble.debug("Connect should not be possible in this state (\(String(describing: self.connector.state), privacy: .public), \(String(describing: self.selectedDevice?.state), privacy: .public))")
        }
    }

    func reconnect(preferredName: String?) {
        guard connector.state != .connecting,
            let target = reconnectTarget(preferredName: preferredName),
            target.state == .discovered
        else {
            return
        }
        connector.connectToCalliope(target)
    }

    // MARK: - USB

    func startUsbConnect() {
        connector.startUsbConnect()
    }

    func connectExportPickerUsb() {
        connector.connectUsbCalliope(to: .pickPerFlash(usbDestinationPicker))
    }

    func useUsbFolder(_ url: URL) {
        Logger.usb.info("Start connection to USB Device")
        connector.connectUsbCalliope(to: .folder(url))
    }

    func reportInvalidUsbLocation() {
        eventSubject.send(.invalidUsbLocation)
    }

    // MARK: - Flashing

    func setDfuMode(_ enabled: Bool) {
        isInDfuMode = enabled
    }

    func disconnectForReboot() {
        connector.disconnectForReboot()
    }

    func beginFlash() {
        isFlashing = true
    }

    func endFlash() {
        isFlashing = false
    }

    // MARK: - Private Helpers

    private static let usbDeviceName = "USB_CALLIOPE"

    // The real central only hands out CBPeripherals.
    private static func buildBLEDevice(peripheral: Peripheral, name: String) -> DiscoveredBLEDevice {
        DiscoveredBLEDevice(peripheral: peripheral as! CBPeripheral, name: name)
    }

    private func changedConnector(_ oldValue: DeviceDiscovery) {
        oldValue.giveUpResponsibility()
        connector.updateBlock = updateDiscoveryState
        connector.errorBlock = error
        connector.bluetoothStateChangedBlock = { [weak self] state in
            self?.eventSubject.send(.bluetoothStateChanged(state))
        }
        forwardDisconnects(of: connector)
        restoreLastMatrix()
    }

    private func forwardDisconnects(of connector: DeviceDiscovery) {
        _ = connector.registerDisconnectNotification { [weak self] uuid in
            self?.deviceDisconnectedSubject.send(uuid)
        }
    }

    private func restoreLastMatrix() {
        // An all-off pattern (saved after a USB connect) would re-trigger this endlessly via select(matrix:).
        let pattern = settings.lastMatrix
        guard restoreLastMatrixEnabled, !matrix.joined().contains(true), pattern.contains("1") else {
            return
        }
        setMatrixString(pattern: pattern)
    }

    // The preferred mini if visible, else the single visible BLE mini if unambiguous.
    private func reconnectTarget(preferredName: String?) -> DiscoveredDevice? {
        if let preferredName, let device = connector.discoveredCalliopes[preferredName] {
            return device
        }
        let bleDevices = connector.discoveredCalliopes.values.filter { !($0 is DiscoveredUSBDevice) }
        return bleDevices.count == 1 ? bleDevices.first : nil
    }

    private func updateDiscoveryState() {
        switch connector.state {
        case .initialized:
            stateSubject.send(.idle)
            restoreLastMatrix()
        case .discoveryWaitingForBluetooth:
            stateSubject.send(.waitingForBluetooth)
        case .discovering, .discovered:
            if let calliope = selectedDevice {
                evaluateCalliopeState(calliope)
                if case .readyToConnect = state {
                    connect()
                } else if calliope is DiscoveredUSBDevice {
                    connect()
                }
            } else {
                stateSubject.send(.searching)
            }
        case .discoveredAll:
            if let calliope = selectedDevice, calliope is DiscoveredUSBDevice {
                connect()
            } else if let calliope = selectedDevice {
                evaluateCalliopeState(calliope)
            } else {
                stateSubject.send(.notFound)
            }
        case .connecting:
            stateSubject.send(isInDfuMode ? .transmitting : .connecting)
        case .connected:
            if let connectedCalliope = connector.connectedBLEDevice, selectedDevice != connectedCalliope {
                // Auto-reconnect, where we do not have the matching matrix yet.
                select(matrix: Matrix.friendly2Matrix(connectedCalliope.name))
                connectedCalliope.updateBlock = updateDiscoveryState
            }
            if let calliope = selectedDevice {
                evaluateCalliopeState(calliope)
            } else {
                connector.disconnectFromCalliope()
            }
        case .usbConnecting:
            stateSubject.send(.usbConnecting)
        case .usbConnected:
            if let connectedCalliope = connector.connectedUSBDevice, selectedDevice != connectedCalliope {
                connectedCalliope.updateBlock = updateDiscoveryState
            }
            evaluateCalliopeState(selectedDevice!)
        }
    }

    private func evaluateCalliopeState(_ calliope: DiscoveredDevice) {
        guard !isInDfuMode else {
            return
        }
        switch calliope.state {
        case .discovered:
            stateSubject.send(.readyToConnect(rebooting: calliope.usageReadyCalliope?.rebootingIntoDFUMode ?? false))
        case .connected, .evaluateMode:
            stateSubject.send(.preparing)
        case .usageReady:
            Logger.ble.debug("last pattern:\r\(self.matrixString, privacy: .public)")
            settings.lastMatrix = matrixString
            hasEverConnected = true
            stateSubject.send(.ready)
        case .wrongMode:
            stateSubject.send(.wrongProgram)
        }
    }

    private func error(_ error: Error) {
        if (error as? CBError)?.errorCode == CBError.peerRemovedPairingInformation.rawValue {
            // Happens after another app (e.g. Blocks with UART) paired with the mini.
            DispatchQueue.main.async {
                self.eventSubject.send(.pairingRemoved)
                // A gone peripheral never reaches the DFU library's finished/failed callback.
                self.connectionLostSubject.send()
            }
        } else if error.localizedDescription == NSLocalizedString("Connection to calliope timed out!", comment: "") {
            Logger.ble.debug("Ignoring connection timeout\(self.hasEverConnected ? "" : " - never connected before", privacy: .public)")
        } else if error.localizedDescription.contains("Calliope mini") && !hasEverConnected {
            Logger.ble.debug("Ignoring error - never connected before: \(error.localizedDescription, privacy: .public)")
        } else {
            Logger.ble.debug("Error suppressed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
