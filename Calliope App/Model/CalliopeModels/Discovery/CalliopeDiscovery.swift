//
//  CalliopeBLEDiscovery.swift
//  Book_Sources
//
//  Created by Tassilo Karge on 08.12.18.
//

import CoreBluetooth
import UIKit
import os

class CalliopeDiscovery: NSObject, CBCentralManagerDelegate {
    
    enum CalliopeDiscoveryState {
        case initialized  //no discovered calliopes, doing nothing
        case discoveryWaitingForBluetooth  //invoked discovery but waiting for the system bluetooth (might be off)
        case discovering  //running the discovery process now, but not discovered anything yet
        case discovered  //discovery list is not empty, still searching
        case discoveredAll  //discovery has finished with discovered calliopes
        case connecting  //connecting to some calliope
        case connected  //connected to some calliope
        case usbConnecting  // connecting to a usb calliope
        case usbConnected  // connected to a usb calliope
    }
    
    private static let usbCalliopeName = "USB_CALLIOPE"
    
    var updateQueue = DispatchQueue.main
    var updateBlock: () -> Void = {
    }
    var errorBlock: (Error) -> Void = { _ in
    }
    
    var bluetoothStateChangedBlock: (CBManagerState) -> Void = { _ in
    }

    var calliopeBuilder: (_ peripheral: CBPeripheral, _ name: String) -> DiscoveredBLEDevice
    
    private(set) var state: CalliopeDiscoveryState = .initialized {
        didSet {
            if state != oldValue {
                Logger.ble.debug("Calliope mini discovery state: \(String(describing: self.state), privacy: .public)")
            }
            updateQueue.async {
                self.updateBlock()
            }
        }
    }
    
    private(set) var discoveredCalliopes: [String: DiscoveredDevice] = [:] {
        didSet {
            Logger.ble.debug("discovered: \(self.discoveredCalliopes, privacy: .public)")
            redetermineState()
        }
    }
    
    private var discoveredCalliopeUUIDNameMap: [UUID: String] = [:]
    
    private(set) var connectingCalliope: DiscoveredDevice? {
        didSet {
            if let connectingCalliope = self.connectingCalliope {
                if connectingCalliope is DiscoveredBLEDevice {
                    Logger.ble.info("Connect to Bluetooth Calliope mini")
                    let connectingBLECalliope = connectingCalliope as! DiscoveredBLEDevice
                    connectedCalliope = nil
                    self.centralManager.connect(connectingBLECalliope.peripheral, options: nil)
                    //manual timeout (system timeout is too long)
                    bluetoothQueue.asyncAfter(deadline: DispatchTime.now() + .seconds(BluetoothConstants.connectTimeout)) {
                        if self.connectedCalliope == nil {
                            Logger.ble.error("disabling auto connect for \(connectingCalliope, privacy: .public)")
                            self.centralManager.cancelPeripheralConnection(connectingBLECalliope.peripheral)
                            self.updateQueue.async {
                                self.errorBlock(NSLocalizedString("Connection to Calliope mini timed out!", comment: ""))
                            }
                        }
                    }
                }
                if connectingCalliope is DiscoveredUSBDevice {
                    Logger.usb.info("Connect to USB Calliope mini")
                    let connectingUSBCalliope = connectingCalliope as! DiscoveredUSBDevice
                    connectedUSBCalliope = connectingUSBCalliope
                    connectedUSBCalliope?.usageReadyCalliope = USBCalliope(destination: connectingUSBCalliope.destination)
                    // Only a folder can be polled; a destination picked per flash has no volume URL until the flash.
                    if !connectingUSBCalliope.destination.picksPerFlash {
                        dispatchUSBCalliopePolling()
                    }
                    Logger.ble.debug("Calliope mini Discovery State now: \(String(describing: self.state), privacy: .public)")
                }
                
            }
            redetermineState()
        }
    }
    
