//
//  SettingsStore.swift
//  Calliope App
//
//  Copyright © 2026 calliope. All rights reserved.
//

import Foundation

/// The mini the app reconnects to on the next start.
struct LastConnectedDevice: Equatable {
    let uuid: UUID
    let name: String
}

protocol SettingsStore: AnyObject {
    var restoresLastMatrix: Bool { get }
    var lastMatrix: String { get set }
    var lastConnectedDevice: LastConnectedDevice? { get set }
    var defaultProgramV3Url: String { get }
    var defaultProgramV1AndV2Url: String { get }
    var makeCodeUrl: URL? { get }
    var robertaUrl: URL? { get }
    var microPythonUrl: URL? { get }
    var newsUrl: URL? { get }
    var blocksMiniEditorUrl: URL? { get }
    var campusUrl: URL? { get }
    var arcadeUrl: URL? { get }
    var isMakeCodeEnabled: Bool { get }
    var isRobertaEnabled: Bool { get }
    var isArcadeEnabled: Bool { get }
    var isBlocksMiniEditorEnabled: Bool { get }
    var isMicroPythonEnabled: Bool { get }
    var customAppName: String { get }
    /// Nil when no valid URL is set, which hides the custom app.
    var customAppUrl: URL? { get }
}

final class UserDefaultsSettingsStore: SettingsStore {
    // Not a SettingsKey, so resetting the settings keeps the last connected mini.
    private static let lastConnectedDeviceKey = "cc.calliope.latestDeviceKey"
    private static let lastConnectedNameKey = "name"
    private static let lastConnectedUUIDKey = "uuidString"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // Must run before anything reads a setting.
    func prepareForLaunch(appVersion: String?) {
        defaults.register(defaults: Dictionary(uniqueKeysWithValues: SettingsKey.allCases.map { ($0.rawValue, SettingsDefaults.value(for: $0)) }))
        if defaults.bool(forKey: SettingsKey.resetSettings.rawValue) {
            SettingsKey.allCases.forEach { defaults.removeObject(forKey: $0.rawValue) }
        }
        defaults.set(appVersion, forKey: SettingsKey.appVersion.rawValue)
    }

    var restoresLastMatrix: Bool {
        defaults.bool(forKey: SettingsKey.restoreLastMatrix.rawValue)
    }

    var lastMatrix: String {
        get { defaults.string(forKey: SettingsKey.lastMatrix.rawValue) ?? "" }
        set { defaults.set(newValue, forKey: SettingsKey.lastMatrix.rawValue) }
    }

    var lastConnectedDevice: LastConnectedDevice? {
        get {
            guard let dict = defaults.dictionary(forKey: Self.lastConnectedDeviceKey),
                  let name = dict[Self.lastConnectedNameKey] as? String,
                  let uuidString = dict[Self.lastConnectedUUIDKey] as? String,
                  let uuid = UUID(uuidString: uuidString)
            else {
                return nil
            }
            return LastConnectedDevice(uuid: uuid, name: name)
        }
        set {
            guard let newValue else {
                defaults.removeObject(forKey: Self.lastConnectedDeviceKey)
                return
            }
            defaults.set(
                [
                    Self.lastConnectedNameKey: newValue.name,
                    Self.lastConnectedUUIDKey: newValue.uuid.uuidString,
                ],
                forKey: Self.lastConnectedDeviceKey)
        }
    }

    var defaultProgramV3Url: String {
        defaults.string(forKey: SettingsKey.defaultProgramV3Url.rawValue) ?? SettingsDefaults.defaultProgramV3Url
    }

    var defaultProgramV1AndV2Url: String {
        defaults.string(forKey: SettingsKey.defaultProgramV1AndV2Url.rawValue) ?? SettingsDefaults.defaultProgramV1AndV2Url
    }

    var makeCodeUrl: URL? {
        URL(string: defaults.string(forKey: SettingsKey.makecodeUrl.rawValue) ?? SettingsDefaults.makeCodeUrl)
    }

    var robertaUrl: URL? {
        URL(string: defaults.string(forKey: SettingsKey.robertaUrl.rawValue) ?? SettingsDefaults.robertaUrl)
    }

    var microPythonUrl: URL? {
        URL(string: defaults.string(forKey: SettingsKey.microPythonUrl.rawValue) ?? SettingsDefaults.microPythonUrl)
    }

    var newsUrl: URL? {
        URL(string: defaults.string(forKey: SettingsKey.newsURL.rawValue) ?? SettingsDefaults.newsUrl)
    }

    var blocksMiniEditorUrl: URL? {
        URL(string: defaults.string(forKey: SettingsKey.blocksMiniEditorUrl.rawValue) ?? SettingsDefaults.blocksMiniEditorUrl)
    }

    var campusUrl: URL? {
        URL(string: SettingsDefaults.campusUrl)
    }

    var arcadeUrl: URL? {
        URL(string: defaults.string(forKey: SettingsKey.arcadeUrl.rawValue) ?? SettingsDefaults.arcadeUrl)
    }

    var isMakeCodeEnabled: Bool {
        defaults.object(forKey: SettingsKey.makeCode.rawValue) as? Bool ?? SettingsDefaults.makeCodeEnabled
    }

    var isRobertaEnabled: Bool {
        defaults.object(forKey: SettingsKey.roberta.rawValue) as? Bool ?? SettingsDefaults.robertaEnabled
    }

    var isArcadeEnabled: Bool {
        defaults.object(forKey: SettingsKey.arcade.rawValue) as? Bool ?? SettingsDefaults.arcadeEnabled
    }

    var isBlocksMiniEditorEnabled: Bool {
        defaults.object(forKey: SettingsKey.blocksMiniEditor.rawValue) as? Bool ?? SettingsDefaults.blocksMiniEditorEnabled
    }

    var isMicroPythonEnabled: Bool {
        defaults.object(forKey: SettingsKey.microPython.rawValue) as? Bool ?? SettingsDefaults.microPythonEnabled
    }

    var customAppName: String {
        (defaults.string(forKey: SettingsKey.customAppName.rawValue) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var customAppUrl: URL? {
        let text = (defaults.string(forKey: SettingsKey.customAppUrl.rawValue) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            return nil
        }
        // Users often type just the domain
        let urlString = text.contains("://") ? text : "https://" + text
        guard let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host?.isEmpty == false
        else {
            return nil
        }
        return url
    }
}
