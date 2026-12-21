//
//  UserDefaultsSettingsStoreTests.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import XCTest
@testable import Calliope_App

final class UserDefaultsSettingsStoreTests: XCTestCase {

    private var suiteName: String!
    private var defaults: UserDefaults!
    private var store: UserDefaultsSettingsStore!

    override func setUp() {
        super.setUp()
        suiteName = "UserDefaultsSettingsStoreTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        store = UserDefaultsSettingsStore(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testPreparingForLaunchRegistersTheDefaults() {
        store.prepareForLaunch(appVersion: nil)

        XCTAssertTrue(store.restoresLastMatrix)
    }

    func testPreparingForLaunchResetsTheSettingsWhenRequested() {
        store.lastMatrix = "1111100000111110000011111"
        defaults.set(false, forKey: SettingsKey.restoreLastMatrix.rawValue)
        defaults.set(true, forKey: SettingsKey.resetSettings.rawValue)

        store.prepareForLaunch(appVersion: nil)

        XCTAssertEqual(store.lastMatrix, "")
        XCTAssertTrue(store.restoresLastMatrix)
        XCTAssertFalse(defaults.bool(forKey: SettingsKey.resetSettings.rawValue))
    }

    func testPreparingForLaunchKeepsTheSettingsWithoutAResetRequest() {
        store.lastMatrix = "1111100000111110000011111"

        store.prepareForLaunch(appVersion: nil)

        XCTAssertEqual(store.lastMatrix, "1111100000111110000011111")
    }

    func testPreparingForLaunchStoresTheAppVersionForTheSettingsApp() {
        store.prepareForLaunch(appVersion: "4.2.0")

        XCTAssertEqual(defaults.string(forKey: SettingsKey.appVersion.rawValue), "4.2.0")
    }

    func testRestoresLastMatrixReflectsThePreference() {
        defaults.set(true, forKey: SettingsKey.restoreLastMatrix.rawValue)
        XCTAssertTrue(store.restoresLastMatrix)

        defaults.set(false, forKey: SettingsKey.restoreLastMatrix.rawValue)
        XCTAssertFalse(store.restoresLastMatrix)
    }

    func testLastMatrixIsEmptyWhenNothingWasStored() {
        XCTAssertEqual(store.lastMatrix, "")
    }

    func testLastMatrixIsKeptAcrossStores() {
        store.lastMatrix = "zuzaz"

        XCTAssertEqual(UserDefaultsSettingsStore(defaults: defaults).lastMatrix, "zuzaz")
    }

    func testLastConnectedDeviceIsNilWhenNothingWasStored() {
        XCTAssertNil(store.lastConnectedDevice)
    }

    func testLastConnectedDeviceIsKeptAcrossStores() {
        let device = LastConnectedDevice(uuid: UUID(), name: "zuzaz")

        store.lastConnectedDevice = device

        XCTAssertEqual(UserDefaultsSettingsStore(defaults: defaults).lastConnectedDevice, device)
    }

    func testClearingTheLastConnectedDeviceRemovesIt() {
        store.lastConnectedDevice = LastConnectedDevice(uuid: UUID(), name: "zuzaz")

        store.lastConnectedDevice = nil

        XCTAssertNil(defaults.object(forKey: "cc.calliope.latestDeviceKey"))
    }

    func testLastConnectedDeviceReadsWhatEarlierVersionsStored() {
        let uuid = UUID()
        defaults.set(["name": "zuzaz", "uuidString": uuid.uuidString], forKey: "cc.calliope.latestDeviceKey")

        XCTAssertEqual(store.lastConnectedDevice, LastConnectedDevice(uuid: uuid, name: "zuzaz"))
    }

    func testResettingTheSettingsKeepsTheLastConnectedDevice() {
        let device = LastConnectedDevice(uuid: UUID(), name: "zuzaz")
        store.lastConnectedDevice = device
        defaults.set(true, forKey: SettingsKey.resetSettings.rawValue)

        store.prepareForLaunch(appVersion: nil)

        XCTAssertEqual(store.lastConnectedDevice, device)
    }

    func testDefaultProgramUrlsReflectThePreferences() {
        defaults.set("https://example.com/v3.hex", forKey: SettingsKey.defaultProgramV3Url.rawValue)
        defaults.set("https://example.com/v1.hex", forKey: SettingsKey.defaultProgramV1AndV2Url.rawValue)

        XCTAssertEqual(store.defaultProgramV3Url, "https://example.com/v3.hex")
        XCTAssertEqual(store.defaultProgramV1AndV2Url, "https://example.com/v1.hex")
    }

    func testDefaultProgramUrlsFallBackToTheBuiltInUrls() {
        XCTAssertEqual(store.defaultProgramV3Url, SettingsDefaults.defaultProgramV3Url)
        XCTAssertEqual(store.defaultProgramV1AndV2Url, SettingsDefaults.defaultProgramV1AndV2Url)
    }