    private(set) var connectedCalliope: DiscoveredBLEDevice? {
        didSet {
            if let uuid = connectedCalliope?.peripheral.identifier,
               let name = discoveredCalliopeUUIDNameMap[uuid]
            {
                lastConnected = (uuid, name)
            }
            oldValue?.hasDisconnected()
            connectedCalliope?.hasConnected()
            if connectedCalliope != nil {
                connectingCalliope = nil
            }
            redetermineState()
        }
    }
    
    private(set) var connectedUSBCalliope: DiscoveredUSBDevice? {
        didSet {
            oldValue?.hasDisconnected()
            connectedUSBCalliope?.hasConnected()
            connectedUSBCalliope?.state = .usageReady
            if connectedUSBCalliope != nil {
                connectingCalliope = nil
            }
            redetermineState()
        }
    }
    
    private let bluetoothQueue = DispatchQueue.global(qos: .userInitiated)
    private lazy var centralManager: CBCentralManager = {
        return CBCentralManager(delegate: nil, queue: bluetoothQueue)
    }()
    
    private var lastConnected: (UUID, String)? {
        get {
            let defaults = UserDefaults.standard
            guard let dict = defaults.dictionary(forKey: BluetoothConstants.lastConnectedKey),
                  let name = dict[BluetoothConstants.lastConnectedNameKey] as? String,
                  let uuidString = dict[BluetoothConstants.lastConnectedUUIDKey] as? String,
                  let uuid = UUID(uuidString: uuidString)
            else {
                return nil
            }
            return (uuid, name)
        }
        set {
            let defaults = UserDefaults.standard
            guard let newUUIDString = newValue?.0.uuidString,
                  let newName = newValue?.1
            else {
                defaults.removeObject(forKey: BluetoothConstants.lastConnectedKey)
                return
            }
            defaults.setValue(
                [
                    BluetoothConstants.lastConnectedNameKey: newName,
                    BluetoothConstants.lastConnectedUUIDKey: newUUIDString,
                ],
                forKey: BluetoothConstants.lastConnectedKey)
        }
    }
    
    private var retryCount = 0
    public var isInBackground = false
    weak var context: CalliopeDiscoveryContext?
    
    init(
        _ calliopeBuilder: @escaping (_ peripheral: CBPeripheral, _ name: String) -> DiscoveredBLEDevice,
        context: CalliopeDiscoveryContext? = nil
    ) {
        self.calliopeBuilder = calliopeBuilder
        self.context = context
        super.init()
        if centralManager.state == .poweredOn {
            attemptReconnect()
        }
        centralManager.delegate = self
    }
    
    private func redetermineState() {
        if connectedCalliope != nil {
            state = .connected
        } else if connectedUSBCalliope != nil {
            state = .usbConnected
        } else if connectingCalliope != nil {
            state = .connecting
        } else if centralManager.isScanning && !(context?.isUsbMode ?? false) {
            state = discoveredCalliopes.isEmpty ? .discovering : .discovered
        } else {
            state = discoveredCalliopes.isEmpty ? .initialized : .discoveredAll
        }
    }
    
    private func attemptReconnect() {
        // Make shure that we want to connect to a calliope right now. Otherwise it connects on the home screen without the ConnectionView even showing.
        guard context?.isConnectionEnabled ?? false else {
           return
        }
        Logger.ble.info("attempt reconnect")
        guard let (lastConnectedUUID, lastConnectedName) = self.lastConnected,
              let lastCalliope = centralManager.retrievePeripherals(withIdentifiers: [lastConnectedUUID]).first
        else {
            return
        }
        
        // TODO: Input values for the advertisement that make sense
        let calliope = calliopeBuilder(lastCalliope, lastConnectedName)
        
        self.discoveredCalliopes.updateValue(calliope, forKey: lastConnectedName)
        self.discoveredCalliopeUUIDNameMap.updateValue(lastConnectedName, forKey: lastCalliope.identifier)
        //auto-reconnect
        Logger.ble.info("reconnect to: \(calliope, privacy: .public)")
        delay(time: 0) {
            self.connectingCalliope = calliope
        }
    }
    
    
    /// allows another CalliopeBLEDiscovery to use lastConnected variable to reconnect to the same calliope
    public func giveUpResponsibility() {
        self.updateBlock = {
        }
        self.stopCalliopeDiscovery()
        //we disconnect manually here after switching off delegate, since we don´t want to wipe lastconnected setting
        centralManager.delegate = nil
        if let connectedCalliope = self.connectedCalliope {
            self.centralManager.cancelPeripheralConnection(connectedCalliope.peripheral)
        }
    }
    
