//
//  StringExtensionTests.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import XCTest
@testable import Calliope_App

final class StringExtensionTests: XCTestCase {

    func testIntSubscriptOnEmptyStringReturnsNil() {
        let empty = ""

        XCTAssertNil(empty[0])
    }
}
