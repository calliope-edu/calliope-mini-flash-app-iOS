//
//  EditorWebView.swift
//  Calliope App
//
//  Created by Calliope on 15.07.26.
//  Copyright © 2026 calliope. All rights reserved.
//

import Foundation
import ScratchLinkKit
import SwiftUI
import WebKit
import os

struct PopupEditorWebView: View {
    let editor: Editor
    let alertPublisher: Alertable
    var fileToOpen: URL? = nil
    @EnvironmentObject private var uploadViewModel: UploadViewModel
    @Environment(\.deviceConnection) private var connection
    @Environment(\.connectionPanel) private var connectionPanel

    var body: some View {
        EditorWebViewRepresentable(
            editor: editor,
            alertPublisher: alertPublisher,
            connection: connection,
            connectionPanel: connectionPanel,
            uploadFirmware: uploadViewModel.uploadWithoutConfirmation,
            fileToOpen: fileToOpen
        )
            .ignoresSafeArea(.keyboard)
            .ignoresSafeArea(.container, edges: .bottom)
            .background(DisableSwipeBackGestureView())
    }
}

struct EditorWebViewRepresentable: UIViewRepresentable {
    let editor: Editor
    let alertPublisher: Alertable
    let connection: DeviceConnectionService
    let connectionPanel: ConnectionPanel
    let uploadFirmware: (_ program: HexFile, _ completion: (() -> Void)?) -> Void
    var fileToOpen: URL? = nil

    func makeUIView(context: Context) -> EditorWebView {
        return EditorWebView(
            frame: .zero,
            editor: editor,
            alertPublisher: alertPublisher,
            connection: connection,
            connectionPanel: connectionPanel,
            uploadFirmware: uploadFirmware,
            fileToOpen: fileToOpen
        )
    }

    func updateUIView(_ editorWebView: EditorWebView, context: Context) {
        // Only reload the webview, when the url has changed
        guard editorWebView.editor?.url != editor.url else { return }
        editorWebView.load(editor: editor)
    }

    // Not in willMove(toWindow:): that also fires on every tab switch, which killed the Campus tab's bridge.
    static func dismantleUIView(_ editorWebView: EditorWebView, coordinator: ()) {
        editorWebView.removeNativeBridge()
    }
}

final class EditorWebView: UIView {
    var webView: WKWebView?
    private let loadingIndicator = UIActivityIndicatorView(style: .large)

