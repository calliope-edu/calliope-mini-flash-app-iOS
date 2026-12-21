//
//  HexFileStoreDialog.swift
//  Calliope App
//

import UIKit
import os

@MainActor
enum HexFileStoreDialog {

    // The editors that can import a hex file with an embedded project, by the editor the project was made in
    private enum ImportingEditor {
        case makeCode, arcade, microPython

        // The editors only import projects made for their own target, not e.g. micro:bit ones
        init?(hexFile: URL) {
            let parser = HexParser(url: hexFile)
            switch parser.makeCodeTarget() {
            case "calliopemini": self = .makeCode
            case "arcade": self = .arcade
            case nil where parser.hasMicroPythonProgram(): self = .microPython
            default: return nil
            }
        }

        var name: String {
            switch self {
            case .makeCode: return "MakeCode"
            case .arcade: return "Arcade"
            case .microPython: return "MicroPython"
            }
        }

        func isEnabled(in settings: SettingsStore) -> Bool {
            switch self {
            case .makeCode: return settings.isMakeCodeEnabled
            case .arcade: return settings.isArcadeEnabled
            case .microPython: return settings.isMicroPythonEnabled
            }
        }

        func route(opening file: URL) -> EditorsAndProgramRoute {
            switch self {
            case .makeCode: return .makeCodeWithFile(url: file)
            case .arcade: return .arcadeWithFile(url: file)
            case .microPython: return .microPythonWithFile(url: file)
            }
        }
    }

    /// Prüft ob es sich um eine Arcade Hex-Datei handelt
    private static func isArcadeHexFile(_ hexFile: URL) -> Bool {
        let file = HexFile(url: hexFile, name: hexFile.lastPathComponent, date: Date())
        let hexTypes = file.getHexTypes()
        return hexTypes.contains(.arcade)
    }

    public static func showStoreHexUI(
        alertPublisher: Alertable,
        uploadViewModel: UploadViewModel,
        settings: SettingsStore,
        hexFile: URL,
        openInEditor: @escaping (EditorsAndProgramRoute) -> Void,
        notSaved: @escaping (Error?) -> Void,
        saveCompleted: ((Hex) -> Void)? = nil
    ) {

        let isArcade = isArcadeHexFile(hexFile)
        let isUSBConnected = uploadViewModel.isUsbConnected

        // Wenn es eine Arcade-Datei ist und KEIN USB verbunden ist
        if isArcade && !isUSBConnected {
            alertPublisher.alert = getArcadeUSBRequiredAlert(alertPublisher: alertPublisher, hexFile: hexFile, notSaved: notSaved)
            return
        }

        // Wenn es eine Arcade-Datei ist und USB verbunden ist
        if isArcade && isUSBConnected {
            alertPublisher.alert = getArcadeTransferAlert(uploadViewModel: uploadViewModel, hexFile: hexFile, notSaved: notSaved)
            return
        }

        // Standard-Verhalten für normale Hex-Dateien
        alertPublisher.alert = getStandardHexUI(uploadViewModel: uploadViewModel, settings: settings, hexFile: hexFile, openInEditor: openInEditor, notSaved: notSaved)
    }

    // The editor reads the file only once it has loaded, by then a security-scoped URL is no longer accessible
    private static func copyForEditor(_ hexFile: URL) -> URL? {
        let isAccessing = hexFile.startAccessingSecurityScopedResource()
        defer {
            if isAccessing {
                hexFile.stopAccessingSecurityScopedResource()
            }
        }
        do {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("OpenInEditor", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let copy = directory.appendingPathComponent(hexFile.lastPathComponent)
            try Data(contentsOf: hexFile).write(to: copy, options: .atomic)
            return copy
        } catch {
            Logger.editor.error("Could not copy \(hexFile.lastPathComponent, privacy: .public) to open it in the editor: \(error, privacy: .public)")
            return nil
        }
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
        notSaved: @escaping (Error?) -> Void,
        saveCompleted: ((Hex) -> Void)? = nil
    ) -> AppAlert {
        return .arcadeTransfer(
            shared: {
                presentShareSheet(for: hexFile)
            },
            transfer: {
                let program = DefaultProgram(
                    programName: hexFile.deletingPathExtension().lastPathComponent,
                    url: hexFile.standardizedFileURL.relativeString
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
        settings: SettingsStore,
        hexFile: URL,
        openInEditor: @escaping (EditorsAndProgramRoute) -> Void,
        notSaved: @escaping (Error?) -> Void,
        saveCompleted: ((Hex) -> Void)? = nil
    ) -> AppAlert {
        // "(USB)" while a USB Calliope is the active connection, so it is
        // obvious which way the program takes.
        let transferTitle = uploadViewModel.isUsbConnected
            ? NSLocalizedString("Transfer (USB)", comment: "")
            : NSLocalizedString("Transfer", comment: "")
        let editor = ImportingEditor(hexFile: hexFile).flatMap { $0.isEnabled(in: settings) ? $0 : nil }
        return .standardHexUI(
            transferTitle: transferTitle,
            shared: {
                presentShareSheet(for: hexFile)
            },
            transfer: {
                let program = DefaultProgram(
                    programName: hexFile.deletingPathExtension().lastPathComponent,
                    url: hexFile.standardizedFileURL.relativeString
                )
                program.downloadFile = false
                uploadViewModel.upload(program)
            },
            openInEditor: editor.map { editor in
                (editorName: editor.name, handler: {
                    if let copy = copyForEditor(hexFile) {
                        openInEditor(editor.route(opening: copy))
                    }
                })
            },
            closed: {}
        )
    }
}
