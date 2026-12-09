//
//  DispatchQueueSchedulerTests.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import XCTest
@testable import Calliope_App

final class DispatchQueueSchedulerTests: XCTestCase {

    private let queueKey = DispatchSpecificKey<String>()
    private var queue: DispatchQueue!
    private var scheduler: DispatchQueueScheduler!

    override func setUp() {
        super.setUp()
        queue = DispatchQueue(label: "DispatchQueueSchedulerTests")
        queue.setSpecific(key: queueKey, value: "scheduler queue")
        scheduler = DispatchQueueScheduler(queue: queue)
    }

    func testAsyncRunsTheBlockOnItsQueue() {
        let ran = expectation(description: "block ran")

        scheduler.async {
            XCTAssertEqual(DispatchQueue.getSpecific(key: self.queueKey), "scheduler queue")
            ran.fulfill()
        }

        wait(for: [ran], timeout: 1)
    }

    func testAfterRunsTheBlockOnItsQueueOnceTheDelayHasPassed() {
        let ran = expectation(description: "block ran")
        let start = Date()

        scheduler.after(0.2) {
            XCTAssertEqual(DispatchQueue.getSpecific(key: self.queueKey), "scheduler queue")
            XCTAssertGreaterThanOrEqual(Date().timeIntervalSince(start), 0.2)
            ran.fulfill()
        }

        wait(for: [ran], timeout: 2)
    }
}
