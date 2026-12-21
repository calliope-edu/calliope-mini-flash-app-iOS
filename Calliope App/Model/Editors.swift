import Foundation
import os

enum NavigationTargetView {
    case externalWebView, internalWebView
}

struct EditorDownload {
    let name: String
    let url: URL
    let isHex: Bool
}

protocol Editor {
    var name: String { get }
    var url: URL? { get }
    func download(_ request: URLRequest) -> EditorDownload?
    func isBackNavigation(_ request: URLRequest) -> Bool
    func allowNavigation(_ request: URLRequest) -> Bool
    func getNavigationTargetViewForRequest(_ request: URLRequest) -> NavigationTargetView
    /// JavaScript that opens the file in the loaded editor, nil if the editor cannot open files
    func importFileScript(data: Data, name: String) -> String?
}

extension Editor {
    func allowNavigation(_ request: URLRequest) -> Bool {
        return true
    }

    func importFileScript(data: Data, name: String) -> String? {
        return nil
    }

    func getNavigationTargetViewForRequest(_ request: URLRequest) -> NavigationTargetView {
        return NavigationTargetView.externalWebView
    }
}

final class BlocksMiniEditor: Editor {
    public let name = "Calliope mini Blocks Editor"
    public let url: URL?

    init(url: URL?) {
        self.url = url
    }

    func download(_ request: URLRequest) -> EditorDownload? {
        Logger.editor.debug("Blocks Editor does not download a file, but communicates directly with the mini")
        return nil
    }
    
    func isBackNavigation(_ request: URLRequest) -> Bool {
        return false
    }
}

final class MakeCode: Editor {
    public let name = "MakeCode"
    public let url: URL?

    init(url: URL?) {
        self.url = url
    }

    func download(_ request: URLRequest) -> EditorDownload? {
        guard let s = request.url?.absoluteString, s.matches(regex: "^([^:]*://)?data:application/octet-streamng").count == 1, let url = URL(string: s) else {
            guard
                let s = request.url?.absoluteString,
                s.matches(regex: "^([^:]*://)?data:application/x-calliope-hex").count
                    + s.matches(regex: "^([^:]*://)?data:application/x-microbit-hex").count == 1,
                let url = URL(string: s)
            else {
                return nil
            }
            return EditorDownload(name: "makecode-" + UUID().uuidString, url: url, isHex: true)
        }
        return EditorDownload(name: "makecode-" + UUID().uuidString, url: url, isHex: false)
    }

    func isBackNavigation(_ request: URLRequest) -> Bool {
        return request.url?.host?.matches(regex: "^calliope.cc").count ?? 0 > 0
    }

    func importFileScript(data: Data, name: String) -> String? {
        return MakeCodeFileImport.script(data: data, name: name)
    }
}

// https://lab.open-roberta.org/c0d66d4c-5cc9-4ed9-9b7d-6940aa291f4a
final class RobertaEditor: Editor {
    public let name = "Open Roberta Lab"
    public let url: URL?

    init(url: URL?) {
        self.url = url
    }

    func allowNavigation(_ request: URLRequest) -> Bool {
        guard let url = request.url else {
            return true
        }
        let s = url.absoluteString
        let matches = s.matches(regex: "^data:text/xml")
        return matches.count == 0
    }

    func getNavigationTargetViewForRequest(_ request: URLRequest) -> NavigationTargetView {
        guard let url = request.url, let robertaEditorUrlPrefix = self.url?.absoluteString else {
            return NavigationTargetView.externalWebView
        }

        if (url.absoluteString.hasPrefix(robertaEditorUrlPrefix)) {
            return NavigationTargetView.internalWebView
        }

        return NavigationTargetView.externalWebView
    }


    func download(_ request: URLRequest) -> EditorDownload? {
        guard let url = request.url else {
            return nil
        }
        let s = url.absoluteString
        let matches = s.matches(regex: "^data:text/(?:hex|xml)")
        guard matches.count == 1 else {
            return nil
        }
        return EditorDownload(name: "roberta-" + UUID().uuidString, url: url, isHex: true)
    }

    func isBackNavigation(_ request: URLRequest) -> Bool {
        return request.url?.host?.matches(regex: "roberta-home").count ?? 0 > 0
    }
}

final class MicroPython: Editor {
    public let name = "MicroPython"
    public let url: URL?

    init(url: URL?) {
        self.url = url
    }
   

    
    func download(_ request: URLRequest) -> EditorDownload? {
        Logger.editor.error("MicroPython uses different path and this should not have been called")
        return nil
    }
    
