import UIKit
import WebKit

final class ViewController: UIViewController, WKUIDelegate, WKNavigationDelegate {
    private var webView: WKWebView!
    private var server: LocalServer!
    private let bg = UIColor(red: 11 / 255, green: 13 / 255, blue: 17 / 255, alpha: 1)

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .all }

    override func loadView() {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []          // âm thanh không bị chặn
        // Báo cho web biết đang chạy trong app (bỏ Service Worker, dùng lõi qua máy chủ nội bộ)
        let js = "window.__PP_NATIVE = true;"
        cfg.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))

        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.uiDelegate = self
        wv.navigationDelegate = self
        wv.isOpaque = false
        wv.backgroundColor = bg
        wv.scrollView.backgroundColor = bg
        wv.scrollView.contentInsetAdjustmentBehavior = .never
        wv.scrollView.bounces = false
        if #available(iOS 16.4, *) { wv.isInspectable = true }       // gỡ lỗi bằng Safari trên Mac
        webView = wv
        view = wv
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        guard let root = Bundle.main.url(forResource: "Web", withExtension: nil) else {
            showError("Thiếu thư mục Web trong app.")
            return
        }
        server = LocalServer(webRoot: root)
        startServer()
        NotificationCenter.default.addObserver(self, selector: #selector(becameActive),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    private func startServer() {
        server.start(onReady: { [weak self] in
            guard let self = self, self.webView.url == nil,
                  let url = URL(string: "http://127.0.0.1:\(LocalServer.port)/index.html") else { return }
            self.webView.load(URLRequest(url: url))
        }, onError: { [weak self] msg in
            self?.showError("Không khởi động được máy chủ nội bộ: " + msg)
        })
    }

    /// iOS có thể đóng socket khi app ở nền; mở lại máy chủ nếu cần.
    @objc private func becameActive() {
        if server.failed {
            server.stop()
            startServer()
        }
    }

    private func showError(_ msg: String) {
        let html = "<body style='background:#0B0D11;color:#fff;font:16px -apple-system;padding:24px'>\(msg)</body>"
        webView.loadHTMLString(html, baseURL: nil)
    }

    // Bị iOS thu hồi do thiếu RAM -> nạp lại (web sẽ hiện thẻ "Game vừa bị văng" + Chơi tiếp)
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    // MARK: - alert / confirm / prompt (WKWebView mặc định chặn, web dùng confirm() nhiều chỗ)

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        present(a, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Huỷ", style: .cancel) { _ in completionHandler(false) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        present(a, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let a = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        a.addTextField { $0.text = defaultText }
        a.addAction(UIAlertAction(title: "Huỷ", style: .cancel) { _ in completionHandler(nil) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(a.textFields?.first?.text) })
        present(a, animated: true)
    }
}
