//
//  ShareLogOnShake.swift
//  Calliope App
//
//  Copyright © 2026 calliope. All rights reserved.
//

#if DEBUG
import SwiftUI
import UIKit

extension Notification.Name {
    static let deviceDidShake = Notification.Name("cc.calliope.deviceDidShake")
}

extension UIWindow {
    // SwiftUI has no shake event, the window is the last responder that sees it.
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        if motion == .motionShake {
            NotificationCenter.default.post(name: .deviceDidShake, object: nil)
        }
    }
}

struct ShareLogOnShake: ViewModifier {
    @State private var isShowingLog = false

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .deviceDidShake)) { _ in
                isShowingLog = true
            }
            .sheet(isPresented: $isShowingLog) {
                LogView()
            }
    }
}

// Debug-only tool, so its texts are verbatim and stay out of the string catalog.
private struct LogView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var log: String?

    var body: some View {
        NavigationStack {
            SwiftUI.Group {
                if let log {
                    ScrollView {
                        Text(verbatim: log)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }
                } else {
                    ProgressView {
                        Text(verbatim: "Loading logs…")
                    }
                }
            }
            .navigationTitle(Text(verbatim: "Log"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text(verbatim: "Close")
                    }
                }
                if let log {
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(item: log)
                    }
                }
            }
        }
        .task {
            log = await Task.detached { Self.readLog() }.value
        }
    }

    private static func readLog() -> String {
        do {
            return try LogExport.currentLaunch()
        } catch {
            return "Could not read the log: \(error.localizedDescription)"
        }
    }
}
#endif
