//
//  FlashJob.swift
//  Calliope App
//
//  Copyright © 2026 calliope. All rights reserved.
//

import UIKit
import NordicDFU
import os

final class FlashJob {

    var onEnd: (() -> Void)?

    private let hex: Hex
    private let target: Calliope
    private let options: FlashOptions
    private let connection: DeviceConnectionService
    private let events: (UploadEvent) -> Void
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var isEnded = false

    init(hex: Hex, target: Calliope, options: FlashOptions, connection: DeviceConnectionService, events: @escaping (UploadEvent) -> Void) {
        self.hex = hex
        self.target = target
        self.options = options
        self.connection = connection
        self.events = events
    }

    // MARK: - Public API

    func start() {
        // Must happen before beginBackgroundTask, the screen has to stay on while flashing.
        UIApplication.shared.isIdleTimerDisabled = true
        Logger.flash.debug("🔋 Idle timer disabled - screen will stay on during flashing")

        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "flashing") {
            Logger.flash.error("⚠️ Background task expiring - the app must stay in the foreground while flashing")
        }

        // A device still running the Blocks/Campus runtime needs a full DFU, and only a live GATT probe can tell.
        if let flashable = target as? FlashableBLECalliope {
            flashable.probeBlocksRuntime { [weak self] isBlocksRuntime in
                self?.startUpload(isBlocksRuntime: isBlocksRuntime)
            }
        } else {
            startUpload(isBlocksRuntime: false)
        }
    }

    func connectionLost() {
        fail(.connectionLost)
    }

    // MARK: - Private Helpers

    private func startUpload(isBlocksRuntime: Bool) {
        guard !isEnded else { return }
        connection.setDfuMode(true)
        if let flashable = target as? FlashableBLECalliope {
            let fullDfu = options.forceFullDfu || isBlocksRuntime
            if fullDfu {
                flashable.forceFullDfuForNextUpload = true
            }
            if isBlocksRuntime && !options.forceFullDfu {
                Logger.flash.info("[BlocksRuntime] Blocks runtime detected - forcing full DFU instead of partial flash")
                emit(.log(NSLocalizedString("Blocks runtime detected — using full flash instead of partial flash", comment: "Proxy bridge: blocks runtime forces full DFU"), isError: false))
            }
            emit(.phase(.preparing, fullDfu: fullDfu))
        }
        emit(.progress(target is USBCalliope ? nil : 0))

        if let usb = target as? USBCalliope {
            // Must not capture self: the target would otherwise retain this job.
            usb.onTransferRejected = { [events] reason in
                DispatchQueue.main.async {
                    events(.failed(.transferRejected(reason)))
                }
            }
        }

        if let flashable = target as? FlashableBLECalliope {
            // Must not capture self: the target would otherwise retain this job.
            flashable.requestDisconnectCallback = { [connection] in
                Logger.flash.info("[PartialFlash] Disconnect requested - triggering immediate disconnect")
                connection.disconnectForReboot()
            }
        }

        do {
            try target.upload(file: hex, progressReceiver: self, statusDelegate: self, logReceiver: self)
        } catch {
            fail(.dfu(error.localizedDescription))
        }
    }

    private func complete() {
        guard !isEnded else { return }
        end()
        emit(.completed)
    }

    private func fail(_ error: UploadError) {
        guard !isEnded else { return }
        Logger.flash.error("Upload failed: \(String(describing: error), privacy: .public)")
        end()
        emit(.failed(error))
    }

    private func end() {
        isEnded = true
        UIApplication.shared.isIdleTimerDisabled = false
        if backgroundTask != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTask)
            backgroundTask = .invalid
        }
        connection.setDfuMode(false)
        onEnd?()
    }

    private func emitPhase(_ phase: FlashPhase) {
        guard !isEnded else { return }
        emit(.phase(phase, fullDfu: true))
    }

    private func emit(_ event: UploadEvent) {
        DispatchQueue.main.async { [events] in
            events(event)
        }
    }
}

// MARK: - DFU Callbacks

extension FlashJob: DFUProgressDelegate, DFUServiceDelegate, LoggerDelegate {

    func dfuProgressDidChange(
        for part: Int,
        outOf totalParts: Int,
        to progress: Int,
        currentSpeedBytesPerSecond: Double,
        avgSpeedBytesPerSecond: Double
    ) {
        guard !isEnded else { return }
        emit(.progress(Double(progress) / 100.0))
    }

    func logWith(_ level: LogLevel, message: String) {
        // The library logs several lines per data object even at .info and .application.
        switch level {
        case .debug, .verbose, .info, .application:
            Logger.flash.debug("DFU: \(message, privacy: .public)")
        case .warning:
            Logger.flash.notice("DFU warning: \(message, privacy: .public)")
        case .error:
            Logger.flash.error("DFU error: \(message, privacy: .public)")
            if !isEnded {
                emit(.log(message, isError: true))
            }
        @unknown default:
            Logger.flash.debug("DFU: \(message, privacy: .public)")
        }
    }

    func dfuStateDidChange(to state: DFUState) {
        Logger.flash.info("DFU State change: \(String(describing: state), privacy: .public)")
        switch state {
        // Only the Nordic DFU reports these, so they always belong to a full DFU.
        case .connecting, .starting:
            emitPhase(.preparing)
        case .enablingDfuMode:
            emitPhase(.rebooting)
        case .uploading:
            emitPhase(.transferring)
        case .validating:
            emitPhase(.validating)
        case .completed:
            complete()
        case .aborted:
            if Calliope.isConnectionSwitching {
                Logger.flash.debug("Connection switching - suppressing abort message")
                return
            }
            // Dismissing the export picker is no error, and the USB connection stays so the next flash reopens the picker.
            if (target as? USBCalliope)?.lastExportCancelledByUser == true {
                Logger.flash.debug("Export picker cancelled by user - suppressing abort message")
                guard !isEnded else { return }
                end()
                emit(.cancelled)
                return
            }
            dfuError(.deviceDisconnected, didOccurWithMessage: "DFU process aborted")
        default:
            break
        }
    }

    func dfuError(_ error: DFUError, didOccurWithMessage message: String) {
        Logger.flash.error("DFU Error \(String(describing: error), privacy: .public) while uploading: \(message, privacy: .public)")
        if Calliope.isConnectionSwitching {
            Logger.flash.debug("Connection switching - suppressing error message")
            return
        }
        fail(.dfu(message))
    }
}
