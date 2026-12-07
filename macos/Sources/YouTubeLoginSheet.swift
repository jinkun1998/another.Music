import AppKit
import SwiftUI
import WebKit

// MARK: - WebView Navigation Controller

@MainActor
private final class YouTubeWebViewController: ObservableObject {
    weak var webView: WKWebView?
    @Published var canGoBack: Bool = false
    @Published var estimatedProgress: Double = 0.0
    @Published var hasLoadedInitialPage: Bool = false

    func goBack() {
        webView?.goBack()
    }

    func reload() {
        webView?.reload()
    }
}

// MARK: - Sign-In Modal Sheet

public struct YouTubeLoginSheet: View {
    public var onComplete: ((Bool) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @StateObject private var webController = YouTubeWebViewController()
    @State private var currentURL: String = "https://accounts.google.com/ServiceLogin?continue=https%3A%2F%2Fmusic.youtube.com"
    @State private var isLoading: Bool = true
    @State private var isSavingSession: Bool = false

    public init(onComplete: ((Bool) -> Void)? = nil) {
        self.onComplete = onComplete
    }

    public var body: some View {
        ZStack {
            // Obsidian dark canvas with subtle liquid-glass ambient top wash
            Color(red: 10 / 255, green: 10 / 255, blue: 12 / 255)
                .ignoresSafeArea()

            ambientHeaderGlow
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                headerBar

                framedWebContainer

                privacyFooter
            }
        }
        .frame(width: 740, height: 650)
        .preferredColorScheme(.dark)
    }

    // MARK: - Ambient Glow

