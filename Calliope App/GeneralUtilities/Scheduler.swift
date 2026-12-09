//
//  Scheduler.swift
//  Calliope App
//
//  Copyright © 2026 calliope. All rights reserved.
//

import Foundation

/// Runs work later, so tests can control time instead of waiting for real delays.
protocol Scheduler {
    func async(_ block: @escaping () -> Void)
    func after(_ seconds: Double, _ block: @escaping () -> Void)
}

struct DispatchQueueScheduler: Scheduler {
    let queue: DispatchQueue

    func async(_ block: @escaping () -> Void) {
        queue.async(execute: block)
    }

    func after(_ seconds: Double, _ block: @escaping () -> Void) {
        queue.asyncAfter(deadline: .now() + seconds, execute: block)
    }
}
