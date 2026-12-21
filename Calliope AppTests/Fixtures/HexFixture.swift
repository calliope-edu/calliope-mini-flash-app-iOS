//
//  HexFixture.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import Foundation

// Real hex files exported from the editors, bundled with the tests
enum HexFixture: String {
    case makeCodeV12 = "makecode_v12"
    case makeCodeV3 = "makecode_v3"
    case arcade
    case microPython = "micropython"
    case nepoV12 = "nepo_v12"
    case nepoV3 = "nepo_v3"

    var url: URL {
        guard let url = Bundle(for: BundleToken.self).url(forResource: rawValue, withExtension: "hex") else {
            fatalError("Missing test fixture \(rawValue).hex")
        }
        return url
    }
}

private final class BundleToken {}