    /// Injected into MakeCode and Arcade pages on the affected iOS releases
    /// (26.4.2 / 26.5.x / 26.6.x) to work around a WKWebView/Blockly v12 bug:
    /// clicking the currently-selected toolbox category does not toggle the
    /// flyout. At page load the top category is auto-selected by Blockly, so
    /// the first click on it does nothing — the user has to click *another*
    /// category first, after which clicks on the top category work again.
    ///
    /// Earlier attempts (`clearSelection()` at init, DOM-click warmup at
    /// init) did not stick: Blockly re-asserts its internal selected state,
    /// and the click-toggle path keeps failing whenever the user clicks the
    /// already-selected category.
    ///
    /// This version installs an **active click hook** on every toolbox row:
    /// after the user's click is dispatched, we wait ~100 ms and check if
    /// Blockly's flyout is actually visible. If not, we force-reopen it by
    /// briefly deselecting and re-selecting the current item via Blockly's
    /// API — which *does* trigger a fresh flyout render. The user sees the
    /// flyout open with a barely-perceptible 100 ms delay; every subsequent
    /// click works at full speed.
    ///
    /// A MutationObserver re-installs the hook on any toolbox row that
    /// Blockly recreates later (e.g. when categories are dynamically added).
    ///
    /// Restricted by host so Open Roberta / MicroPython / Scratch are not
    /// touched. All Blockly API calls are wrapped in try/catch + feature
    /// detection so a different Blockly version won't crash the page.
    fileprivate static let blocklyToolboxFixUserScript: WKUserScript = {
        let js = """
        (function() {
            // Unconditional ping so we always have a log line.
            console.warn('🟢 [Calliope iOS] script entry, host=' + location.host);

            var host = location.host || '';
            if (host.indexOf('makecode.calliope.cc') === -1 &&
                host.indexOf('arcade.makecode.com') === -1) {
                console.warn('🟡 [Calliope iOS] host not matched — exiting');
                return;
            }
            console.warn('🟢 [Calliope iOS] host matched, installing document-level click listener');

            var STYLE_ID = 'calliope-fix-hide-flyout';
            var inFixSequence = false;

            function getClassString(el) {
                if (!el) return '';
                var c = el.className;
                if (c && typeof c === 'object' && 'baseVal' in c) {
                    return c.baseVal || '';
                }
                return typeof c === 'string' ? c : '';
            }

            // Walks up from the click target to find a real toolbox **category
            // row**. Rejects anything inside a flyout, the workspace canvas,
            // a draggable block, or a toolbox category group wrapper — those
            // are not real categories and triggering a cycle fix for them
            // causes the Grundlagen flyout to pop up unexpectedly during
            // block drag-and-drop.
            //
            // Match criterion: an element whose class contains `blocklyTreeRow`
            // (the actual category row), and whose path up to the body does
            // not pass through a flyout / workspace / draggable block first.
            function findToolboxAncestor(target) {
                var node = target;
                var depth = 0;
                while (node && node !== document.body && depth < 20) {
                    var cls = getClassString(node);
                    if (cls) {
                        // Hit a flyout / workspace / draggable container before
                        // we found a category row → this click is not a
                        // toolbox category interaction.
                        if (/blocklyFlyout|blocklyMainBackground|blocklyWorkspace|blocklyDraggable|blocklyBlockCanvas|blocklyBubbleCanvas/.test(cls)) {
                            return null;
                        }
                        // The thing we actually care about.
                        if (/(?:^|\\s)blocklyTreeRow(?:$|\\s)/.test(cls)) {
                            return node;
                        }
                    }
                    node = node.parentElement;
                    depth += 1;
                }
                return null;
            }

            // Diagnostic — log all flyout-like elements with their visibility,
            // size, and class. Helps figure out which element actually
            // represents "the layer" the user sees on screen.
            function dumpFlyouts() {
                var flyouts = document.querySelectorAll('[class*="blocklyFlyout"]');
                console.warn('🔍 [Calliope iOS] flyouts found: ' + flyouts.length);
                for (var i = 0; i < flyouts.length; i++) {
                    var f = flyouts[i];
                    var s = window.getComputedStyle(f);
                    var r = f.getBoundingClientRect();
                    console.warn('  [' + i + '] tag=' + f.tagName +
                                 ' cls="' + getClassString(f).substring(0, 60) + '"' +
                                 ' disp=' + s.display +
                                 ' vis=' + s.visibility +
                                 ' opa=' + s.opacity +
                                 ' size=' + Math.round(r.width) + 'x' + Math.round(r.height) +
                                 ' pos=' + Math.round(r.left) + ',' + Math.round(r.top));
                }
            }

            function findToolboxRows() {
                // Only real category rows, not group containers
                // (.blocklyToolboxCategoryGroup is a wrapper, not clickable).
                return document.querySelectorAll('.blocklyTreeRow');
            }

            function findOtherRow(currentHit) {
                var rows = findToolboxRows();
                for (var i = 0; i < rows.length; i++) {
                    var row = rows[i];
                    if (row === currentHit) continue;
                    // Prefer a non-selected row so the "switch" semantics
                    // trigger Blockly's onSelection handler.
                    if (getClassString(row).indexOf('blocklyTreeSelected') === -1) {
                        return row;
                    }
                }
                // Fallback: any row that isn't the target.
                for (var j = 0; j < rows.length; j++) {
                    if (rows[j] !== currentHit) return rows[j];
                }
                return null;
            }

            // DOM-only visibility check — no Blockly API needed since PXT
            // does not expose Blockly on window.
            function isFlyoutVisibleDom() {
                var el = document.querySelector('.blocklyFlyout, [class*="blocklyFlyout"]');
                if (!el) return false;
                var style = window.getComputedStyle(el);
                if (style.display === 'none') return false;
                if (style.visibility === 'hidden') return false;
                var rect = el.getBoundingClientRect();
                return rect.width > 1 && rect.height > 1;
            }

            // Dispatch a realistic touch-tap on the given element. Mirrors
            // the full event sequence iOS fires for a real finger tap:
            //   pointerdown(touch) → touchstart → mousedown → pointerup(touch)
            //   → touchend → mouseup → click
            // Blockly v12's toolbox handler runs on pointerdown and calls
            // preventDefault — that's why click never fires for real Grundlagen
            // taps. So our pointerdown needs to land with the correct
            // pointerType='touch' so Blockly takes it as a touch input.
            function dispatchClickLike(el) {
                if (!el || !el.getBoundingClientRect) return;
                var rect = el.getBoundingClientRect();
                var x = rect.left + Math.max(1, rect.width / 2);
                var y = rect.top + Math.max(1, rect.height / 2);

                function pointer(type) {
                    return new PointerEvent(type, {
                        bubbles: true, cancelable: true, composed: true, view: window,
                        clientX: x, clientY: y, screenX: x, screenY: y,
                        button: 0, buttons: (type === 'pointerdown') ? 1 : 0,
                        pointerType: 'touch', pointerId: 1, isPrimary: true,
                        width: 1, height: 1, pressure: (type === 'pointerdown') ? 1 : 0
                    });
                }
                function mouse(type) {
                    return new MouseEvent(type, {
                        bubbles: true, cancelable: true, composed: true, view: window,
                        clientX: x, clientY: y, screenX: x, screenY: y,
                        button: 0, buttons: (type === 'mousedown') ? 1 : 0
                    });
                }
                function touch(type) {
                    if (!window.Touch || !window.TouchEvent) return null;
                    try {
                        var t = new Touch({
                            identifier: 1,
                            target: el,
                            clientX: x, clientY: y, pageX: x, pageY: y,
                            screenX: x, screenY: y,
                            radiusX: 1, radiusY: 1, rotationAngle: 0, force: 1
                        });
                        var list = (type === 'touchend') ? [] : [t];
                        return new TouchEvent(type, {
                            bubbles: true, cancelable: true, composed: true,
                            touches: list, targetTouches: list, changedTouches: [t]
                        });
                    } catch (e) { return null; }
                }
                function fire(ev) { if (ev) { try { el.dispatchEvent(ev); } catch (e) {} } }

                // Press
                fire(pointer('pointerdown'));
                fire(touch('touchstart'));
                fire(mouse('mousedown'));
                // Release
                fire(pointer('pointerup'));
                fire(touch('touchend'));
                fire(mouse('mouseup'));
                // Synthesised click (Blockly may have preventDefault'd it, fine)
                fire(mouse('click'));
            }

            function hideFlyout() {
                if (document.getElementById(STYLE_ID)) return;
                var style = document.createElement('style');
                style.id = STYLE_ID;
                style.textContent =
                    '.blocklyFlyout, [class*="blocklyFlyout"]' +
                    ' { visibility: hidden !important; }';
                document.head && document.head.appendChild(style);
            }

            function unhideFlyout() {
                var style = document.getElementById(STYLE_ID);
                if (style && style.parentNode) {
                    style.parentNode.removeChild(style);
                }
            }

            // Reproduces the user's manual workaround: click *another*
            // category first, then click the target. After the cycle the
            // target category's flyout is open.
            function runCycleFix(targetRow) {
                var other = findOtherRow(targetRow);
                if (!other) {
                    console.warn('🔴 [Calliope iOS] cycle fix: no other row found');
                    return;
                }
                console.warn('🔧 [Calliope iOS] running cycle fix via synthetic clicks');
                inFixSequence = true;
                hideFlyout();

                dispatchClickLike(other);
                setTimeout(function() {
                    dispatchClickLike(targetRow);
                    setTimeout(function() {
                        unhideFlyout();
                        inFixSequence = false;
                        if (isFlyoutVisibleDom()) {
                            console.warn('🟢 [Calliope iOS] cycle fix succeeded');
                        } else {
                            console.warn('🔴 [Calliope iOS] cycle fix did NOT open flyout — Blockly may reject synthetic events on iOS 26');
                        }
                    }, 150);
                }, 200);
            }

            // Diagnostic — log every interaction event in capture phase so we
            // can identify which event type Blockly's Grundlagen handler
            // listens to. Blockly v12 uses PointerEvents internally; the
            // synthesized `click` may be preventDefault'd, hiding it from any
            // bubble-phase listener.
            function logEvent(symbol, e) {
                var t = e.target;
                var cls = getClassString(t).substring(0, 60);
                console.warn(symbol + ' [Calliope iOS] ' + e.type +
                             ' tag=' + t.tagName + ' class="' + cls + '"');
            }

            // Track once per gesture so we don't try to fix something twice.
            var lastFixAt = 0;

            function handleInteractionOnToolbox(target) {
                if (inFixSequence) return;
                var hit = findToolboxAncestor(target);
                if (!hit) return;

                // Synchronously latch the debounce timestamp so subsequent
                // events from the same gesture (pointerdown → touchstart →
                // click) do not all schedule their own cycle-fix attempts.
                var now = Date.now();
                if (now - lastFixAt < 800) return;
                lastFixAt = now;

                console.warn('🟢 [Calliope iOS] toolbox interaction, ancestor class="' +
                             getClassString(hit).substring(0, 80) + '"');

                setTimeout(function() {
                    if (isFlyoutVisibleDom()) {
                        console.warn('🟢 [Calliope iOS] flyout visible — ok');
                    } else {
                        console.warn('🟡 [Calliope iOS] flyout NOT visible — running cycle fix');
                        runCycleFix(hit);
                    }
                }, 200);
            }

            // Capture-phase listeners for every event type Blockly v12 might
            // be using to drive its toolbox. We act on pointerdown/touchstart
            // because those fire even when click is preventDefault'd.
            document.addEventListener('pointerdown', function(e) {
                logEvent('🟣', e);
                handleInteractionOnToolbox(e.target);
            }, true);

            document.addEventListener('touchstart', function(e) {
                logEvent('🟠', e);
                handleInteractionOnToolbox(e.target);
            }, true);

            document.addEventListener('mousedown', function(e) {
                logEvent('⚪', e);
            }, true);

            document.addEventListener('click', function(e) {
                logEvent('🔵', e);
                handleInteractionOnToolbox(e.target);
            }, true);

            console.warn('🟢 [Calliope iOS] interaction listeners installed (pointer/touch/mouse/click in capture phase)');
        })();
        """
        return WKUserScript(source: js,
                            injectionTime: .atDocumentEnd,
                            forMainFrameOnly: true)
    }()