    func testEditorUrlsReflectThePreferences() {
        defaults.set("https://makecode.example.com/", forKey: SettingsKey.makecodeUrl.rawValue)
        defaults.set("https://roberta.example.com/", forKey: SettingsKey.robertaUrl.rawValue)
        defaults.set("https://python.example.com/", forKey: SettingsKey.microPythonUrl.rawValue)

        XCTAssertEqual(store.makeCodeUrl, URL(string: "https://makecode.example.com/"))
        XCTAssertEqual(store.robertaUrl, URL(string: "https://roberta.example.com/"))
        XCTAssertEqual(store.microPythonUrl, URL(string: "https://python.example.com/"))
        defaults.set("https://blocks.example.com/", forKey: SettingsKey.blocksMiniEditorUrl.rawValue)

        XCTAssertEqual(store.blocksMiniEditorUrl, URL(string: "https://blocks.example.com/"))
    }

    func testEditorUrlsFallBackToTheBuiltInUrls() {
        XCTAssertEqual(store.makeCodeUrl, URL(string: SettingsDefaults.makeCodeUrl))
        XCTAssertEqual(store.robertaUrl, URL(string: SettingsDefaults.robertaUrl))
        XCTAssertEqual(store.microPythonUrl, URL(string: SettingsDefaults.microPythonUrl))
        XCTAssertEqual(store.blocksMiniEditorUrl, URL(string: SettingsDefaults.blocksMiniEditorUrl))
        XCTAssertEqual(store.campusUrl, URL(string: SettingsDefaults.campusUrl))
    }

    func testCampusUrlIgnoresAStoredPreference() {
        defaults.set("https://campus.example.com", forKey: "campusOnUrlPreference")

        XCTAssertEqual(store.campusUrl, URL(string: SettingsDefaults.campusUrl))
    }

    func testNewsUrlReflectsThePreference() {
        defaults.set("https://example.com/news.json", forKey: SettingsKey.newsURL.rawValue)

        XCTAssertEqual(store.newsUrl, URL(string: "https://example.com/news.json"))
    }

    func testNewsUrlFallsBackToTheBuiltInUrl() {
        XCTAssertEqual(store.newsUrl, URL(string: SettingsDefaults.newsUrl))
    }

    func testEditorSwitchesReflectThePreferences() {
        defaults.set(false, forKey: SettingsKey.makeCode.rawValue)
        defaults.set(false, forKey: SettingsKey.roberta.rawValue)
        defaults.set(false, forKey: SettingsKey.arcade.rawValue)
        defaults.set(false, forKey: SettingsKey.microPython.rawValue)
        defaults.set(false, forKey: SettingsKey.blocksMiniEditor.rawValue)

        XCTAssertFalse(store.isBlocksMiniEditorEnabled)
        XCTAssertFalse(store.isMakeCodeEnabled)
        XCTAssertFalse(store.isRobertaEnabled)
        XCTAssertFalse(store.isArcadeEnabled)
        XCTAssertFalse(store.isMicroPythonEnabled)
    }

    func testEditorsAreEnabledByDefault() {
        XCTAssertTrue(store.isBlocksMiniEditorEnabled)
        XCTAssertTrue(store.isMakeCodeEnabled)
        XCTAssertTrue(store.isRobertaEnabled)
        XCTAssertTrue(store.isArcadeEnabled)
        XCTAssertTrue(store.isMicroPythonEnabled)
    }

    func testCustomAppIsUnsetByDefault() {
        store.prepareForLaunch(appVersion: nil)

        XCTAssertEqual(store.customAppName, "")
        XCTAssertNil(store.customAppUrl)
    }

    func testCustomAppReflectsThePreferences() {
        defaults.set(" Meine App ", forKey: SettingsKey.customAppName.rawValue)
        defaults.set(" https://example.com/app?mobile=true ", forKey: SettingsKey.customAppUrl.rawValue)

        XCTAssertEqual(store.customAppName, "Meine App")
        XCTAssertEqual(store.customAppUrl, URL(string: "https://example.com/app?mobile=true"))
    }

    func testCustomAppUrlWithoutSchemeUsesHttps() {
        defaults.set("example.com/app", forKey: SettingsKey.customAppUrl.rawValue)

        XCTAssertEqual(store.customAppUrl, URL(string: "https://example.com/app"))
    }

    func testCustomAppUrlKeepsHttp() {
        defaults.set("http://192.168.0.10:8080", forKey: SettingsKey.customAppUrl.rawValue)

        XCTAssertEqual(store.customAppUrl, URL(string: "http://192.168.0.10:8080"))
    }

    func testCustomAppUrlIsNilForBlankOrUnsupportedInput() {
        defaults.set("   ", forKey: SettingsKey.customAppUrl.rawValue)
        XCTAssertNil(store.customAppUrl)

        defaults.set("ftp://example.com", forKey: SettingsKey.customAppUrl.rawValue)
        XCTAssertNil(store.customAppUrl)

        defaults.set("https://", forKey: SettingsKey.customAppUrl.rawValue)
        XCTAssertNil(store.customAppUrl)
    }

    func testResettingTheSettingsClearsTheCustomApp() {
        defaults.set("Meine App", forKey: SettingsKey.customAppName.rawValue)
        defaults.set("https://example.com", forKey: SettingsKey.customAppUrl.rawValue)
        defaults.set(true, forKey: SettingsKey.resetSettings.rawValue)

        store.prepareForLaunch(appVersion: nil)

        XCTAssertEqual(store.customAppName, "")
        XCTAssertNil(store.customAppUrl)
    }
}