    private var ambientHeaderGlow: some View {
        ZStack(alignment: .top) {
            Circle()
                .fill(
                    RadialGradient(
                        stops: [
                            .init(color: Color(red: 0.90, green: 0.20, blue: 0.30).opacity(0.14), location: 0.0),
                            .init(color: .clear, location: 0.72)
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: 230
                    )
                )
                .frame(width: 460, height: 300)
                .offset(x: -180, y: -140)
                .blur(radius: 70)

            Circle()
                .fill(
                    RadialGradient(
                        stops: [
                            .init(color: Color(red: 0.25, green: 0.38, blue: 0.85).opacity(0.10), location: 0.0),
                            .init(color: .clear, location: 0.72)
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: 220
                    )
                )
                .frame(width: 440, height: 300)
                .offset(x: 190, y: -130)
                .blur(radius: 70)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        let secInfo = securityInfo

        return HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(red: 235 / 255, green: 52 / 255, blue: 68 / 255).opacity(0.28),
                                Color(red: 235 / 255, green: 52 / 255, blue: 68 / 255).opacity(0.10)
                            ],
                            center: .center,
                            startRadius: 2,
                            endRadius: 22
                        )
                    )
                    .frame(width: 38, height: 38)
                    .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))

                Image(systemName: "play.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .offset(x: 1)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("Connect YouTube Music")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(.white)

                HStack(spacing: 5) {
                    Image(systemName: secInfo.iconName)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(
                            secInfo.isTrusted
                                ? Color(red: 48 / 255, green: 209 / 255, blue: 88 / 255)
                                : .orange
                        )

                    Text(secInfo.label)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.60))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer()

            HStack(spacing: 8) {
                SheetCircleIconButton(
                    systemName: "chevron.left",
                    helpText: "Back",
                    isDisabled: !webController.canGoBack || isSavingSession
                ) {
                    webController.goBack()
                }

                SheetCircleIconButton(
                    systemName: "arrow.clockwise",
                    helpText: "Reload",
                    isDisabled: isSavingSession
                ) {
                    webController.reload()
                }

                SheetCircleIconButton(
                    systemName: "xmark",
                    helpText: "Close",
                    restingOpacity: 0.12,
                    hoverOpacity: 0.22,
                    isDisabled: isSavingSession
                ) {
                    onComplete?(false)
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 14)
    }

    // MARK: - Framed WebView Container

    private var framedWebContainer: some View {
        ZStack(alignment: .top) {
            Color(red: 14 / 255, green: 14 / 255, blue: 17 / 255)

            YouTubeLoginWebView(
                controller: webController,
                onURLChanged: { urlStr in
                    currentURL = urlStr
                },
                onLoadingChanged: { loading in
                    isLoading = loading
                },
                onSavingSession: {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        isSavingSession = true
                    }
                },
                onSessionSaved: { success in
                    isSavingSession = false
                    onComplete?(success)
                    dismiss()
                }
            )

            if !webController.hasLoadedInitialPage && !isSavingSession {
                ZStack {
                    Color(red: 14 / 255, green: 14 / 255, blue: 17 / 255)

                    VStack(spacing: 12) {
                        ProgressView()
                            .controlSize(.regular)
                            .tint(.white)

                        Text("Loading Google Sign-In...")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.65))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
            }

            if isLoading && !isSavingSession {
                GeometryReader { geo in
                    let progress = max(0.08, min(webController.estimatedProgress, 1.0))
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white,
                                    Color(red: 1.0, green: 0.35, blue: 0.42)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: geo.size.width * progress, height: 2)
                        .animation(.easeOut(duration: 0.22), value: progress)
                }
                .frame(height: 2)
            }

            if isSavingSession {
                ZStack {
                    Color.black.opacity(0.55)

                    VStack(spacing: 14) {
                        ProgressView()
                            .controlSize(.large)
                            .tint(.white)

                        VStack(spacing: 5) {
                            Text("Syncing Your Library")
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundColor(.white)

                            Text("Importing your YouTube Music favorites & history...")
                                .font(.system(size: 12))
                                .foregroundColor(.white.opacity(0.62))
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding(28)
                    .liquidGlass(cornerRadius: 24)
                    .padding(.horizontal, 40)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 18, x: 0, y: 8)
        .padding(.horizontal, 16)
    }

    // MARK: - Slim Privacy Footer

    private var privacyFooter: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.48))

            Text("You sign in directly with Google. Your session stays in this Mac's Keychain.")
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.48))
                .lineLimit(1)

            Spacer()

            HStack(spacing: 5) {
                Text("ESC")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.42))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
                    )

                Text("to close")
                    .font(.system(size: 10.5))
                    .foregroundColor(.white.opacity(0.32))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    // MARK: - Helpers

    private var securityInfo: (label: String, isTrusted: Bool, iconName: String) {
        if isSavingSession {
            return ("Saving session securely to Keychain…", true, "key.fill")
        }
        guard let url = URL(string: currentURL) else {
            return ("accounts.google.com · Official Google Sign-In", true, "lock.fill")
        }
        let scheme = url.scheme?.lowercased() ?? ""
        let host = url.host?.lowercased() ?? "accounts.google.com"
        let isGoogleOrYouTube = host == "google.com"
            || host.hasSuffix(".google.com")
            || host == "youtube.com"
            || host.hasSuffix(".youtube.com")
        let isTrusted = scheme == "https" && isGoogleOrYouTube
        let label = host == "accounts.google.com"
            ? "accounts.google.com · Official Google Sign-In"
            : host
        return (label, isTrusted, isTrusted ? "lock.fill" : "exclamationmark.triangle.fill")
    }
}

// MARK: - WKWebView Wrapper

private struct YouTubeLoginWebView: NSViewRepresentable {
    let controller: YouTubeWebViewController
    let onURLChanged: (String) -> Void
    let onLoadingChanged: (Bool) -> Void
    let onSavingSession: () -> Void
    let onSessionSaved: (Bool) -> Void

