import Foundation

public enum ManagedDownload {
    /// Transfer into a private staging folder on the destination volume. A partial file never replaces the requested path.
    public static func save(_ url: URL, to destination: URL, port: UInt16 = RelayService.port) async throws {
        guard url.scheme?.lowercased() == "https", url.host != nil, url.user == nil, url.password == nil else {
            throw ToolError("仅支持不含登录信息的 HTTPS 下载地址。")
        }
        let fm = FileManager.default
        guard !fm.fileExists(atPath: destination.path) else { throw ToolError("目标已存在，请使用其他文件名。") }
        let folder = destination.deletingLastPathComponent().appendingPathComponent(
            ".ToolBar-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(
            at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: folder) }
        let temp = folder.appendingPathComponent("partial")
        let session = URLSessionConfiguration.ephemeral
        session.connectionProxyDictionary = [
            "HTTPEnable": 1, "HTTPProxy": "127.0.0.1", "HTTPPort": Int(port), "HTTPSEnable": 1,
            "HTTPSProxy": "127.0.0.1", "HTTPSPort": Int(port),
        ]
        session.timeoutIntervalForRequest = 60
        session.timeoutIntervalForResource = 24 * 60 * 60
        let client = URLSession(configuration: session, delegate: HTTPSRedirect(), delegateQueue: nil)
        defer { client.invalidateAndCancel() }
        let (file, response) = try await client.download(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ToolError("下载服务器未返回有效文件。")
        }
        try Task.checkCancellation()
        try fm.moveItem(at: file, to: temp)
        try Task.checkCancellation()
        try fm.moveItem(at: temp, to: destination)
    }
}
private final class HTTPSRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(request.url?.scheme == "https" ? request : nil)
    }
}
