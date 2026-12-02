//
//  CampusViewModel.swift
//  Calliope App
//
//  Created by Calliope on 11.11.26.
//  Copyright © 2026 calliope. All rights reserved.
//

import Foundation
import SwiftUI
import os

final class CampusViewModel: ObservableObject, Alertable {
    let editor: CampusEditor

    @Published var alert: AppAlert? = nil
    var alertBinding: Binding<AppAlert?> {
        Binding(
            get: { self.alert },
            set: { self.alert = $0 }
        )
    }

    init(settings: SettingsStore) {
        Logger.editor.debug("Opening campus at \(settings.campusUrl?.absoluteString ?? "missing url", privacy: .public)")
        editor = CampusEditor(campusUrl: settings.campusUrl)
    }
}