    func isBackNavigation(_ request: URLRequest) -> Bool {
        return false
    }

    // The Python editor has no global to import with, so this picks the file in the hidden input behind its Open button, which ends in the same load as a drop.
    // The input only exists once the editor has rendered, which can be after didFinish.
    func importFileScript(data: Data, name: String) -> String? {
        let nameLiteral = (try? String(data: JSONEncoder().encode(name), encoding: .utf8)) ?? "\"program.hex\""
        return """
        (function() {
            var bytes = Uint8Array.from(atob('\(data.base64EncodedString())'), function(c) { return c.charCodeAt(0); });
            var file = new File([bytes], \(nameLiteral), { type: 'application/octet-stream' });
            var attempts = 0;
            (function tryImport() {
                attempts++;
                var input = document.querySelector('input[type="file"][data-testid="open-input"]');
                if (input) {
                    console.log('[Calliope iOS] importing file after ' + attempts + ' attempts');
                    var transfer = new DataTransfer();
                    transfer.items.add(file);
                    input.files = transfer.files;
                    input.dispatchEvent(new Event('change', { bubbles: true }));
                } else if (attempts < 60) {
                    setTimeout(tryImport, 500);
                } else {
                    console.error('[Calliope iOS] Python editor open input not found, could not import the file');
                }
            })();
        })();
        """
    }
}

/// Resolves the routes of the configured Calliope Campus deployment.
///
/// The campus home and every campus-hosted editor flavour live on the SAME
/// deployment, so they all derive from the single `campusUrl` preference —
/// bumping the deployment is then one edit (`SettingsDefaults.campusUrl`)
/// instead of one per editor, and the set can never end up half-migrated.
enum CampusRoute {

    /// Absolute URL of `path` ("" = the campus home) on the configured campus.
    ///
    /// Only the ORIGIN of the stored preference is used; any path, query or
    /// fragment it carries is dropped. That is deliberate: installs from before
    /// the campus gained its editor routes have a stored `campusUrl` ending in
    /// `/blocks`, and appending to it would yield `/blocks/blocks`. Taking the
    /// origin also means the deployment bump reaches those installs, which
    /// `UserDefaults.register(defaults:)` alone would not — a value the user (or
    /// an older build) has written wins over a registered default forever.
    static func url(path: String, on campus: URL?) -> URL? {
        guard let campus,
              var components = URLComponents(url: campus, resolvingAgainstBaseURL: false),
              components.scheme != nil, components.host != nil
        else {
            return nil
        }
        let trimmed = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        components.path = trimmed.isEmpty ? "" : "/" + trimmed
        components.query = nil
        components.fragment = nil
        return components.url
    }
}

/// An editor served by the Calliope Campus deployment.
///
/// These drive BLE, flashing and raw GATT through the native-proxy bridge
/// (`CalliopeProxyMessageHandler`) rather than the legacy download-capture
/// path, so `EditorViewController` attaches the bridge to any editor conforming
/// to this protocol — one gate for the campus home and all of its flavours.
protocol CampusBridgedEditor: Editor {
    /// Route under the campus origin. "" is the campus home.
    var campusPath: String { get }
    var campusUrl: URL? { get }
}

extension CampusBridgedEditor {
    var url: URL? {
        return CampusRoute.url(path: campusPath, on: campusUrl)
    }

    /// Campus never hands a file to the app on the flash path — the bridge does
    /// that. The MakeCode matcher stays wired up because the campus-hosted
    /// MakeCode flavour can still trigger a classic hex download (e.g. "save to
    /// computer"), and capturing it is strictly better than dropping it.
    func download(_ request: URLRequest) -> EditorDownload? {
        return MakeCode(url: nil).download(request)
    }

    func isBackNavigation(_ request: URLRequest) -> Bool {
        return false
    }
}

final class CampusEditor: CampusBridgedEditor {
    public let name = "Calliope Campus"
    public let campusPath = ""
    public let campusUrl: URL?

    init(campusUrl: URL?) {
        self.campusUrl = campusUrl
    }
}

final class CampusBlocksEditor: CampusBridgedEditor {
    public let name = "Calliope mini Blocks"
    public let campusPath = "blocks"
    public let campusUrl: URL?

    init(campusUrl: URL?) {
        self.campusUrl = campusUrl
    }
}

