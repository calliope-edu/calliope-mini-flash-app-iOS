//
//  CalliopeProxyOriginTests.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import XCTest
@testable import Calliope_App

final class CalliopeProxyOriginTests: XCTestCase {

    private let editorUrl = URL(string: "https://blocks.example.com/blocks")

    func testCampusHostsAreAllowedWithoutAnEditorUrl() {
        XCTAssertTrue(CalliopeProxyMessageHandler.isAllowedOrigin(scheme: "https", host: "campus.calliope.cc", editorUrl: nil))
        XCTAssertTrue(CalliopeProxyMessageHandler.isAllowedOrigin(scheme: "https", host: "beta.campus.calliope.cc", editorUrl: nil))
    }

    func testTheEditorUrlHostIsAllowed() {
        XCTAssertTrue(CalliopeProxyMessageHandler.isAllowedOrigin(scheme: "https", host: "Blocks.Example.com", editorUrl: editorUrl))
    }

    func testOtherHostsAreRefused() {
        XCTAssertFalse(CalliopeProxyMessageHandler.isAllowedOrigin(scheme: "https", host: "other.example.com", editorUrl: editorUrl))
        XCTAssertFalse(CalliopeProxyMessageHandler.isAllowedOrigin(scheme: "https", host: "sub.blocks.example.com", editorUrl: editorUrl))
        XCTAssertFalse(CalliopeProxyMessageHandler.isAllowedOrigin(scheme: "https", host: "blocks.example.com", editorUrl: nil))
    }

    func testOnlyHttpsIsAllowed() {
        XCTAssertFalse(CalliopeProxyMessageHandler.isAllowedOrigin(scheme: "http", host: "blocks.example.com", editorUrl: editorUrl))
        XCTAssertFalse(CalliopeProxyMessageHandler.isAllowedOrigin(scheme: "https", host: "blocks.example.com", editorUrl: URL(string: "http://blocks.example.com/blocks")))
        XCTAssertFalse(CalliopeProxyMessageHandler.isAllowedOrigin(scheme: "http", host: "campus.calliope.cc", editorUrl: nil))
    }
}
