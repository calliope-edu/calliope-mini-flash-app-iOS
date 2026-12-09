//
//  FakeScheduler.swift
//  Calliope AppTests
//
//  Copyright © 2026 calliope. All rights reserved.
//

import Foundation
@testable import Calliope_App

// Runs scheduled blocks only when the test advances the clock.
final class FakeScheduler: Scheduler {
    private struct Item {
        let time: Double
        let order: Int
        let block: () -> Void
    }

    private(set) var now: Double = 0
    private var items: [Item] = []
    private var nextOrder = 0

    func async(_ block: @escaping () -> Void) {
        after(0, block)
    }

    func after(_ seconds: Double, _ block: @escaping () -> Void) {
        items.append(Item(time: now + seconds, order: nextOrder, block: block))
        nextOrder += 1
    }

    /// Runs everything due within `seconds` in time order, including work scheduled while running.
    func advance(by seconds: Double = 0) {
        let end = now + seconds
        while let next = items.filter({ $0.time <= end }).min(by: { ($0.time, $0.order) < ($1.time, $1.order) }) {
            items.removeAll { $0.order == next.order }
            now = next.time
            next.block()
        }
        now = end
    }
}
