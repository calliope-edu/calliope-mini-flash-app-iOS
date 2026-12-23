//
//  UploadEvent.swift
//  Calliope App
//
//  Copyright © 2026 calliope. All rights reserved.
//

import Foundation

enum UploadEvent {
    // nil = indeterminate (USB copies report no real progress)
    case progress(Double?)
    // Only BLE flashes report phases; the full DFU goes through all of them, a partial flash only through .preparing.
    case phase(FlashPhase, fullDfu: Bool)
    case log(String, isError: Bool)
    case completed
    case cancelled
    // May follow .completed for USB, once DAPLink has checked the file.
    case failed(UploadError)
}

enum FlashPhase: Equatable {
    case preparing
    case rebooting
    case transferring
    case validating
}