final class CampusMakeCodeEditor: CampusBridgedEditor {
    public let name = "Campus MakeCode"
    public let campusPath = "makecode"
    public let campusUrl: URL?

    init(campusUrl: URL?) {
        self.campusUrl = campusUrl
    }
}

final class CampusPythonEditor: CampusBridgedEditor {
    public let name = "Campus Python"
    public let campusPath = "python"
    public let campusUrl: URL?

    init(campusUrl: URL?) {
        self.campusUrl = campusUrl
    }
}

final class ArcadeEditor: Editor {
    public let name = "Arcade"
    public let url: URL?

    init(url: URL?) {
        self.url = url
    }
    
    func download(_ request: URLRequest) -> EditorDownload? {
        guard let s = request.url?.absoluteString else {
            return nil
        }
        
        // Arcade Base64 Format (data:undefined;base64,...)
        if s.matches(regex: "^([^:]*://)?data:undefined;base64,").count == 1,
           let url = URL(string: s) {
            Logger.editor.debug("ArcadeEditor: Matched undefined;base64 format!")
            return EditorDownload(name: "arcade-" + UUID().uuidString, url: url, isHex: true)
        }
        
        // Standard Hex-Format (wie bei normalem MakeCode)
        if s.matches(regex: "^([^:]*://)?data:application/x-calliope-hex").count == 1 ||
           s.matches(regex: "^([^:]*://)?data:application/x-microbit-hex").count == 1,
           let url = URL(string: s) {
            return EditorDownload(name: "arcade-" + UUID().uuidString, url: url, isHex: true)
        }
        
        // Octet-Stream Format
        if s.matches(regex: "^([^:]*://)?data:application/octet-stream").count == 1,
           let url = URL(string: s) {
            return EditorDownload(name: "arcade-" + UUID().uuidString, url: url, isHex: true)
        }

        // Image export (e.g. the project screenshot Arcade offers for saving).
        // Marked as not-a-hex so the caller opens the save dialog instead of
        // trying to flash it — without this the navigation was simply dropped
        // and saving appeared to do nothing.
        if s.matches(regex: "^([^:]*://)?data:image/png").count == 1,
           let url = URL(string: s) {
            return EditorDownload(name: "arcade-" + UUID().uuidString, url: url, isHex: false)
        }

        return nil
    }
    
    func isBackNavigation(_ request: URLRequest) -> Bool {
        // Keine automatische Zurück-Navigation
        return false
    }

    func importFileScript(data: Data, name: String) -> String? {
        return MakeCodeFileImport.script(data: data, name: name)
    }
    
    func allowNavigation(_ request: URLRequest) -> Bool {
        return true
    }
    
    func getNavigationTargetViewForRequest(_ request: URLRequest) -> NavigationTargetView {
        guard let url = request.url else {
            return NavigationTargetView.externalWebView
        }
        
        // Interne Navigation für Arcade und MakeCode Seiten
        if url.host?.contains("arcade.makecode.com") == true ||
           url.host?.contains("makecode.com") == true {
            return NavigationTargetView.internalWebView
        }
        
        return NavigationTargetView.externalWebView
    }
}

// Arcade is a MakeCode editor too, so both import files the same way
enum MakeCodeFileImport {

    // MakeCode's import dialog and drag-and-drop both end in importFile; window.E is set once the editor has rendered, which can be after didFinish.
    static func script(data: Data, name: String) -> String {
        let nameLiteral = (try? String(data: JSONEncoder().encode(name), encoding: .utf8)) ?? "\"program.hex\""
        return """
        (function() {
            var bytes = Uint8Array.from(atob('\(data.base64EncodedString())'), function(c) { return c.charCodeAt(0); });
            var file = new File([bytes], \(nameLiteral), { type: 'application/octet-stream' });
            var attempts = 0;
            (function tryImport() {
                attempts++;
                var editor = window.E && typeof window.E.getEditor === 'function' ? window.E.getEditor() : null;
                if (editor && typeof editor.importFile === 'function') {
                    console.log('[Calliope iOS] importing file after ' + attempts + ' attempts');
                    editor.importFile(file);
                } else if (attempts < 60) {
                    setTimeout(tryImport, 500);
                } else {
                    console.error('[Calliope iOS] MakeCode editor not found, could not import the file');
                }
            })();
        })();
        """
    }
}

extension Editor {
    public func isBlob(_ url: URL) -> Bool {
        return url.absoluteString.matches(regex: "^blob:").count == 1
    }
}