    // MARK: discovery
    
    func startCalliopeDiscovery() {
        //start scan only if central manger already connected to bluetooth system service (=poweredOn)
        //alternatively, this is invoked after the state of the central mananger changed to poweredOn.
        if centralManager.state != .poweredOn {
            if context?.isUsbMode ?? false {
                updateQueue.async {
                    self.errorBlock(NSLocalizedString("Activate Bluetooth!", comment: ""))
                }
                state = .discoveryWaitingForBluetooth
            }
        } else if !centralManager.isScanning {
            if context?.isUsbMode ?? false, let discoveredCalliope = discoveredCalliopes[CalliopeDiscovery.usbCalliopeName] {
                discoveredCalliopes = [ CalliopeDiscovery.usbCalliopeName : discoveredCalliope ]
            } else {
                discoveredCalliopes = [:]
            }
            discoveredCalliopeUUIDNameMap = [:]
            centralManager.scanForPeripherals(withServices: nil, options: nil)
            //stop the search after some time. The user can invoke it again later.
            bluetoothQueue.asyncAfter(deadline: DispatchTime.now() + BluetoothConstants.discoveryTimeout) {
                self.stopCalliopeDiscovery()
            }
            redetermineState()
        }
    }
    
    func retryCalliopeDiscovery(_ targetCalliope: DiscoveredDevice) {
        if isInBackground || self.connectedCalliope != nil || self.retryCount >= BluetoothConstants.maxRetryCount {
            Logger.ble.info("Stopping retrying due to: isInBackground \(self.isInBackground, privacy: .public) - retrycount (current: \(self.retryCount, privacy: .public), max: \(BluetoothConstants.maxRetryCount, privacy: .public)) - connected - \(self.connectedCalliope != nil, privacy: .public)")
            retryCount = 0
            return
        }
        
        self.retryCount += 1
        Logger.ble.notice("Trying reconnection \(self.retryCount, privacy: .public)/\(BluetoothConstants.maxRetryCount, privacy: .public)")
        self.connectToCalliope(targetCalliope)
        
        bluetoothQueue.asyncAfter(deadline: DispatchTime.now() + .seconds(BluetoothConstants.retryDelay)) {
            self.retryCalliopeDiscovery(targetCalliope)
        }
    }
    
    func stopCalliopeDiscovery() {
        if centralManager.isScanning {
            self.centralManager.stopScan()
        }
        redetermineState()
    }
    