    private static let loginURL = URL(string: "https://accounts.google.com/ServiceLogin?continue=https%3A%2F%2Fmusic.youtube.com")!
    private static let safariUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    func makeCoordinator() -> Coordinator {
        Coordinator(
            controller: controller,
            onURLChanged: onURLChanged,
            onLoadingChanged: onLoadingChanged,
            onSavingSession: onSavingSession,
            onSessionSaved: onSessionSaved
        )
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = Self.safariUserAgent
        webView.appearance = NSAppearance(named: .darkAqua)
        webView.underPageBackgroundColor = NSColor(red: 14 / 255, green: 14 / 255, blue: 17 / 255, alpha: 1.0)
        webView.navigationDelegate = context.coordinator

        controller.webView = webView
        context.coordinator.attachObservers(to: webView)
        webView.load(URLRequest(url: Self.loginURL))
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        let controller: YouTubeWebViewController
        let onURLChanged: (String) -> Void
        let onLoadingChanged: (Bool) -> Void
        let onSavingSession: () -> Void
        let onSessionSaved: (Bool) -> Void

        private var isCapturing: Bool = false
        private var didFinishCapture: Bool = false
        private var progressObserver: NSKeyValueObservation?
        private var canGoBackObserver: NSKeyValueObservation?

        init(
            controller: YouTubeWebViewController,
            onURLChanged: @escaping (String) -> Void,
            onLoadingChanged: @escaping (Bool) -> Void,
            onSavingSession: @escaping () -> Void,
            onSessionSaved: @escaping (Bool) -> Void
        ) {
            self.controller = controller
            self.onURLChanged = onURLChanged
            self.onLoadingChanged = onLoadingChanged
            self.onSavingSession = onSavingSession
            self.onSessionSaved = onSessionSaved
        }

        func attachObservers(to webView: WKWebView) {
            progressObserver = webView.observe(\.estimatedProgress, options: [.new]) { [weak controller] _, change in
                let progress = change.newValue ?? 0.0
                Task { @MainActor [weak controller] in
                    controller?.estimatedProgress = progress
                }
            }
            canGoBackObserver = webView.observe(\.canGoBack, options: [.new]) { [weak controller] _, change in
                let canGoBack = change.newValue ?? false
                Task { @MainActor [weak controller] in
                    controller?.canGoBack = canGoBack
                }
            }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            onLoadingChanged(true)
            if let url = webView.url?.absoluteString {
                onURLChanged(url)
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if let url = navigationAction.request.url {
                let scheme = url.scheme?.lowercased() ?? ""
                if scheme != "https" && url.absoluteString != "about:blank" {
                    decisionHandler(.cancel)
                    return
                }
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            controller.hasLoadedInitialPage = true
            onLoadingChanged(false)
            guard let url = webView.url else { return }
            onURLChanged(url.absoluteString)

            guard !isCapturing && !didFinishCapture,
                  url.scheme?.lowercased() == "https",
                  url.host?.lowercased() == "music.youtube.com" else {
                return
            }

            captureSession(from: webView)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            controller.hasLoadedInitialPage = true
            onLoadingChanged(false)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            controller.hasLoadedInitialPage = true
            onLoadingChanged(false)
        }

        private func captureSession(from webView: WKWebView) {
            let store = webView.configuration.websiteDataStore
            store.httpCookieStore.getAllCookies { [weak self] cookies in
                Task { @MainActor [weak self] in
                    guard let self, !self.isCapturing, !self.didFinishCapture else { return }

                    let relevantCookies = cookies.filter { cookie in
                        let domain = cookie.domain.lowercased()
                        return domain.hasSuffix("youtube.com") || domain.hasSuffix("google.com")
                    }
                    let cookieHeader = relevantCookies
                        .map { "\($0.name)=\($0.value)" }
                        .joined(separator: "; ")

                    guard YouTubeAuthManager.extractSapisid(from: cookieHeader) != nil else {
                        return
                    }

                    self.isCapturing = true
                    self.onSavingSession()

                    let js = """
                    (function(){
                      try {
                        var g = function(k) {
                          if (window.ytcfg && ytcfg.get) { var v = ytcfg.get(k); if (v) return v; }
                          if (window.yt && yt.config_ && yt.config_[k]) return yt.config_[k];
                          return null;
                        };
                        return JSON.stringify({ visitorData: g('VISITOR_DATA'), dataSyncId: g('DATASYNC_ID') });
                      } catch(e) { return '{}'; }
                    })();
                    """

                    let raw = try? await webView.evaluateJavaScript(js)
                    var visitorData: String? = nil
                    var dataSyncId: String? = nil
                    if let jsonStr = raw as? String,
                       let data = jsonStr.data(using: .utf8),
                       let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                        visitorData = obj["visitorData"] as? String
                        dataSyncId = obj["dataSyncId"] as? String
                    }

                    let saved = await YouTubeAuthManager.shared.saveSession(
                        cookie: cookieHeader,
                        visitorData: visitorData,
                        dataSyncId: dataSyncId
                    )

                    let types = WKWebsiteDataStore.allWebsiteDataTypes()
                    await store.removeData(ofTypes: types, modifiedSince: .distantPast)
                    self.isCapturing = false
                    if saved {
                        self.didFinishCapture = true
                        self.onSessionSaved(true)
                    }
                }
            }
        }
    }
}

// MARK: - Account & Settings Card

/// Reusable sign-in / sync / sign-out card for Account and Settings screens.
public struct YouTubeAccountCard: View {
    @ObservedObject private var auth = YouTubeAuthManager.shared
    @State private var showingLogin = false

