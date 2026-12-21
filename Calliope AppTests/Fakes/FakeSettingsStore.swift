//
//  FakeSettingsStore.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import Foundation
@testable import Calliope_App

final class FakeSettingsStore: SettingsStore {
    var restoresLastMatrix = false
    var lastMatrix = ""
    var lastConnectedDevice: LastConnectedDevice?
    var defaultProgramV3Url = "https://example.com/v3.hex"
    var defaultProgramV1AndV2Url = "https://example.com/v1.hex"
    var makeCodeUrl = URL(string: "https://makecode.example.com/")
    var robertaUrl = URL(string: "https://roberta.example.com/")
    var microPythonUrl = URL(string: "https://python.example.com/")
    var newsUrl = URL(string: "https://example.com/news.json")
    var blocksMiniEditorUrl = URL(string: "https://blocks.example.com/")
    var campusUrl = URL(string: "https://campus.example.com")
    var arcadeUrl = URL(string: "https://arcade.example.com")
    var isMakeCodeEnabled = true
    var isRobertaEnabled = true
    var isArcadeEnabled = true
    var isBlocksMiniEditorEnabled = true
    var isMicroPythonEnabled = true
    var customAppName = ""
    var customAppUrl: URL?
}
