//
//  AppsScreenViewModel.swift
//  Calliope App
//
//  Created by Calliope on 14.08.26.
//  Copyright © 2026 calliope. All rights reserved.
//

import Foundation
import Combine
import SwiftUI

class AppsScreenViewModel: ObservableObject, Alertable {
    let infoItem = AppItem(tileItem: TileItem(title: "INFO", imageSource: ImageSource.local("info"), color: Color("calliope-pink"), textColor: .white), destination: .website(url: "https://calliope.cc/programmieren/mobil/ble-anwendungen"))
    private let builtInApps = [
        AppItem(tileItem: TileItem(title: NSLocalizedString("LIVE SENSORDATA AND DATALOGGER", comment: ""), imageSource: ImageSource.local("sensordata"), color: Color("calliope-turqoise"), textColor: .white), destination: .sensordata),
        AppItem(tileItem: TileItem(title: "ROBOTER MIT GESICHTSERKENNUNG STEUERN", imageSource: ImageSource.local("facerobot"), color: Color("calliope-lilablau"), textColor: .white), destination: .webApp(url: "https://go.calliope.cc/facerobot?mobile=true")),
//        AppItem(tileItem: TileItem(title: "SPRACHROBOTER", imageSource: ImageSource.local("speak"), color: Color("calliope-orange"), textColor: .white), destination: .webApp(url: "https://cardboard.lofirobot.com/apps/talking-robots")),
        AppItem(tileItem: TileItem(title: "STEUERUNG PER COMPUTER", imageSource: ImageSource.local("control"), color: Color("calliope-turqoise"), textColor: .white), destination: .webApp(url: "https://go.calliope.cc/apps/control/index.html?mobile=true")),
        AppItem(tileItem: TileItem(title: "OBJEKTERKENNUNG MIT KÜNSTLICHER INTELLIGENZ", imageSource: ImageSource.local("teachablemachine"), color: Color("calliope-darkgreen"), textColor: .white), destination: .webApp(url: "https://teachablemachine.calliope.cc")),
    ]
    @Published var tileData = TileData<AppItem>(rightItems: [])

    @Published var alert: AppAlert? = nil
    var alertBinding: Binding<AppAlert?> {
        Binding(
            get: { self.alert },
            set: { self.alert = $0 }
        )
    }

    private struct CustomApp: Equatable {
        let name: String
        let url: URL
    }

    private let settings: SettingsStore
    private var customApp: CustomApp?
    private var settingsObserver: AnyCancellable?

    init(settings: SettingsStore, notificationCenter: NotificationCenter = .default) {
        self.settings = settings
        customApp = currentCustomApp()
        tileData.rightItems = apps()
        // didChangeNotification is not reliably posted for changes made in the Settings app, so also reload on returning to the app
        settingsObserver = notificationCenter.publisher(for: UserDefaults.didChangeNotification)
            .merge(with: notificationCenter.publisher(for: UIApplication.willEnterForegroundNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reloadCustomApp() }
    }

    private func reloadCustomApp() {
        let current = currentCustomApp()
        if current != customApp {
            customApp = current
            tileData.rightItems = apps()
        }
    }

    private func currentCustomApp() -> CustomApp? {
        guard let url = settings.customAppUrl else {
            return nil
        }
        let name = settings.customAppName.isEmpty ? NSLocalizedString("CUSTOM APP", comment: "") : settings.customAppName
        return CustomApp(name: name, url: url)
    }

    private func apps() -> [AppItem] {
        guard let customApp else {
            return builtInApps
        }
        let customItem = AppItem(tileItem: TileItem(title: customApp.name, imageSource: ImageSource.local("control"), color: Color("calliope-yellow"), textColor: .white), destination: .webApp(url: customApp.url.absoluteString))
        return builtInApps + [customItem]
    }
}