    private let cardSurface = Color(red: 22 / 255, green: 22 / 255, blue: 25 / 255)
    private let connectedGreen = Color(red: 48 / 255, green: 209 / 255, blue: 88 / 255)
    private let youtubeCrimson = Color(red: 235 / 255, green: 52 / 255, blue: 68 / 255)

    public init() {}

    public var body: some View {
        HStack(spacing: 14) {
            leadingBadge

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(auth.isSignedIn ? (auth.account?.name ?? "YouTube Music") : "YouTube Music")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    if auth.isSignedIn {
                        Text("Connected")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(connectedGreen)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(connectedGreen.opacity(0.16))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(connectedGreen.opacity(0.28), lineWidth: 0.75))
                            .fixedSize()
                    }
                }

                Text(statusText)
                    .font(.system(size: 11.5))
                    .foregroundColor(
                        auth.lastSyncError != nil
                            ? Color(red: 1.0, green: 0.45, blue: 0.45)
                            : .white.opacity(0.55)
                    )
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                if auth.isSignedIn {
                    YouTubePillButton(
                        title: auth.isSyncingYouTube ? "Syncing" : "Sync",
                        systemImage: "arrow.triangle.2.circlepath",
                        style: .glass,
                        isLoading: auth.isSyncingYouTube,
                        isDisabled: auth.isSyncingYouTube
                    ) {
                        Task { await auth.syncYouTubeLibrary() }
                    }

                    YouTubePillButton(
                        title: "Sign Out",
                        style: .destructiveGlass,
                        isDisabled: auth.isSyncingYouTube
                    ) {
                        auth.signOut()
                    }
                } else {
                    YouTubePillButton(
                        title: "Sign In",
                        systemImage: "arrow.up.right",
                        trailingIcon: true,
                        style: .primaryWhite
                    ) {
                        showingLogin = true
                    }
                }
            }
            .fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(cardSurface)

                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                (auth.isSignedIn ? connectedGreen.opacity(0.07) : youtubeCrimson.opacity(0.09)),
                                Color.clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.14), Color.white.opacity(0.05)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .sheet(isPresented: $showingLogin) {
            YouTubeLoginSheet()
        }
    }

    @ViewBuilder
    private var leadingBadge: some View {
        if auth.isSignedIn,
           let avatarStr = auth.account?.avatarUrl,
           let avatarURL = URL(string: avatarStr) {
            ZStack(alignment: .bottomTrailing) {
                AsyncImage(url: avatarURL) { phase in
                    if let image = phase.image {
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        avatarInitialFallback
                    }
                }
                .frame(width: 44, height: 44)
                .clipShape(Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))

                Circle()
                    .fill(connectedGreen)
                    .frame(width: 12, height: 12)
                    .overlay(Circle().stroke(cardSurface, lineWidth: 2))
            }
            .frame(width: 44, height: 44)
        } else if auth.isSignedIn {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [connectedGreen.opacity(0.20), connectedGreen.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 44, height: 44)
                    .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))

                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(connectedGreen)
            }
        } else {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [youtubeCrimson.opacity(0.24), youtubeCrimson.opacity(0.10)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 44, height: 44)
                    .overlay(Circle().stroke(Color.white.opacity(0.15), lineWidth: 1))

                Image(systemName: "play.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .offset(x: 1)
            }
        }
    }

    private var avatarInitialFallback: some View {
        let initial = String((auth.account?.name ?? "Y").prefix(1)).uppercased()
        return Circle()
            .fill(Color.white.opacity(0.10))
            .overlay(
                Text(initial)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.85))
            )
    }

    private var statusText: String {
        if let err = auth.lastSyncError {
            return err
        }
        if auth.isSignedIn {
            var parts: [String] = []
            if let handle = auth.account?.handle, !handle.isEmpty {
                parts.append(handle)
            } else if let email = auth.account?.email, !email.isEmpty {
                parts.append(email)
            }
            if let d = auth.lastYouTubeSyncDate {
                parts.append("Synced \(d.formatted(.relative(presentation: .named)))")
            }
            parts.append("Keychain on this Mac")
            return parts.joined(separator: " · ")
        }
        return "Sign in to personalize Home and Up Next from what you usually listen to."
    }
}

