//
//  AppDependencies.swift
//  Calliope App
//
//  Copyright © 2026 calliope. All rights reserved.
//

import UIKit
import os

final class AppDependencies {
    let usbPolicy: USBTransferPolicy
    let usbDestinationPicker: USBDestinationPickerViewModel
    let connection: DeviceConnectionService
    let connectionPanel: MatrixConnectionViewModel
    let flashService: FlashService
    let documentStorage: DocumentStorage
    let settings: SettingsStore
    let newsService: NewsService

    init() {
        usbPolicy = USBTransferPolicy(
            isSharedIPad: UIDevice.current.isSharedIPad,
            systemMajorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        )
        Logger.usb.info("USB transfer: Shared iPad \(self.usbPolicy.isSharedIPad, privacy: .public), destination picked per flash \(self.usbPolicy.picksDestinationPerFlash, privacy: .public)")
        let settingsStore = UserDefaultsSettingsStore()
        settingsStore.prepareForLaunch(appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String)
        settings = settingsStore
        usbDestinationPicker = USBDestinationPickerViewModel()
        let service = CalliopeConnectionService(usbPolicy: usbPolicy, usbDestinationPicker: usbDestinationPicker, settings: settings)
        connection = service
        connectionPanel = MatrixConnectionViewModel(connection: service, usbPolicy: usbPolicy)
        flashService = FlashService(connection: connection)
        documentStorage = FileDocumentStorage()
        newsService = RemoteNewsService(settings: settings)
        // Hosted tests run inside the app; its auto-reconnect would compete with hardware tests for the mini.
        if !Self.isHostingTests {
            connection.start()
        }
    }

    private static var isHostingTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
}
