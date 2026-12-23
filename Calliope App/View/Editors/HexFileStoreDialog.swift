//
//  HexFileStoreDialog.swift
//  Calliope App
//

import os
import UIKit

@MainActor
enum HexFileStoreDialog {

    /// Prüft ob es sich um eine Arcade Hex-Datei handelt
    private static func isArcadeHexFile(_ hexFile: URL) -> Bool {
        let file = HexFile(url: hexFile, name: hexFile.lastPathComponent, date: Date())
        let hexTypes = file.getHexTypes()
        return hexTypes.contains(.arcade)
    }

    /// Copies the opened file to a private temporary folder while its security
    /// scope is still valid. The transfer reads the file later, when that
    /// access may be gone.
    private static func makeTransferCopy(of hexFile: URL) -> URL {
        let accessing = hexFile.startAccessingSecurityScopedResource()
        defer {
            if accessing {
                hexFile.stopAccessingSecurityScopedResource()
            }
        }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenedPrograms")
            .appendingPathComponent(UUID().uuidString)
        let copy = folder.appendingPathComponent(hexFile.lastPathComponent)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: hexFile, to: copy)
            return copy
        } catch {
            Logger.hex.error("Could not copy opened file: \(error, privacy: .public)")
            return hexFile
        }
    }

    public static func showStoreHexUI(
        alertPublisher: Alertable,
        uploadViewModel: UploadViewModel,
        hexFile: URL,
        notSaved: @escaping (Error?) -> Void,
        saveCompleted: ((Hex) -> Void)? = nil
    ) {

        let isArcade = isArcadeHexFile(hexFile)
        let transferFile = makeTransferCopy(of: hexFile)
        let isUSBConnected = uploadViewModel.isUsbConnected

        // Wenn es eine Arcade-Datei ist und KEIN USB verbunden ist
        if isArcade && !isUSBConnected {
            alertPublisher.alert = getArcadeUSBRequiredAlert(alertPublisher: alertPublisher, hexFile: hexFile, notSaved: notSaved)
            return
        }

        // Wenn es eine Arcade-Datei ist und USB verbunden ist
        if isArcade && isUSBConnected {
            alertPublisher.alert = getArcadeTransferAlert(uploadViewModel: uploadViewModel, hexFile: hexFile, transferFile: transferFile, notSaved: notSaved)
            return
        }

        // Standard-Verhalten für normale Hex-Dateien
        alertPublisher.alert = getStandardHexUI(uploadViewModel: uploadViewModel, hexFile: hexFile, transferFile: transferFile, notSaved: notSaved)
    }

    /// "Share" — hands the picked file to the system share sheet.
    private static func presentShareSheet(for hexFile: URL) {
        guard let presenter = topMostViewController() else { return }
        let activityViewController = UIActivityViewController(activityItems: [hexFile], applicationActivities: nil)
        activityViewController.popoverPresentationController?.sourceView = presenter.view
        activityViewController.popoverPresentationController?.sourceRect = CGRect(
            x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 0, height: 0)
        presenter.present(activityViewController, animated: true)
    }

    /// Walks the active scene's key window to find the top-most presented
    /// view controller, since there is no stored UIKit controller reference
    /// to present from in the SwiftUI-driven flow.
    private static func topMostViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
        let keyWindow = scenes.flatMap { $0.windows }.first(where: { $0.isKeyWindow })
            ?? scenes.flatMap { $0.windows }.first
        return keyWindow?.rootViewController?.topMostPresented()
    }

    /// Alert für Arcade-Dateien wenn KEIN USB verbunden ist
    private static func getArcadeUSBRequiredAlert(
        alertPublisher: Alertable,
        hexFile: URL,
        notSaved: @escaping (Error?) -> Void,
        saveCompleted: ((Hex) -> Void)? = nil
    ) -> AppAlert {
        return .arcadeUSBRequired(
            shared: {
                presentShareSheet(for: hexFile)
            },
            closed: {
                notSaved(nil)
            }
        )
    }

    /// Alert für Arcade-Dateien wenn USB verbunden ist
    private static func getArcadeTransferAlert(
        uploadViewModel: UploadViewModel,
        hexFile: URL,
        transferFile: URL,
        notSaved: @escaping (Error?) -> Void,
        saveCompleted: ((Hex) -> Void)? = nil
    ) -> AppAlert {
        return .arcadeTransfer(
            shared: {
                presentShareSheet(for: hexFile)
            },
            transfer: {
                let program = DefaultProgram(
                    programName: transferFile.deletingPathExtension().lastPathComponent,
                    url: transferFile.standardizedFileURL.relativeString
                )
                program.downloadFile = false
                uploadViewModel.upload(program)
            },
            closed: {
                notSaved(nil)
            }
        )
    }

    /// Standard UI für normale Hex-Dateien
    private static func getStandardHexUI(
        uploadViewModel: UploadViewModel,
        hexFile: URL,
        transferFile: URL,
        notSaved: @escaping (Error?) -> Void,
        saveCompleted: ((Hex) -> Void)? = nil
    ) -> AppAlert {
        // "(USB)" while a USB Calliope is the active connection, so it is
        // obvious which way the program takes.
        let transferTitle = uploadViewModel.isUsbConnected
            ? NSLocalizedString("Transfer (USB)", comment: "")
            : NSLocalizedString("Transfer", comment: "")
        return .standardHexUI(
            transferTitle: transferTitle,
            shared: {
                presentShareSheet(for: hexFile)
            },
            transfer: {
                let program = DefaultProgram(
                    programName: transferFile.deletingPathExtension().lastPathComponent,
                    url: transferFile.standardizedFileURL.relativeString
                )
                program.downloadFile = false
                uploadViewModel.upload(program)
            },
            closed: {}
        )
    }
}
