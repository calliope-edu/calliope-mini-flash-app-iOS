//
//  RootTabView.swift
//  Calliope App
//
//  Created by Calliope on 14.08.26.
//  Copyright © 2026 calliope. All rights reserved.
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers
import os

struct RootTabView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var coordinator: RootCoordinator
    @StateObject private var homeViewModel: HomeScreenViewModel
    @StateObject private var uploadViewModel: UploadViewModel
    @StateObject private var editorsViewModel: EditorsAndProgramsViewModel
    @StateObject private var sensordataViewModel: SensordataViewModel
    @StateObject private var appsViewModel: AppsScreenViewModel
    @StateObject private var campusViewModel: CampusViewModel
    @StateObject private var rootAlertPublisher = RootAlertPublisher()
    @ObservedObject private var matrixConnectionViewModel: MatrixConnectionViewModel
    @ObservedObject private var usbDestinationPicker: USBDestinationPickerViewModel
    @State private var wasInBackground = false
    @State private var tabsShowingSubpage: Set<Int> = []
    private let dependencies: AppDependencies

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        let coordinator = RootCoordinator()
        _coordinator = StateObject(wrappedValue: coordinator)
        _matrixConnectionViewModel = ObservedObject(wrappedValue: dependencies.connectionPanel)
        _usbDestinationPicker = ObservedObject(wrappedValue: dependencies.usbDestinationPicker)
        let uploadViewModel = UploadViewModel(
            flashService: dependencies.flashService,
            connection: dependencies.connection,
            connectionPanel: dependencies.connectionPanel,
            usbPolicy: dependencies.usbPolicy
        )
        _uploadViewModel = StateObject(wrappedValue: uploadViewModel)
        _homeViewModel = StateObject(wrappedValue: HomeScreenViewModel(newsService: dependencies.newsService))
        _editorsViewModel = StateObject(wrappedValue: EditorsAndProgramsViewModel(uploadViewModel: uploadViewModel, settings: dependencies.settings, coordinator: coordinator))
        _sensordataViewModel = StateObject(wrappedValue: SensordataViewModel(connection: dependencies.connection))
        _appsViewModel = StateObject(wrappedValue: AppsScreenViewModel(settings: dependencies.settings))
        _campusViewModel = StateObject(wrappedValue: CampusViewModel(settings: dependencies.settings))
    }

    var body: some View {
        ZStack {
            TabView(selection: $coordinator.selectedTab) {
                HomeScreenView(viewModel: homeViewModel)
                    .tabItem { Label("Home", image: "home") }
                    .tag(0)
                    .environment(\.subpageShownChanged, subpageShownChanged(tab: 0))
                EditorsAndProgramsView(viewModel: editorsViewModel)
                    .environmentObject(coordinator)
                    .tabItem { Label("Editors", image: "editors") }
                    .tag(1)
                    .environment(\.subpageShownChanged, subpageShownChanged(tab: 1))
                CampusView(viewModel: campusViewModel)
                    .tabItem { Label("Calliope Campus", image: "calliope_campus") }
                    .tag(2)
                AppsScreenView(viewModel: appsViewModel, sensordataViewModel: sensordataViewModel)
                    .tabItem { Label("Apps", image: "apps") }
                    .tag(4)
                    .environment(\.subpageShownChanged, subpageShownChanged(tab: 4))
            }
            .tint(Color("calliope-lilablau"))
            
            MatrixConnectionView(viewModel: matrixConnectionViewModel)
                // Keeps the panel unaffected by the Campus tab's dark window override
                .environment(\.colorScheme, .light)
                .offset(x: -8, y: tabsShowingSubpage.contains(coordinator.selectedTab) ? 8 : 0)
                // The navigation push/pop transaction would otherwise animate the offset too
                .animation(nil, value: tabsShowingSubpage.contains(coordinator.selectedTab))
        }
        .modifier(AlertModifier(alert: matrixConnectionViewModel.alertBinding))
        .modifier(AlertModifier(alert: rootAlertPublisher.alertBinding))
        .modifier(AlertModifier(alert: uploadViewModel.alertBinding))
        #if DEBUG
        .modifier(ShareLogOnShake())
        #endif
        .environmentObject(uploadViewModel)
        .environment(\.deviceConnection, dependencies.connection)
        .environment(\.documentStorage, dependencies.documentStorage)
        .environment(\.settings, dependencies.settings)
        .environment(\.connectionPanel, dependencies.connectionPanel)
        .fileExporter(
            isPresented: usbDestinationPicker.isPresentedBinding,
            document: HexDocument(contents: usbDestinationPicker.request?.contents ?? Data()),
            contentType: HexDocument.hexType,
            defaultFilename: usbDestinationPicker.request?.filename
        ) { result in
            usbDestinationPicker.complete(result)
        }
        .onOpenURL { url in
            handleOpenURL(url)
        }
        .onAppear {
            applyCompactSizeClassOverride()
            updateTabBarInset()
        }
        .onChange(of: coordinator.selectedTab) { tab in
            applyCampusInterfaceStyle(selectedTab: tab)
            updateTabBarInset()
        }
        .onChange(of: tabsShowingSubpage) { _ in
            updateTabBarInset()
        }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .background:
                dependencies.connection.enterBackground()
                wasInBackground = true
            case .active:
                if wasInBackground {
                    HexFileManager.startWatchingForExternalChanges()
                    NotificationCenter.default.post(name: NotificationConstants.hexFileChanged, object: nil)
                    
                    dependencies.connection.enterForeground()
                    wasInBackground = false
                }
                applyCompactSizeClassOverride()
            default:
                break
            }
        }
    }

    private func subpageShownChanged(tab: Int) -> (Bool) -> Void {
        { shown in
            if shown {
                tabsShowingSubpage.insert(tab)
            } else {
                tabsShowingSubpage.remove(tab)
            }
        }
    }

    // Handles external opens: .hex files (Files app, Mail) and universal links
    // (makecode.calliope.cc). Replaces the old AppDelegate.application(_:open:)
    // and application(_:continue:), which are not delivered to SwiftUI apps —
    // SwiftUI passes universal links to onOpenURL as URLs.
    private func handleOpenURL(_ url: URL) {
        if url.isFileURL, FileExtension(rawValue: url.pathExtension.lowercased()) == .hex {
            Logger.app.info("received \(url.lastPathComponent, privacy: .public)")
            HexFileStoreDialog.showStoreHexUI(
                alertPublisher: rootAlertPublisher,
                uploadViewModel: uploadViewModel,
                settings: dependencies.settings,
                hexFile: url,
                openInEditor: { coordinator.navigateToEditor($0) },
                notSaved: { _ in
                    //TODO: handle error
                }
            )
            return
        }

        if url.scheme == "http" || url.scheme == "https" {
            Logger.app.info("Received universal link: \(url.absoluteString, privacy: .public)")
            openMakeCode(url: url)
        }
    }

    // Routes a universal link (e.g. https://makecode.calliope.cc/...) to the
    // MakeCode editor. In DEBUG, development domains (e.g. ngrok) are redirected
    // to the production host, matching the old AppDelegate behavior.
    private func openMakeCode(url: URL) {
        var url = url
        #if DEBUG
        if url.host != "makecode.calliope.cc" {
            var components = URLComponents()
            components.scheme = "https"
            components.host = "makecode.calliope.cc"
            components.path = url.path
            components.query = url.query
            components.fragment = url.fragment
            let originalUrl = url.absoluteString
            if let redirectedUrl = components.url {
                url = redirectedUrl
                Logger.app.debug("Redirected development domain (\(originalUrl, privacy: .public)) to makecode (\(url.absoluteString, privacy: .public))")
            }
        }
        #endif

        coordinator.navigateToEditor(.makeCodeLink(url: url.absoluteString))
    }

    // Dark on the Campus tab for a light status bar over its dark background; set on the window
    // instead of via preferredColorScheme so the switch can cross-fade.
    private func applyCampusInterfaceStyle(selectedTab: Int) {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
            let window = scene.windows.first
        else {
            return
        }
        let style: UIUserInterfaceStyle = selectedTab == 2 ? .dark : .unspecified
        guard window.overrideUserInterfaceStyle != style else {
            return
        }
        UIView.transition(with: window, duration: 0.25, options: .transitionCrossDissolve) {
            window.overrideUserInterfaceStyle = style
        }
    }

    // Replaces the old MainContainerViewController.updateTraitOverrides():
    // display the original iPhone design on iPad by forcing the compact size class.
    private func applyCompactSizeClassOverride() {
        guard #available(iOS 18.0, *) else {
            return
        }
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
            let window = scene.windows.first,
            let rootViewController = window.rootViewController
        else {
            return
        }
        rootViewController.traitOverrides.horizontalSizeClass = .compact
    }

    // Lowers the tab bar into the safe area; skipped on subpages, where the bar is hidden
    private func updateTabBarInset() {
        let amount: CGFloat =  16
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
            let window = scene.windows.first,
            let rootViewController = window.rootViewController
        else {
            return
        }
        let showsTabBar = !tabsShowingSubpage.contains(coordinator.selectedTab)
        rootViewController.additionalSafeAreaInsets.bottom = showsTabBar ? -min(amount, window.safeAreaInsets.bottom) : 0
    }
}

/// Alert publisher for flows triggered outside any single tab (e.g. a .hex file
/// opened via onOpenURL), so their dialogs present at the root over any tab.
final class RootAlertPublisher: ObservableObject, Alertable {
    @Published var alert: AppAlert? = nil

    var alertBinding: Binding<AppAlert?> {
        Binding(
            get: { self.alert },
            set: { self.alert = $0 }
        )
    }
}

private struct HexDocument: FileDocument {
    static let hexType = UTType(filenameExtension: "hex") ?? .data
    static var readableContentTypes: [UTType] { [hexType] }

    let contents: Data

    init(contents: Data) {
        self.contents = contents
    }

    init(configuration: ReadConfiguration) throws {
        contents = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents)
    }
}