    // The central manager calls its delegate on bluetoothQueue, but the discovery state
    // is also changed from the UI. So every delegate method changes it on main only.
    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        DispatchQueue.main.async {
            if let connectable = advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber,
               connectable.boolValue == true,
               let localName = advertisementData[CBAdvertisementDataLocalNameKey],
               let lowerName = (localName as? String)?.lowercased(),
               BluetoothConstants.deviceNames.map({ lowerName.contains($0) }).contains(true),
               let friendlyName = Matrix.full2Friendly(fullName: lowerName)
            {
                //FIXME: hard-coded name for testing
                //let friendlyName = Optional("gepeg") {
                //never create a calliope twice, since this would clear its state
                if self.discoveredCalliopes[friendlyName] == nil {
                    //we found a calliope device (or one that pretends to be a calliope at least)
                    let calliope = self.calliopeBuilder(peripheral, friendlyName)
                    self.discoveredCalliopes.updateValue(calliope, forKey: friendlyName)
                    self.discoveredCalliopeUUIDNameMap.updateValue(friendlyName, forKey: peripheral.identifier)
                }
            }
        }
    }
    
    // MARK: connection
    
    func connectToCalliope(_ calliope: DiscoveredDevice) {
        //when we first connect, we stop searching further
        stopCalliopeDiscovery()
        //do not connect twice
        guard calliope != connectedCalliope else {
            return
        }
        //reset last connected, we attempt to connect to a new callipoe now
        lastConnected = nil
        connectingCalliope = calliope
    }
    
    func disconnectFromCalliope() {
        if let connectedCalliope = self.connectedCalliope {
            self.centralManager.cancelPeripheralConnection(connectedCalliope.peripheral)
        }
        if connectedUSBCalliope != nil {
            discoveredCalliopes.removeValue(forKey: CalliopeDiscovery.usbCalliopeName)
        }
        self.connectedUSBCalliope = nil
        self.connectedCalliope = nil
    }
    
    // Disconnect for reboot - keeps connectedCalliope reference for automatic reconnection
    func disconnectForReboot() {
        if let connectedCalliope = self.connectedCalliope {
            Logger.flash.info("[PartialFlash] Disconnecting for reboot - will auto-reconnect")
            self.centralManager.cancelPeripheralConnection(connectedCalliope.peripheral)
            // Don't clear connectedCalliope - let didDisconnectPeripheral handle reconnection
        }
    }
    func startUsbConnect() {
        state = .usbConnecting
    }

    func connectUsbCalliope(to destination: USBDestination) {
        if case .folder(let url) = destination, !USBCalliope.isCalliopeVolume(url) {
            context?.reportInvalidUsbLocation()
            state = .initialized
            return
        }
        Logger.usb.info("USB destination picked per flash: \(destination.picksPerFlash, privacy: .public)")

        let discoveredCalliope = DiscoveredUSBDevice(name: CalliopeDiscovery.usbCalliopeName, destination: destination)
        disconnectFromCalliope()
        discoveredCalliope.state = DiscoveredDevice.CalliopeBLEDeviceState.discovered
        self.discoveredCalliopes.updateValue(discoveredCalliope, forKey: CalliopeDiscovery.usbCalliopeName)
        connectToCalliope(discoveredCalliope)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        DispatchQueue.main.async {
            guard let name = self.discoveredCalliopeUUIDNameMap[peripheral.identifier],
                  let calliope = self.discoveredCalliopes[name]
            else {
                self.errorBlock(NSLocalizedString("Could not find connected Calliope mini in discovered Calliope minis", comment: ""))
                return
            }
            self.connectedCalliope = calliope as? DiscoveredBLEDevice
        }
    }
    
    var disconnectNotificationCallbacks = [Int: (String) -> Void]()
    
    func registerDisconnectNotification(_ callback: @escaping (String) -> Void) -> Int {
        var newId = 0;
        while(disconnectNotificationCallbacks[newId] != nil) {
            newId = newId + 1
        }
        disconnectNotificationCallbacks[newId] = callback
        return newId
    }
    
    func unregisterDisconnectNotification(id: Int) {
        disconnectNotificationCallbacks.removeValue(forKey: id)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        DispatchQueue.main.async {
            Logger.ble.notice("disconnected from \(peripheral.name ?? "unknown device", privacy: .public), with error: \(error?.localizedDescription ?? "none", privacy: .public)")
            // If Usage Ready Calliope is rebooting, automatically reconnect to the calliope
            if let connectedCalliope = self.connectedCalliope, connectedCalliope.shouldReconnectAfterReboot() {
                connectedCalliope.rebootingCalliope = connectedCalliope.usageReadyCalliope
                self.connectedCalliope = nil
                // Reconnect to Calliope after waiting for it having rebooted
                self.bluetoothQueue.asyncAfter(deadline: DispatchTime.now() + BluetoothConstants.restartDuration) {
                    self.connectToCalliope(connectedCalliope)
                }
                return
            } else if let connectedCalliope = self.connectedCalliope, !self.isInBackground {
                self.connectedCalliope = nil
                self.connectingCalliope = nil
                self.lastConnected = nil
                self.retryCalliopeDiscovery(connectedCalliope)
                return
            }
            self.connectedCalliope = nil
            self.connectingCalliope = nil
            self.lastConnected = nil

            self.disconnectNotificationCallbacks.values.forEach{$0(peripheral.identifier.uuidString)}
        }
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        DispatchQueue.main.async {
            if let error = error {
                // Bei CBError 14 (Peer removed pairing information):
                // Das passiert oft nach Verwendung einer anderen App (z.B. Blocks mit UART)
                // Lösche lastConnected, damit nicht erneut automatisch verbunden wird
                if (error as? CBError)?.errorCode == 14 {
                    Logger.ble.info("CBError 14: Clearing lastConnected to prevent auto-reconnect loop")
                    self.lastConnected = nil

                    // Entferne das Gerät aus den entdeckten Geräten
                    if let name = self.discoveredCalliopeUUIDNameMap[peripheral.identifier] {
                        self.discoveredCalliopes.removeValue(forKey: name)
                        self.discoveredCalliopeUUIDNameMap.removeValue(forKey: peripheral.identifier)
                    }
                }

                self.errorBlock(error)
            }
            self.connectingCalliope = nil
        }
    }

    // MARK: state of =the bluetooth manager

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        // Read now, the manager's state may have changed again once main runs this.
        let bluetoothState = central.state
        DispatchQueue.main.async {
            // Notify about Bluetooth state change
            self.bluetoothStateChangedBlock(bluetoothState)

            switch bluetoothState {
            case .poweredOn:
                self.startCalliopeDiscovery()
                if self.lastConnected != nil {
                    self.attemptReconnect()
                }
            case .unknown, .resetting, .unsupported, .unauthorized, .poweredOff:
                if self.state == .usbConnected || self.state == .usbConnecting {
                    return
                }
                //bluetooth is in a state where we cannot do anything
                self.connectingCalliope = nil
                self.connectedCalliope = nil
                self.discoveredCalliopes = [:]
                self.discoveredCalliopeUUIDNameMap = [:]
                self.state = .initialized
            @unknown default:
                break
            }
        }
    }

    // MARK: Delegate for keeping an eye on USB connection
    
    private let MAX_RETRIES = 3
    private let POLLING_RATE_IN_SEC: Double = 0.5
    private let DELAY: Double = 15
    
    private var backoff: Bool = false // e.g. current writes to calliope
    private var currentRetries = 0

    private func dispatchUSBCalliopePolling(_ delay: Bool = false) {
        DispatchQueue.main.asyncAfter(deadline: .now() + POLLING_RATE_IN_SEC + (backoff ? DELAY : 0)) {
            self.backoff = delay
            guard let connectedUSBCalliope = self.connectedUSBCalliope, let usbCalliope = connectedUSBCalliope.usageReadyCalliope as? USBCalliope?, let usbCalliope = usbCalliope else {
                return
            }

            if usbCalliope.isConnected() || usbCalliope.writeInProgress || self.isInBackground { // happy path
                if self.currentRetries > 0 {
                    Logger.usb.info("USB Calliope mini reachable after \(self.currentRetries, privacy: .public) retries: (\(usbCalliope.isConnected(), privacy: .public), \(usbCalliope.writeInProgress, privacy: .public), \(self.isInBackground, privacy: .public), \(self.backoff, privacy: .public))")
                    self.currentRetries = 0
                }
                self.dispatchUSBCalliopePolling(usbCalliope.writeInProgress)
                return
            }
          
            // calliope not reachable path
            Logger.usb.info("USB Calliope mini not reachable (\(usbCalliope.isConnected(), privacy: .public), \(usbCalliope.writeInProgress, privacy: .public), \(self.isInBackground, privacy: .public), \(self.backoff, privacy: .public)), \(self.currentRetries < self.MAX_RETRIES ? "retrying" : "disconnecting", privacy: .public)")
            if self.currentRetries < self.MAX_RETRIES { // retry path
                self.currentRetries += 1
                self.dispatchUSBCalliopePolling()
                return
            }
            
            // disconnect path
            self.currentRetries = 0
            self.disconnectFromCalliope()

        }
    }

}
