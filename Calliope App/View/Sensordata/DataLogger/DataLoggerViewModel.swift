//
//  DataLoggerViewModel.swift
//  Calliope App
//
//  Created by Calliope on 03.06.26.
//  Copyright © 2026 calliope. All rights reserved.
//

import Foundation
import SwiftUI
import os

class DataLoggerViewModel: ObservableObject, Alertable {

    var html = ""
    var htmlData: Data {
        get {
            html.data(using: .utf8) ?? Data()
        }
        set {
            html = String(decoding: newValue, as: UTF8.self)
        }
    }
    @Published var alert: AppAlert? = nil
    var alertBinding: Binding<AppAlert?> {
        Binding(
            get: { self.alert },
            set: { self.alert = $0 }
        )
    }

    init(htmlData: Data) {
        self.htmlData = htmlData
    }

    func saveCSV(csv: String) {
        let documentsURL: URL
        do {
            documentsURL = try StorageDirectory.shared.documentsDirectory()
        } catch {
            Logger.data.error("Error getting documents directory: \(error, privacy: .public)")
            showAlert(for: .failure)
            return
        }
        let fileURL = documentsURL.appendingPathComponent("MY_DATA.csv")

        do {
            try csv.write(to: fileURL, atomically: true, encoding: String.Encoding.utf8)
            Logger.data.info("File saved to: \(fileURL.path, privacy: .public)")
            showAlert(for: .success)
        } catch {
            Logger.data.error("Error saving file: \(error, privacy: .public)")
            showAlert(for: .failure)
        }
    }

    private func showAlert(for status: OperationStatus) {
        let title =
            switch status {
            case .success: NSLocalizedString("Datalogger CSV successfully downloaded!", comment: "")
            default: NSLocalizedString("Failed to download Datalogger CSV!", comment: "")
            }

        let message =
            switch status {
            case .success:
                NSLocalizedString(
                    "You can find the CSV file containing your datalogger data, named MY_DATA.csv, in the Calliope directory on your device.",
                    comment: ""
                )
            default: NSLocalizedString("The download of the CSV file containing your datalogger data was unsuccessful.", comment: "")
            }

        alert = .ok(title: title, message: message, completion: {})
    }
}
