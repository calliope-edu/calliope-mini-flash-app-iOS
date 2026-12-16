//
//  AppAlerts.swift
//  Calliope App
//
//  Created by Calliope on 07.08.26.
//  Copyright © 2026 calliope. All rights reserved.
//

import Foundation
import SwiftUI

// Named constructors for every AppAlert used across the app. The AppAlert type itself and the
// alert engine live in Alert.swift. For a one-off alert that doesn't need a name here, just call
// AppAlert(title:message:actions:) or AppAlert(title:message:textField:) directly.

extension AppAlert {
    static func arcadeUSBRequired(shared: @escaping () -> Void, closed: @escaping () -> Void) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Arcade file", comment: ""),
            message: NSLocalizedString(
                "Arcade files can only be transferred via USB cable. Please connect your Calliope mini via USB or share the file.",
                comment: ""
            ),
            actions: [
                StandardAlertAction(NSLocalizedString("Share", comment: "Teilen"), handler: shared),
                StandardAlertAction(NSLocalizedString("Close", comment: ""), role: .cancel, handler: closed),
            ]
        )
    }

    static func arcadeTransfer(shared: @escaping () -> Void, transfer: @escaping () -> Void, closed: @escaping () -> Void) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Arcade file", comment: ""),
            message: NSLocalizedString("Do you want to transfer the Arcade file to your Calliope mini or share it?", comment: ""),
            actions: [
                StandardAlertAction(NSLocalizedString("Transfer (USB)", comment: ""), handler: transfer),
                StandardAlertAction(NSLocalizedString("Share", comment: "Teilen"), handler: shared),
                StandardAlertAction(NSLocalizedString("Close", comment: ""), role: .cancel, handler: closed),
            ]
        )
    }

    /// `transferTitle` carries "(USB)" while a USB Calliope is the active
    /// connection, so it is obvious which way the program takes.
    static func standardHexUI(transferTitle: String, shared: @escaping () -> Void, transfer: @escaping () -> Void, openInEditor: (editorName: String, handler: () -> Void)?, closed: @escaping () -> Void) -> AppAlert {
        var actions = [StandardAlertAction(transferTitle, handler: transfer)]
        if let openInEditor {
            actions.append(StandardAlertAction(String(format: NSLocalizedString("Open in %@", comment: "Editor name"), openInEditor.editorName), handler: openInEditor.handler))
        }
        actions += [
            StandardAlertAction(NSLocalizedString("Share", comment: "Teilen"), handler: shared),
            StandardAlertAction(NSLocalizedString("Close", comment: ""), role: .cancel, handler: closed),
        ]
        return AppAlert(
            title: NSLocalizedString("Opened file", comment: ""),
            message: openInEditor.map {
                String(format: NSLocalizedString("Do you want to transfer the program to your Calliope mini, open it in %@ or share it?", comment: "Editor name"), $0.editorName)
            } ?? NSLocalizedString("Do you want to transfer the program to your Calliope mini or share it?", comment: ""),
            actions: actions
        )
    }

    static func saveFileWithName(
        save: @escaping (_ text: String) -> Void,
        dontSave: @escaping (_ text: String) -> Void,
        defaultName: String
    ) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Save Program", comment: ""),
            message: NSLocalizedString("Please choose a name", comment: ""),
            textField: .init(
                hint: "Program Name",
                defaultValue: defaultName,
                actions: [
                    TextFieldAlertAction(NSLocalizedString("Save Program", comment: ""), handler: save),
                    TextFieldAlertAction(NSLocalizedString("Cancel", comment: ""), role: .cancel, handler: dontSave),
                ]
            )
        )
    }

    static func waitForProgramDownload() -> AppAlert {
        AppAlert(
            title: NSLocalizedString("One moment please", comment: ""),
            message: NSLocalizedString("Downloading… Please wait a little.", comment: ""),
            actions: [StandardAlertAction(NSLocalizedString("OK", comment: ""), handler: {})]
        )
    }

    static func programDownloadSuccess(upload: @escaping () -> Void) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Download finished", comment: ""),
            message: NSLocalizedString("The program is downloaded. Do you want to upload it now?", comment: ""),
            actions: [
                StandardAlertAction(NSLocalizedString("Yes", comment: ""), handler: upload),
                StandardAlertAction(NSLocalizedString("No", comment: ""), role: .cancel, handler: {}),
            ]
        )
    }

    static func programDownloadFailed(error: String?, completion: @escaping () -> Void) -> AppAlert {
        let reason = error ?? NSLocalizedString("The downloaded program is empty", comment: "")
        return AppAlert(
            title: NSLocalizedString("Download failed", comment: ""),
            message: String(format: NSLocalizedString("The program is not ready. The reason is: %@", comment: ""), reason),
            actions: [StandardAlertAction(NSLocalizedString("OK", comment: ""), handler: completion)],
            severity: .warning
        )
    }

    static func uploadConfirmation(name: String?, upload: @escaping () -> Void) -> AppAlert {
        let defaultName = NSLocalizedString("the program", comment: "")
        return AppAlert(
            title: NSLocalizedString("Upload?", comment: ""),
            message: String(format: NSLocalizedString("Do you want to upload %@ to your Calliope mini?", comment: ""), name ?? defaultName),
            actions: [
                StandardAlertAction(NSLocalizedString("Upload", comment: ""), handler: upload),
                StandardAlertAction(NSLocalizedString("Cancel", comment: ""), role: .cancel, handler: {}),
            ]
        )
    }

    static func uploadFailed(goToInformation: @escaping () -> Void) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Upload failed", comment: ""),
            message: NSLocalizedString(
                "The program does not seem to match the version of your Calliope mini. Please check the hardware selection in your editor again.",
                comment: ""
            ),
            actions: [
                StandardAlertAction(NSLocalizedString("Futher Information", comment: ""), handler: goToInformation),
                StandardAlertAction(NSLocalizedString("Cancel", comment: ""), role: .cancel, handler: {}),
            ],
            severity: .warning
        )
    }
    
    static func usbUploadFailed() -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Upload failed", comment: ""),
            message: NSLocalizedString(
                "The file could not be transferred. Unplug the Calliope mini and plug it in again before you transfer the next program.",
                comment: ""
            ),
            actions: [
                StandardAlertAction(NSLocalizedString("OK", comment: ""), handler: {}),
            ],
            severity: .warning
        )
    }

    static func usbTransferFailed(message: String) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Upload failed!", comment: ""),
            message: message,
            actions: [
                StandardAlertAction(NSLocalizedString("OK", comment: ""), role: .cancel, handler: {}),
            ],
            severity: .warning
        )
    }

    static func transferInProgress() -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Transfer in progress", comment: ""),
            message: NSLocalizedString(
                "Please wait until the current program has been transferred to the Calliope mini.",
                comment: ""
            ),
            actions: [StandardAlertAction(NSLocalizedString("OK", comment: ""), handler: {})],
            severity: .warning
        )
    }

    static func cannotUpload() -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Cannot upload", comment: "Übertragung nicht möglich"),
            message: NSLocalizedString(
                "There is no Calliope mini connected",
                comment: "Es konnte kein Calliope mini gefunden werden"
            ),
            actions: [StandardAlertAction(NSLocalizedString("OK", comment: ""), handler: {})],
            severity: .warning
        )
    }

    /// Shown mid-upload when an Arcade file needs the app to be switched into USB mode.
    /// Not to be confused with `.arcadeUSBRequired`, which is shown when *saving* an Arcade file without USB connected.
    static func arcadeUsbModeRequired(onOpenUsbMode: @escaping () -> Void, onCancel: @escaping () -> Void) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("USB connection required", comment: ""),
            message: NSLocalizedString(
                "Arcade programs can only be transferred to the Calliope mini via USB.\n\nPlease connect the Calliope mini with a USB cable and select the MINI folder.",
                comment: "Arcade programs can only be transferred via USB"
            ),
            actions: [
                StandardAlertAction(NSLocalizedString("Open USB mode", comment: ""), handler: onOpenUsbMode),
                StandardAlertAction(NSLocalizedString("Cancel", comment: ""), role: .cancel, handler: onCancel),
            ]
        )
    }

    static func ok(title: String, message: String? = nil, completion: @escaping () -> Void) -> AppAlert {
        AppAlert(
            title: title,
            message: message,
            actions: [StandardAlertAction(NSLocalizedString("OK", comment: ""), handler: completion)]
        )
    }

    static func webViewNavigationError(error: Error) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Navigation Failed", comment: ""),
            message: error.localizedDescription,
            actions: [StandardAlertAction(NSLocalizedString("OK", comment: ""), handler: {})],
            severity: .warning
        )
    }

    static func renameProgram(defaultName: String, onRename: @escaping (_ text: String) -> Void) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Enter the new program title", comment: ""),
            textField: .init(
                hint: "Program Name",
                defaultValue: defaultName,
                actions: [
                    TextFieldAlertAction(NSLocalizedString("OK", comment: ""), handler: onRename),
                    TextFieldAlertAction(NSLocalizedString("Cancel", comment: ""), role: .cancel, handler: { _ in }),
                ]
            )
        )
    }

    static func deleteProgram(program: HexFile, onDelete: @escaping () -> Void) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Delete?", comment: ""),
            message: String(format: NSLocalizedString("Do you want to delete %@?", comment: ""), program.name),
            actions: [
                StandardAlertAction(NSLocalizedString("Delete", comment: ""), role: .destructive, handler: onDelete),
                StandardAlertAction(NSLocalizedString("Cancel", comment: ""), role: .cancel, handler: {}),
            ]
        )
    }

    static func deleteProgramFailed(program: HexFile, error: Error) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Delete failed", comment: ""),
            message: String(format: NSLocalizedString("Could not delete %@\n", comment: ""), program.name) + error.localizedDescription,
            actions: [StandardAlertAction(NSLocalizedString("OK", comment: ""), handler: {})],
            severity: .warning
        )
    }

    static func renameFailed(oldName: String, newName: String) -> AppAlert {
        AppAlert(
            title: String(format: NSLocalizedString("Could not rename %@", comment: ""), oldName),
            message: String(
                format: NSLocalizedString("The name %@ could not be given to %@. The name for a program must be unique and not empty.", comment: ""),
                newName,
                oldName
            ),
            actions: [StandardAlertAction(NSLocalizedString("OK", comment: ""), handler: {})],
            severity: .warning
        )
    }

    static func renameProject(defaultName: String, onRename: @escaping (_ text: String) -> Void) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Change project name", comment: ""),
            message: NSLocalizedString("Enter the new project name", comment: ""),
            textField: .init(
                hint: NSLocalizedString("New project", comment: ""),
                defaultValue: defaultName,
                actions: [
                    TextFieldAlertAction(NSLocalizedString("OK", comment: ""), handler: onRename),
                    TextFieldAlertAction(NSLocalizedString("Cancel", comment: ""), role: .cancel, handler: { _ in }),
                ]
            )
        )
    }

    static func deleteProject(name: String, onDelete: @escaping () -> Void) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Delete project?", comment: ""),
            message: String(format: NSLocalizedString("All recorded data of \"%@\" will be lost.", comment: ""), name),
            actions: [
                StandardAlertAction(NSLocalizedString("Delete", comment: ""), role: .destructive, handler: onDelete),
                StandardAlertAction(NSLocalizedString("Cancel", comment: ""), role: .cancel, handler: {}),
            ]
        )
    }

    static func exportCSVName(onOk: @escaping (_ text: String) -> Void) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Export Data", comment: ""),
            message: NSLocalizedString("Enter the CSV file name", comment: ""),
            textField: .init(
                hint: "CSV_Export",
                defaultValue: nil,
                actions: [
                    TextFieldAlertAction(NSLocalizedString("OK", comment: ""), handler: { text in
                        onOk(text.isEmpty ? "CSV_Export" : text)
                    }),
                    TextFieldAlertAction(NSLocalizedString("Cancel", comment: ""), role: .cancel, handler: { _ in }),
                ]
            )
        )
    }

    static func connectCalliopeRequired() -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Connect a Calliope mini!", comment: ""),
            message: NSLocalizedString("Connection required for data collection.", comment: ""),
            actions: [StandardAlertAction(NSLocalizedString("OK", comment: ""), handler: {})]
        )
    }

    static func wrongStorageLocation() -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Wrong storage location", comment: ""),
            message: NSLocalizedString("You have not selected a Calliope folder as storage location", comment: ""),
            actions: [StandardAlertAction(NSLocalizedString("OK", comment: ""), handler: {})],
            severity: .warning
        )
    }

    static func bluetoothDeactivated(openSettings: @escaping () -> Void, ok: @escaping () -> Void) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Bluetooth deactivated", comment: "Bluetooth is turned off"),
            message: NSLocalizedString("Bluetooth must be activated to send data to Calliope mini!", comment: "Bluetooth required message"),
            actions: [
                StandardAlertAction(NSLocalizedString("Open Settings", comment: "Open Settings button"), handler: openSettings),
                StandardAlertAction("Close", role: .cancel, handler: ok),
            ],
            severity: .warning
        )
    }

    static func bluetoothResetRequired(openSettings: @escaping () -> Void) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Reset Bluetooth connection", comment: ""),
            message: NSLocalizedString(
                "The Calliope mini has been paired before. This pairing information has to be created again:\n\n1. Go to Settings → Bluetooth\n2. Tap the (i) next to the Calliope mini\n3. Choose \"Forget This Device\"\n4. Return to the Calliope mini app and connect again",
                comment: "Instructions to reset Bluetooth pairing"
            ),
            actions: [
                StandardAlertAction(NSLocalizedString("Open Settings", comment: ""), handler: openSettings),
                StandardAlertAction("Close", role: .cancel, handler: {}),
            ],
            severity: .warning
        )
    }

    /// Heads-up shown once per session before the first per-flash export
    /// picker (Shared iPad, or any iPadOS below 26 — see
    /// `USBTransferPolicy.picksDestinationPerFlash`), since there the folder picker cannot
    /// be used and the Calliope mini has to be reselected before every copy.
    static func usbExportPickerNotice(isSharedIPad: Bool, continueAction: @escaping () -> Void) -> AppAlert {
        let message = isSharedIPad
            ? NSLocalizedString("On a Shared iPad the Calliope mini has to be selected for every file copy. Transferring over the cable is not reliable here, so we recommend transferring via Bluetooth.", comment: "USB connection alert body on Shared iPad")
            : NSLocalizedString("Before every file copy you have to select the Calliope mini. If there are problems copying, disconnect the Calliope mini from the device and connect it again before copying.", comment: "USB connection alert body on older iPadOS")
        return AppAlert(
            title: NSLocalizedString("USB connection", comment: "USB connection alert title on Shared iPad"),
            message: message,
            actions: [StandardAlertAction(NSLocalizedString("Continue", comment: "Continue button"), handler: continueAction)]
        )
    }

    static func newProjectName(onCreate: @escaping (_ text: String) -> Void) -> AppAlert {
        AppAlert(
            title: NSLocalizedString("Enter an Projectname for the new Project", comment: ""),
            textField: .init(
                hint: "Calliope Project",
                defaultValue: nil,
                actions: [
                    TextFieldAlertAction(NSLocalizedString("Create Project", comment: ""), handler: { text in
                        onCreate(text.isEmpty ? "Calliope Project" : text)
                    }),
                    TextFieldAlertAction(NSLocalizedString("Cancel", comment: ""), role: .cancel, handler: { _ in }),
                ]
            )
        )
    }
}
