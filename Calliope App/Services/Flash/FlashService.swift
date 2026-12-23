//
//  FlashService.swift
//  Calliope App
//
//  Copyright © 2026 calliope. All rights reserved.
//

import Combine
import Foundation
import os

struct FlashOptions {
    // Skips the partial flash, for programs the mini can only take with a full DFU.
    var forceFullDfu = false
}

final class FlashService {

    private let connection: DeviceConnectionService
    // The calliopes hold their DFU delegates weakly, so the running job has to be retained here.
    private var activeJob: FlashJob?
    private var connectionLostSubscription: AnyCancellable?

    init(connection: DeviceConnectionService) {
        self.connection = connection
        // A gone peripheral never reaches the DFU library's finished/failed callback.
        connectionLostSubscription = connection.connectionLost.sink { [weak self] in
            self?.activeJob?.connectionLost()
        }
    }

    // Every flash entry point goes through here, so only one transfer runs at a time.
    var isFlashing: Bool {
        activeJob != nil
    }

    func flash(_ hex: Hex, options: FlashOptions = FlashOptions(), events: @escaping (UploadEvent) -> Void) {
        // Interrupting a transfer can leave the Calliope without a runnable program.
        guard !isFlashing else {
            Logger.flash.notice("[FlashService] Rejected flash: another flash is still running")
            events(.failed(.alreadyFlashing))
            return
        }

        guard let target = connection.currentCalliope else {
            Logger.flash.error("No calliope connected. Canceling upload.")
            events(.failed(.notConnected))
            return
        }

        let fileHexTypes = hex.getHexTypes()
        Logger.flash.debug("[FlashService] File hex types: \(fileHexTypes, privacy: .public), compatible: \(target.compatibleHexTypes, privacy: .public)")
        guard target.compatibleHexTypes.contains(where: fileHexTypes.contains) else {
            Logger.flash.error("[FlashService] ERROR: Hex version mismatch!")
            events(.failed(.incompatibleHex))
            return
        }

        let job = FlashJob(hex: hex, target: target, options: options, connection: connection, events: events)
        job.onEnd = { [weak self, weak job] in
            if let self, self.activeJob === job {
                self.activeJob = nil
            }
        }
        activeJob = job
        job.start()
    }
}