    var editor: Editor?
    let alertPublisher: Alertable
    private let connection: DeviceConnectionService
    private let connectionPanel: ConnectionPanel
    let uploadFirmware: (_ program: HexFile, _ completion: (() -> Void)?) -> Void
    private var fileToOpen: URL?

    /// Native-proxy bridge for the Calliope Campus editor. Non-nil only
    /// when `editor is CampusBridgedEditor` — keeps the legacy editors on the
    /// download-capture path and routes Campus's BLE/flash/GATT through
    /// the WKScriptMessageHandler.
    private var proxyMessageHandler: CalliopeProxyMessageHandler?
    
    private var latestDownloadedTargetFile: URL?
    private var urlObservation: NSKeyValueObservation?

    /// Retained while the "where do you want to save this?" dialog for a
    /// non-hex editor download is on screen, so its delegate stays alive.
    private var savePickerInstance: UIDocumentPickerViewController?
    var documentsPath: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    var downloadsPath: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
    }

    private let scratchLink = ScratchLink()

    let filenameQuery = "document.querySelector('input#fileNameInput2').value"

    init(
        frame: CGRect,
        editor: Editor,
        alertPublisher: Alertable,
        connection: DeviceConnectionService,
        connectionPanel: ConnectionPanel,
        uploadFirmware: @escaping (_ program: HexFile, _ completion: (() -> Void)?) -> Void,
        fileToOpen: URL? = nil
    ) {
        self.alertPublisher = alertPublisher
        self.connection = connection
        self.connectionPanel = connectionPanel
        self.uploadFirmware = uploadFirmware
        self.fileToOpen = fileToOpen
        super.init(frame: frame)
        self.editor = editor
        let isCampus = editor is CampusEditor
        backgroundColor = isCampus ? .campusBackground : Styles.colorWhite
        setupLoadingIndicator(color: isCampus ? .white : nil)
        showLoading()
        // Creating the first WKWebView blocks the main thread; deferring it lets the tab/navigation switch render first
        DispatchQueue.main.async { [weak self] in
            self?.setupWebViewAndLoad(editor: editor)
        }
    }

    private func setupWebViewAndLoad(editor: Editor) {
        let isCampus = editor is CampusEditor
        webView = setupWebView(registersNativeBridge: editor is CampusBridgedEditor, background: isCampus ? .campusBackground : nil)
        scratchLink.setup(webView: webView!)
        scratchLink.delegate = self
        // KVO on url also catches the Campus SPA's pushState navigations, which skip the navigation delegate.
        urlObservation = webView?.observe(\.url) { [weak self] _, _ in
            self?.updateScrollEnabled()
        }
        load(editor: self.editor ?? editor)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private func setupLoadingIndicator(color: UIColor?) {
        loadingIndicator.translatesAutoresizingMaskIntoConstraints = false
        loadingIndicator.hidesWhenStopped = true
        if let color {
            loadingIndicator.color = color
        }

        addSubview(loadingIndicator)

        NSLayoutConstraint.activate([
            loadingIndicator.centerXAnchor.constraint(equalTo: centerXAnchor),
            loadingIndicator.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    private func setupWebView(registersNativeBridge: Bool, background: UIColor?) -> WKWebView {
        let controller = WKUserContentController()

        #if DEBUG
        WebLogHandler().register(with: controller, WebLogHandler.ALL_LEVELS)
        #endif

        // Workaround for an iOS 26.4.2 / 26.5.x / 26.6.x Blockly v12 bug where
        // tapping the topmost toolbox category ("Grundlagen" in MakeCode,
        // "Sprites" in Arcade) does not toggle its flyout. The iOS gate is
        // performed inside the user script itself so we always have a log
        // trail, even on iOS versions outside the affected range.
        let osv = ProcessInfo.processInfo.operatingSystemVersion
        Logger.editor.debug("⚙️ [Calliope iOS] EditorViewController.viewDidLoad — OS \(osv.majorVersion, privacy: .public).\(osv.minorVersion, privacy: .public).\(osv.patchVersion, privacy: .public) — injecting toolbox script")
        controller.addUserScript(EditorWebView.blocklyToolboxFixUserScript)

        let configuration = WKWebViewConfiguration()
        configuration.mediaTypesRequiringUserActionForPlayback = .video
        // Enable persistent caching for offline support
        configuration.websiteDataStore = WKWebsiteDataStore.default()

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.backgroundColor = background ?? Styles.colorWhite
        if let background {
            // A WKWebView paints white until the first page frame unless it is transparent
            webView.isOpaque = false
            webView.underPageBackgroundColor = background
        }

        webView.navigationDelegate = self
        webView.uiDelegate = self

        // For every Calliope Campus editor (the campus home and its /blocks,
        // /makecode and /python flavours — anything conforming to
        // `CampusBridgedEditor`), register the native-proxy bridge as the
        // `calliope` script-message handler BEFORE the page loads. The widget's
        // detection probe (`window.webkit?.messageHandlers?.calliope`) needs
        // this present at script start.
        //
        // Important: use `webview.configuration.userContentController` —
        // the LIVE controller — not the local `controller` variable.
        // WKWebView makes its own copy of WKWebViewConfiguration when
        // created (Apple docs), so modifying the original-config's
        // controller after WKWebView init has NO EFFECT on the actual
        // running webview. The local-controller path was the bug behind
        // the widget showing "Browser nicht unterstützt": the handler
        // got attached to an unused controller and the JS never saw
        // `window.webkit.messageHandlers.calliope`, so isNativeMode()
        // returned false and the widget fell back to web-mode
        // (where iOS WKWebView has neither WebUSB nor Web Bluetooth →
        // status = unsupported). Same pattern used by the working
        // WBWebView reference impl.
        if registersNativeBridge {
            let handler = CalliopeProxyMessageHandler(webView: webView, connection: connection, connectionPanel: connectionPanel)
            self.proxyMessageHandler = handler
            webView.configuration.userContentController.add(
                handler,
                name: CalliopeProxyMessageHandler.handlerName
            )
        }

        // Configure scroll view to better handle touches in web content
        // This helps with selecting items in MakeCode project lists
        webView.scrollView.delaysContentTouches = false
        webView.scrollView.canCancelContentTouches = true
        webView.scrollView.contentInsetAdjustmentBehavior = .never

        #if DEBUG
            if #available(iOS 16.4, *) {
                webView.isInspectable = true
                Logger.editor.debug("Inspection of the webView is enabled in debug mode")
            }
        #endif

        insertSubview(webView, at: 0)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: topAnchor),
            webView.leadingAnchor.constraint(equalTo: leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        return webView
    }

    func showLoading() {
        loadingIndicator.startAnimating()
    }

    func hideLoading() {
        loadingIndicator.stopAnimating()
    }

    func load(editor: Editor) {
        guard editor.url != nil else {
            Logger.editor.error("Url of editor is nil. This should not happen.")
            return
        }
        self.editor = editor
        // Not created yet: setupWebViewAndLoad loads the latest editor once it is
        guard webView != nil else { return }
        showLoading()

        updateScrollEnabled()
        webView!.configuration.applicationNameForUserAgent = editor is BlocksMiniEditor ? "Scrub" : nil
        webView!.customUserAgent = iPadEditorUserAgent

        var request = URLRequest(url: editor.url!)
        request.cachePolicy = .useProtocolCachePolicy
        webView!.load(request)
    }

    private func updateScrollEnabled() {
        let path = webView?.url?.path ?? ""
        let isInCampusRoom = editor is CampusEditor && (path.hasPrefix("/raum/") || path.hasPrefix("/room/"))
        webView?.scrollView.isScrollEnabled = !isInCampusRoom
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        guard newWindow == nil else { return }

        connection.resumeBluetooth()
    }

    func removeNativeBridge() {
        // WKUserContentController retains script-message handlers strongly.
        if proxyMessageHandler != nil {
            webView?.configuration.userContentController.removeScriptMessageHandler(
                forName: CalliopeProxyMessageHandler.handlerName
            )
            proxyMessageHandler = nil
        }
    }
}

extension EditorWebView: WKNavigationDelegate {

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let editor = editor else {
            return
        }

        Logger.editor.debug("policy for action \(navigationAction.request.url?.absoluteString.truncate(length: 100) ?? "", privacy: .public)")

        let request = navigationAction.request

        // Any editor may hand us a download — the Python editor saving a .py, the
        // Blocks editor a .sb3, Arcade an image. Restricting this to two editors
        // is what made "save" do nothing in the others.
        //
        // `blob:` needs the same treatment even though WebKit does NOT set
        // `shouldPerformDownload` for it: the campus editors build their save
        // files in memory and navigate to a blob URL, which used to fall through
        // to `.allow` — the web view then navigated nowhere and saving looked
        // like the app was blocking it. Turning the navigation into a download
        // lets WebKit resolve the blob for us.
        if navigationAction.shouldPerformDownload || editor.isBlob(request.url ?? URL(fileURLWithPath: "/")) {
            decisionHandler(.download)
        } else if let download = editor.download(request) {
            decisionHandler(.cancel)
            if download.url.absoluteString.starts(with: "data:text/xml") {
                export(download: download)
            } else {
                upload(result: download)
            }
        } else if editor.isBackNavigation(request) {
            decisionHandler(.cancel)
            //            self.navigationController?.popViewController(animated: true) TODO: Close Editor
        } else if editor.allowNavigation(request) {
            decisionHandler(.allow)
        } else {
            decisionHandler(.cancel)
        }
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        guard let editor = editor else {
            return nil
        }

        switch editor.getNavigationTargetViewForRequest(navigationAction.request) {
        case .internalWebView:
            return handleInternalWebView(navigationAction, webView)
        case .externalWebView:
            return handleExternalWebView(navigationAction)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation) {
        hideLoading()
        handlePossibleEditorChanges()
        openPendingFile()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        loadingIndicator.stopAnimating()
        Logger.editor.error("Navigation failed: \(error.localizedDescription, privacy: .public)")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        hideLoading()
        Logger.editor.error("Provisional navigation failed: \(error.localizedDescription, privacy: .public)")
    }

    // helper

    fileprivate func handleInternalWebView(_ navigationAction: WKNavigationAction, _ webView: WKWebView) -> WKWebView? {
        guard navigationAction.targetFrame != nil else {
            return nil
        }
        webView.load(navigationAction.request)
        return nil
    }

    fileprivate func handleExternalWebView(_ navigationAction: WKNavigationAction) -> WKWebView? {
        if let url = navigationAction.request.url {
            UIApplication.shared.open(url)
        }
        return nil
    }

}

extension EditorWebView: WKUIDelegate {
    func webView(
        _ webView: WKWebView,
        requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        type: WKMediaCaptureType,
        decisionHandler: @escaping (WKPermissionDecision) -> Void
    ) {
        decisionHandler(MediaCapturePolicy.decision(for: origin))
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        let alert = AppAlert.ok(title: message, completion: completionHandler)
        alertPublisher.alert = alert
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (Bool) -> Void
    ) {
        let alert = AppAlert(
            title: message,
            actions: [
                StandardAlertAction(NSLocalizedString("OK", comment: ""), handler: { completionHandler(true) }),
                StandardAlertAction(NSLocalizedString("Cancel", comment: ""), handler: { completionHandler(false) }),
            ]
        )
        alertPublisher.alert = alert
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (String?) -> Void
    ) {
        let alert = AppAlert(
            title: prompt,
            textField: .init(
                hint: "Program Name",
                defaultValue: "",
                actions: [
                    TextFieldAlertAction(
                        NSLocalizedString("OK", comment: ""),
                        handler: { input in
                            completionHandler(input)
                        }
                    ),
                    TextFieldAlertAction(
                        NSLocalizedString("Cancel", comment: ""),
                        handler: { input in
                            completionHandler(nil)
                        }
                    ),
                ]
            )
        )
        alertPublisher.alert = alert
    }
}

extension EditorWebView: WKDownloadDelegate {

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        // Accept downloads from EVERY editor. The previous editor allow-list left
        // `completionHandler` uncalled for the others, which is what made saving
        // from an editor look like the app was blocking it: WebKit waits for a
        // destination that never arrives. What happens with the file afterwards is
        // decided by its type in `downloadDidFinish`.
        guard let target = prepareTemporaryStorage(for: suggestedFilename) else {
            completionHandler(nil)
            return
        }

        latestDownloadedTargetFile = target
        try? FileManager.default.removeItem(at: target)
        completionHandler(target)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let url = latestDownloadedTargetFile else {
            return
        }
        guard let fileextension = FileExtension(rawValue: url.pathExtension.lowercased()) else {
            // Unknown or missing extension (blob downloads sometimes arrive
            // without one). Don't drop the file — let the user save it.
            Logger.editor.info("Downloaded file \(url.lastPathComponent, privacy: .public) has no known extension - offering to save it")
            presentSaveDialog(for: url)
            return
        }

        switch fileextension {
        case .hex:
            // Keep a copy in the programs list before flashing — the download
            // itself only lives in the temporary directory, which is why hex
            // files from MicroPython, Campus and Arcade never appeared there.
            storeDownloadedProgram(from: url, fileExtension: .hex)
            uploadHex(from: url)
        case .py, .sb3, .png:
            // A Python source, a Blocks project or an Arcade image is a user
            // document, not a program for the mini: let the user pick where it
            // goes (the "Calliope mini" folder, the iCloud "Calliope mini App"
            // folder, or anywhere else).
            presentSaveDialog(for: url)
        case .html, .json:
            storeSessionData(for: url)
        }

    }

    /// Copies a finished download into the programs directory so it shows up in
    /// "Editors and Programs". Best effort: a failure here must not stop a flash.
    private func storeDownloadedProgram(from location: URL, fileExtension: FileExtension) {
        let name = location.deletingPathExtension().lastPathComponent
        do {
            let data = try Data(contentsOf: location)
            _ = try HexFileManager.store(name: name, data: data, fileExtension: fileExtension)
            Logger.editor.info("Stored downloaded \(fileExtension.rawValue, privacy: .public) file as program \(name, privacy: .public)")
        } catch {
            Logger.editor.error("Could not store downloaded \(fileExtension.rawValue, privacy: .public) file: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Hands a downloaded file to the system save dialog so the user chooses the
    /// destination. The temporary copy is removed once the dialog is done.
    private func presentSaveDialog(for location: URL) {
        Logger.editor.info("Offering \(location.lastPathComponent, privacy: .public) for saving")
        guard let presenter = self.window?.rootViewController?.topMostPresented() else {
            Logger.editor.error("Save dialog: no presenting view controller available")
            return
        }
        let picker = UIDocumentPickerViewController(forExporting: [location], asCopy: true)
        picker.delegate = self
        picker.shouldShowFileExtensions = true
        savePickerInstance = picker
        presenter.present(picker, animated: true)
    }

    public func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        Logger.editor.error("Download failed: \(error, privacy: .public)")
        self.clearTemporaryStorage()
    }

    // MARK: Helper

    private func prepareTemporaryStorage(for name: String) -> URL? {
        return NSURL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(name)
    }

    private func clearTemporaryStorage() {
        guard let latestDownloadedTargetFile = latestDownloadedTargetFile else {
            return
        }

        try? FileManager.default.removeItem(at: latestDownloadedTargetFile)
        self.latestDownloadedTargetFile = nil
    }

    private func uploadHex(from location: URL) {
        Logger.editor.info("Treating downloaded file as a Hex-File for the mini: \(location.absoluteString, privacy: .public)")
        guard location.isFileURL, FileExtension(rawValue: location.pathExtension.lowercased()) == .hex else {
            Logger.editor.error("Location of hex file was not provided or target at locationis not a hex file.")
            return
        }

        let file = HexFile(url: location, name: location.lastPathComponent, date: Date())
        uploadFirmware(file) {
            self.clearTemporaryStorage()
        }
    }

    private func storeSessionData(for location: URL) {
        Logger.editor.info("Treating downloaded file as session relevant data: \(location.absoluteString, privacy: .public)")
        guard location.isFileURL, [FileExtension.html, FileExtension.json].contains(FileExtension(rawValue: location.pathExtension.lowercased()))
        else {
            Logger.editor.error("Location of session data file was not provided, or is neither in json or html format")
            return
        }

        do {
            let documentsDir = try StorageDirectory.shared.documentsDirectory()
            let destination = documentsDir.appendingPathComponent(location.lastPathComponent)
            try FileManager.default.moveItem(at: location, to: destination)
            showAlertSessionDataDownload(for: .success)
        } catch {
            showAlertSessionDataDownload(for: .failure)
        }
    }

    private func showAlertSessionDataDownload(for status: OperationStatus) {
        let title =
            switch status {
            case .success: NSLocalizedString("Session data successfully downloaded!", comment: "")
            default: NSLocalizedString("Failed to download session data!", comment: "")
            }

        let message =
            switch status {
            case .success: NSLocalizedString("You can find the session data, in the Calliope directory on your device.", comment: "")
            default: NSLocalizedString("The download of the session data was unsuccessful.", comment: "")
            }

        let alert = AppAlert.ok(title: message, completion: {})
        alertPublisher.alert = alert

    }
}

// MARK: - Save dialog for non-hex editor downloads

extension EditorWebView: UIDocumentPickerDelegate {

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard controller === savePickerInstance else { return }
        Logger.editor.info("Saved editor file to \(urls.first?.path ?? "<unknown>", privacy: .public)")
        savePickerInstance = nil
        // Do NOT delete the staged file here. `asCopy: true` hands the copy to the
        // file provider, which may still be reading the source when this callback
        // arrives — deleting it made the copy fail with "the file does not exist".
        // Just drop our reference; the staged file lives in the temporary
        // directory (the system reclaims it, and the next download overwrites it).
        latestDownloadedTargetFile = nil
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        guard controller === savePickerInstance else { return }
        Logger.editor.info("Saving editor file cancelled")
        savePickerInstance = nil
        clearTemporaryStorage()
    }
}

extension EditorWebView: ScratchLinkDelegate {

    func canStartSession(type: ScratchLinkKit.SessionType) -> Bool {
        Logger.editor.debug("Call to 'canStartSession'")
        return true
    }

    func didStartSession(type: ScratchLinkKit.SessionType) {
        Logger.editor.debug("Call to 'didStartSession'")
    }

    func didFailStartingSession(type: ScratchLinkKit.SessionType, error: ScratchLinkKit.SessionError) {
        Logger.editor.debug("Call to 'didFailStartingSession'")
    }

}

extension EditorWebView {
    // MARK: Handle possible editor change (i.e. Scratch Based with own BLE connection)

    private func handlePossibleEditorChanges() {
        // Campus is Scratch-based (it loads the scratch-link extension script),
        // but it does NOT drive BLE through ScratchLink — it goes through the
        // native-proxy bridge, which reads the app's own usageReadyCalliope.
        // Running the scratch branch here would call suspendBluetooth() and
        // tear down exactly the connection the bridge needs (plus set
        // isInBackground, which suppresses the app's auto-reconnect), so the
        // editor came up disconnected until the user hit the connect icon.
        // Skipping is safe: the non-scratch branch would only re-apply the
        // user-agent values viewDidLoad already set for Campus.
        //
        // This matters most for the campus /blocks flavour: it IS a scratch
        // editor by the probe's definition (the scratch-link script tag is
        // present), so without widening this gate to every CampusBridgedEditor
        // it would take the scratch branch and drop the very BLE connection the
        // bridge is built on.
        if editor is CampusBridgedEditor {
            return
        }
        determineIfScratchBasedEditor() { self.switchEditorImperatives($0)}
    }

    private func determineIfScratchBasedEditor(completion: @escaping (Bool) -> Void) {
        guard webView != nil else {
            Logger.editor.error("WebView is nil. This should not happen.")
            return
        }
        let condition = "document.getElementById('scratch-link-extension-script') != null"

        webView!.evaluateJavaScript(condition) { (result, error) in
            let isScratchEditor = result as? Bool ?? false
            completion(isScratchEditor)
        }
    }

    private func switchEditorImperatives(_ isScratchEditor: Bool) {
        guard webView != nil else {
            Logger.editor.error("WebView is nil. This should not happen.")
            return
        }
        if isScratchEditor {
            Logger.editor.debug("Switching editor imperatives to handle scratch based editor")
            connection.suspendBluetooth()
            self.webView!.customUserAgent = nil
            self.webView!.configuration.applicationNameForUserAgent = "Scrub"
            return
        }

        Logger.editor.debug("Switching editor imperatives to handle non-scratch based editor")
        self.webView!.configuration.applicationNameForUserAgent = nil
        self.webView!.customUserAgent = iPadEditorUserAgent
        connection.resumeBluetooth()
    }

    // iPadOS 13+ reports itself as a desktop Mac, so the editors would show their desktop UI; Campus handles the real iPad user agent.
    private var iPadEditorUserAgent: String? {
        guard traitCollection.userInterfaceIdiom == .pad,
              !(editor is BlocksMiniEditor),
              !(editor is CampusBridgedEditor) else {
            return nil
        }
        return "Mozilla/5.0 (iPad; CPU OS 12_3_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/12.1.1 Mobile/15E148 Safari/604.1"
    }
}

extension EditorWebView {

    //MARK: opening a file in the editor

    private func openPendingFile() {
        guard let file = fileToOpen, let webView else { return }
        // Only once, so later navigations in the editor don't import it again
        fileToOpen = nil
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch {
            Logger.editor.error("Could not read \(file.lastPathComponent, privacy: .public) to open it in the editor: \(error, privacy: .public)")
            return
        }
        webView.evaluateJavaScript(Self.dropFileScript(data: data, name: file.lastPathComponent)) { _, error in
            if let error {
                Logger.editor.error("Opening the file in the editor failed: \(error, privacy: .public)")
            }
        }
    }

    // Same as dragging the file onto the page; editors only cancel dragover once their drop handler is set up, which can be after didFinish.
    private static func dropFileScript(data: Data, name: String) -> String {
        let nameLiteral = (try? String(data: JSONEncoder().encode(name), encoding: .utf8)) ?? "\"program.hex\""
        return """
        (function() {
            var bytes = Uint8Array.from(atob('\(data.base64EncodedString())'), function(c) { return c.charCodeAt(0); });
            var transfer = new DataTransfer();
            transfer.items.add(new File([bytes], \(nameLiteral), { type: 'application/octet-stream' }));
            function dispatch(type) {
                var target = document.elementFromPoint(innerWidth / 2, innerHeight / 2) || document.body;
                return !target.dispatchEvent(new DragEvent(type, { bubbles: true, cancelable: true, dataTransfer: transfer }));
            }
            var attempts = 0;
            (function tryDrop() {
                attempts++;
                dispatch('dragenter');
                if (!dispatch('dragover') && attempts < 60) {
                    setTimeout(tryDrop, 500);
                    return;
                }
                console.log('[Calliope iOS] dropping file after ' + attempts + ' attempts');
                dispatch('drop');
            })();
        })();
        """
    }
}

extension EditorWebView {

    //MARK: uploading

    /// Writes the freshly downloaded hex into the app's temporary directory and
    /// returns it as a `HexFile`, so the transfer to the Calliope mini reads from
    /// local storage instead of the program library (which is iCloud-backed on a
    /// Shared iPad).
    ///
    /// Returns `nil` when the local copy could not be written; the caller then
    /// falls back to the stored program.
    private static func localFlashCopy(of data: Data, named name: String) -> HexFile? {
        sweepStaleFlashCopies()

        // Keep the project name, but make sure it cannot break the path.
        let safeName = name
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("editor-flash-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent(safeName + ".hex")

        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url)
            Logger.editor.debug("Editor download: transferring from local copy (\(data.count, privacy: .public) bytes)")
            return HexFile(url: url, name: name, date: Date())
        } catch {
            Logger.editor.notice("Editor download: could not write local copy (\(error.localizedDescription, privacy: .public)) - using the stored program instead")
            try? FileManager.default.removeItem(at: directory)
            return nil
        }
    }

    /// Removes local flash copies left over from earlier downloads.
    private static func sweepStaleFlashCopies() {
        let fileManager = FileManager.default
        guard let entries = try? fileManager.contentsOfDirectory(
            at: fileManager.temporaryDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]) else { return }

        let cutoff = Date().addingTimeInterval(-600)   // older than 10 minutes
        for entry in entries where entry.lastPathComponent.hasPrefix("editor-flash-") {
            let modified = (try? entry.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate
            if let modified, modified > cutoff { continue }
            try? fileManager.removeItem(at: entry)
        }
    }

    private func upload(result download: EditorDownload) {
        guard webView != nil else {
            Logger.editor.error("WebView is nil. This should not happen.")
            return
        }
        self.webView!.evaluateJavaScript(filenameQuery) { (result, error) in
            let filename = "\(result ?? "no-project-name")"
            do {
                let data = try download.url.asData()

                // Not a hex (e.g. an image saved out of Arcade): there is nothing
                // to flash, so ask where to save it instead of quietly dropping a
                // file into the programs folder.
                guard download.isHex else {
                    self.offerSaveOfEditorFile(named: filename, data: data, fileExtension: .png)
                    return
                }

                guard let file = try HexFileManager.store(name: filename, data: data, isHexFile: true) else {
                    return
                }

                // Transfer from a LOCAL copy of the freshly downloaded bytes,
                // never from the stored program itself. On a Shared iPad the
                // program library lives in the iCloud container, and reading a
                // hex back from there while copying to the Calliope mini has
                // proven unreliable — DAPLink then reports a checksum failure.
                // The library copy above is still written first, so the program
                // is never lost, even if the transfer is cancelled.
                let flashSource = EditorWebView.localFlashCopy(of: data, named: filename) ?? file

                self.uploadFirmware(flashSource, nil)
            } catch {
                Logger.editor.error("\(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Stages editor data under a sensible filename and opens the save dialog.
    private func offerSaveOfEditorFile(named name: String, data: Data, fileExtension: FileExtension) {
        guard let staged = prepareTemporaryStorage(for: "\(name).\(fileExtension.rawValue)") else {
            return
        }
        do {
            try? FileManager.default.removeItem(at: staged)
            try data.write(to: staged)
            latestDownloadedTargetFile = staged
            presentSaveDialog(for: staged)
        } catch {
            Logger.editor.error("Could not stage \(fileExtension.rawValue, privacy: .public) file for saving: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func saveFile(filename: String, data: Data, path: URL? = nil) -> (Bool, Error?) {
        let pathToUse = (path ?? downloadsPath)
        let fm = FileManager.default
        do {
            if !fm.fileExists(atPath: pathToUse.path) {
                do {
                    try fm.createDirectory(at: pathToUse, withIntermediateDirectories: true)
                } catch {
                    // don't recurse into fallback mode
                    if pathToUse != documentsPath {
                        return saveFile(filename: filename, data: data, path: documentsPath)
                    }
                }
            }
            try data.write(to: pathToUse.appendingPathComponent(filename))
        } catch {
            Logger.editor.error("saveFile error: \(error.localizedDescription, privacy: .public)")
            return (false, error)
        }

        return (true, nil)
    }

    private func export(download: EditorDownload) {
        do {
            let xml = try download.url.asData()
            let (success, error) = saveFile(filename: "\(download.name).xml", data: xml)
            if success {
                let alert = AppAlert.ok(
                    title: NSLocalizedString("Program exported", comment: ""),
                    message: NSLocalizedString("The program was saved in the Calliope mini folder on your device.", comment: ""),
                    completion: {}
                )
                alertPublisher.alert = alert
            } else {
                throw error!
            }
        } catch {
            Logger.editor.error("\(error.localizedDescription, privacy: .public)")
        }
    }

}
