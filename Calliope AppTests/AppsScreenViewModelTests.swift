//
//  AppsScreenViewModelTests.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import Combine
import UIKit
import XCTest
@testable import Calliope_App

final class AppsScreenViewModelTests: XCTestCase {

    private var settings: FakeSettingsStore!
    private var notificationCenter: NotificationCenter!

    override func setUp() {
        super.setUp()
        settings = FakeSettingsStore()
        notificationCenter = NotificationCenter()
    }

    // MARK: - Tests

    func testWithoutCustomAppOnlyTheBuiltInAppsAreShown() {
        let viewModel = makeViewModel()

        XCTAssertEqual(viewModel.tileData.rightItems.count, 4)
        XCTAssertFalse(viewModel.tileData.rightItems.contains { $0.tileItem.isCompact })
    }

    func testCustomAppIsShownLast() {
        settings.customAppName = "Meine App"
        settings.customAppUrl = URL(string: "https://example.com/app")

        let viewModel = makeViewModel()

        let last = viewModel.tileData.rightItems.last
        XCTAssertEqual(viewModel.tileData.rightItems.count, 5)
        XCTAssertEqual(last?.tileItem.title, "Meine App")
        XCTAssertEqual(last?.destination, .webApp(url: "https://example.com/app"))
        XCTAssertEqual(last?.tileItem.isCompact, true)
    }

    func testCustomAppWithoutNameUsesTheFallbackName() {
        settings.customAppUrl = URL(string: "https://example.com/app")

        let viewModel = makeViewModel()

        XCTAssertEqual(viewModel.tileData.rightItems.last?.tileItem.title, NSLocalizedString("CUSTOM APP", comment: ""))
    }

    func testCustomAppNameWithoutUrlIsNotShown() {
        settings.customAppName = "Meine App"

        let viewModel = makeViewModel()

        XCTAssertEqual(viewModel.tileData.rightItems.count, 4)
    }

    func testChangedSettingsAddTheCustomApp() {
        let viewModel = makeViewModel()
        let updated = expectation(description: "apps updated")
        let observer = viewModel.tileData.$rightItems.dropFirst().sink { apps in
            XCTAssertEqual(apps.last?.tileItem.title, "Meine App")
            updated.fulfill()
        }

        settings.customAppName = "Meine App"
        settings.customAppUrl = URL(string: "https://example.com/app")
        notificationCenter.post(name: UserDefaults.didChangeNotification, object: nil)

        wait(for: [updated], timeout: 1)
        observer.cancel()
    }

    func testReturningToTheAppRemovesAClearedCustomApp() {
        settings.customAppUrl = URL(string: "https://example.com/app")
        let viewModel = makeViewModel()
        let updated = expectation(description: "apps updated")
        let observer = viewModel.tileData.$rightItems.dropFirst().sink { apps in
            XCTAssertEqual(apps.count, 4)
            updated.fulfill()
        }

        settings.customAppUrl = nil
        notificationCenter.post(name: UIApplication.willEnterForegroundNotification, object: nil)

        wait(for: [updated], timeout: 1)
        observer.cancel()
    }

    func testUnrelatedSettingsChangesKeepTheTiles() {
        settings.customAppUrl = URL(string: "https://example.com/app")
        let viewModel = makeViewModel()
        let ids = viewModel.tileData.rightItems.map(\.id)

        notificationCenter.post(name: UserDefaults.didChangeNotification, object: nil)
        let processed = expectation(description: "notification processed")
        DispatchQueue.main.async { processed.fulfill() }
        wait(for: [processed], timeout: 1)

        XCTAssertEqual(viewModel.tileData.rightItems.map(\.id), ids)
    }

    // MARK: - Helpers

    private func makeViewModel() -> AppsScreenViewModel {
        AppsScreenViewModel(settings: settings, notificationCenter: notificationCenter)
    }
}
