import Foundation
import Network

/// Máy chủ HTTP nhỏ trên 127.0.0.1.
/// - Cho WKWebView một "secure context" + header COOP/COEP => bật SharedArrayBuffer (đa luồng cho lõi PSP).
/// - /data/... : lấy lõi EmulatorJS từ CDN lần đầu rồi lưu vào Caches (lần sau chạy offline).
final class LocalServer {
    /// Cổng CỐ ĐỊNH: origin không đổi giữa các lần mở => thư viện game, save, cài đặt được giữ lại.
    static let port: UInt16 = 47831

    private var listener: NWListener?
    private(set) var failed = false
    private let queue = DispatchQueue(label: "psppocket.server")
    private let webRoot: URL
    private let cacheRoot: URL

    init(webRoot: URL) {
        self.webRoot = webRoot
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        cacheRoot = base.appendingPathComponent("ejs-data", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheRoot, withIntermediateDirectories: true)
    }

    func start(onReady: @escaping () -> Void, onError: @escaping (String) -> Void) {
        do {
            let params = NWParameters.tcp
            params.requiredInterfaceType = .loopback
            guard let p = NWEndpoint.Port(rawValue: LocalServer.port) else { onError("port"); return }
            let l = try NWListener(using: params, on: p)
            l.newConnectionHandler = { [weak self] c in self?.accept(c) }
            l.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    self?.failed = false
                    DispatchQueue.main.async { onReady() }
                case .failed(let e):
                    self?.failed = true
                    DispatchQueue.main.async { onError("\(e)") }
                case .cancelled:
                    self?.failed = true
                default:
                    break
                }
            }
            failed = false
            l.start(queue: queue)
            listener = l
        } catch {
            failed = true
            onError("\(error)")
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    // MARK: - Kết nối

    private func accept(_ c: NWConnection) {
        c.start(queue: queue)
        receive(c, Data())
    }

    private func receive(_ c: NWConnection, _ acc: Data) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            var buf = acc
            if let d = data { buf.append(d) }
            if let r = buf.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: buf[buf.startIndex..<r.lowerBound], as: UTF8.self)
                self.respond(c, head)
            } else if error != nil || isComplete || buf.count > 65536 {
                c.cancel()
            } else {
                self.receive(c, buf)
            }
        }
    }

    private func respond(_ c: NWConnection, _ head: String) {
        let first = head.components(separatedBy: "\r\n").first ?? ""
        let parts = first.split(separator: " ")
        guard parts.count >= 2 else { send(c, 400, "text/plain", Data("bad request".utf8), headOnly: false); return }
        let isHead = parts[0] == "HEAD"
        var path = String(parts[1])
        if let q = path.firstIndex(of: "?") { path = String(path[..<q]) }
        path = path.removingPercentEncoding ?? path
        if path.hasSuffix("/") { path += "index.html" }
        if path.contains("..") { send(c, 403, "text/plain", Data("forbidden".utf8), headOnly: isHead); return }

        if path.hasPrefix("/data/") {
            serveEJS(c, String(path.dropFirst(6)), isHead)
            return
        }
        let file = webRoot.appendingPathComponent(String(path.dropFirst()))
        if let d = try? Data(contentsOf: file) {
            send(c, 200, mime(file.pathExtension), d, headOnly: isHead)
        } else {
            send(c, 404, "text/plain", Data("not found".utf8), headOnly: isHead)
        }
    }

    private func serveEJS(_ c: NWConnection, _ rel: String, _ isHead: Bool) {
        let local = cacheRoot.appendingPathComponent(rel)
        if let d = try? Data(contentsOf: local) {
            send(c, 200, mime(local.pathExtension), d, headOnly: isHead)
            return
        }
        guard let url = URL(string: "https://cdn.emulatorjs.org/stable/data/" + rel) else {
            send(c, 404, "text/plain", Data("not found".utf8), headOnly: isHead)
            return
        }
        URLSession.shared.dataTask(with: url) { [weak self] d, resp, _ in
            guard let self = self else { return }
            if let d = d, let h = resp as? HTTPURLResponse, h.statusCode == 200 {
                try? FileManager.default.createDirectory(at: local.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? d.write(to: local)
                self.send(c, 200, self.mime(local.pathExtension), d, headOnly: isHead)
            } else {
                self.send(c, 404, "text/plain", Data("not found".utf8), headOnly: isHead)
            }
        }.resume()
    }

    private func send(_ c: NWConnection, _ status: Int, _ type: String, _ body: Data, headOnly: Bool) {
        let text: String
        switch status {
        case 200: text = "OK"
        case 400: text = "Bad Request"
        case 403: text = "Forbidden"
        case 404: text = "Not Found"
        default: text = "Error"
        }
        var h = "HTTP/1.1 \(status) \(text)\r\n"
        h += "Content-Type: \(type)\r\nContent-Length: \(body.count)\r\n"
        h += "Cross-Origin-Opener-Policy: same-origin\r\n"
        h += "Cross-Origin-Embedder-Policy: require-corp\r\n"
        h += "Cross-Origin-Resource-Policy: cross-origin\r\n"
        h += "Cache-Control: no-cache\r\nConnection: close\r\n\r\n"
        var out = Data(h.utf8)
        if !headOnly { out.append(body) }
        c.send(content: out, completion: .contentProcessed { _ in c.cancel() })
    }

    private func mime(_ ext: String) -> String {
        switch ext.lowercased() {
        case "html": return "text/html; charset=utf-8"
        case "js": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json": return "application/json"
        case "webmanifest": return "application/manifest+json"
        case "png": return "image/png"
        case "svg": return "image/svg+xml"
        case "wasm": return "application/wasm"
        default: return "application/octet-stream"
        }
    }
}