// MARK: - Styled Control Helpers

private struct SheetCircleIconButton: View {
    let systemName: String
    let helpText: String
    var restingOpacity: Double = 0.08
    var hoverOpacity: Double = 0.18
    var isDisabled: Bool = false
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: {
            AppHaptics.alignment()
            action()
        }) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white.opacity(isDisabled ? 0.30 : (isHovered ? 1.0 : 0.85)))
                .frame(width: 28, height: 28)
                .background(
                    Circle()
                        .fill(Color.white.opacity(isDisabled ? restingOpacity * 0.6 : (isHovered ? hoverOpacity : restingOpacity)))
                )
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(isHovered && !isDisabled ? 0.22 : 0.12), lineWidth: 1)
                )
                .contentShape(Circle())
        }
        .buttonStyle(AppleMusicPressButtonStyle(pressedScale: 0.90))
        .disabled(isDisabled)
        .onHover { hovering in
            withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) {
                isHovered = hovering
            }
        }
        .help(helpText)
    }
}

private struct YouTubePillButton: View {
    enum Style {
        case primaryWhite
        case glass
        case destructiveGlass
    }

    let title: String
    var systemImage: String? = nil
    var trailingIcon: Bool = false
    let style: Style
    var isLoading: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: {
            AppHaptics.alignment()
            action()
        }) {
            HStack(spacing: 6) {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .tint(foreground)
                        .scaleEffect(0.75)
                } else if let systemImage, !trailingIcon {
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .semibold))
                }

                Text(title)
                    .font(.system(size: 12, weight: .semibold))

                if !isLoading, let systemImage, trailingIcon {
                    Image(systemName: systemImage)
                        .font(.system(size: 10.5, weight: .bold))
                }
            }
            .foregroundColor(foreground.opacity(isDisabled && !isLoading ? 0.45 : 1.0))
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(backgroundFill)
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(borderColor, lineWidth: 1))
            .shadow(color: shadowColor, radius: isHovered ? 10 : 6, y: 2)
            .contentShape(Capsule())
        }
        .buttonStyle(AppleMusicPressButtonStyle(pressedScale: 0.94))
        .disabled(isDisabled)
        .onHover { hovering in
            withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) {
                isHovered = hovering
            }
        }
    }

    private var foreground: Color {
        switch style {
        case .primaryWhite:
            return Color(red: 12 / 255, green: 12 / 255, blue: 14 / 255)
        case .glass:
            return .white
        case .destructiveGlass:
            return Color(red: 1.0, green: 0.48, blue: 0.48)
        }
    }

    private var backgroundFill: Color {
        switch style {
        case .primaryWhite:
            return Color.white.opacity(isHovered ? 0.92 : 1.0)
        case .glass:
            return Color.white.opacity(isHovered && !isDisabled ? 0.18 : 0.11)
        case .destructiveGlass:
            return Color.red.opacity(isHovered && !isDisabled ? 0.22 : 0.12)
        }
    }

    private var borderColor: Color {
        switch style {
        case .primaryWhite:
            return Color.white.opacity(0.60)
        case .glass:
            return Color.white.opacity(isHovered && !isDisabled ? 0.25 : 0.14)
        case .destructiveGlass:
            return Color.red.opacity(isHovered && !isDisabled ? 0.38 : 0.24)
        }
    }

    private var shadowColor: Color {
        switch style {
        case .primaryWhite:
            return Color.white.opacity(isHovered ? 0.16 : 0.08)
        case .glass, .destructiveGlass:
            return Color.black.opacity(0.20)
        }
    }
}
