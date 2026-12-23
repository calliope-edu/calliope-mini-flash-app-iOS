//
//  ExportedHexUSBTransfer.swift
//  Calliope App
//
//  Copyright © 2026 calliope. All rights reserved.
//

import Foundation
import os

struct ExportedHexUSBTransfer: USBTransferStrategy {

    let picker: USBDestinationPicker

    // There is no volume URL before the picker, so the copy itself has to show whether the mini is there.
    var isConnected: Bool {
        true
    }

    func transfer(_ source: URL, named name: String, onRejected: @escaping (String) -> Void, completion: @escaping (USBTransferOutcome) -> Void) {
        let contents: Data
        do {
            contents = try Data(contentsOf: source, options: [.uncached])
        } catch {
            Logger.usb.error("USB Transfer: reading \(source.lastPathComponent, privacy: .public) failed (\(error.localizedDescription, privacy: .public))")
            completion(.failed)
            return
        }

        picker.pickDestination(filename: name, contents: contents) { result in
            switch result {
            case nil:
                Logger.usb.info("USB Transfer: export picker cancelled by user")
                completion(.cancelledByUser)
            case .failure(let error):
                Logger.usb.error("USB Transfer: exporting the hex failed (\(error.localizedDescription, privacy: .public))")
                completion(.failed)
            case .success(let url):
                Logger.usb.notice("USB Transfer: exporter wrote \(contents.count, privacy: .public) bytes to \(url.lastPathComponent, privacy: .public) - DAPLink will program & reset")
                completion(.written)
                PickedFileUSBTransfer.verifyFlashOutcome(destinationURL: url, expectedBytes: contents.count, onRejected: onRejected)
            }
        }
    }
}
