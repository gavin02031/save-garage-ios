import Darwin
import Foundation
import UIKit

@MainActor
final class EngineController: ObservableObject {
    enum Phase: Equatable {
        case idle, starting, ready, failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var port: Int = 0
    @Published private(set) var token: String = ""
    @Published private(set) var version: String = ""
    @Published var pendingOpen: SaveOpenRequest?

    var origin: URL? {
        guard port > 0 else { return nil }
        return URL(string: "http://127.0.0.1:\(port)")
    }

    var launchURL: URL? {
        guard let origin else { return nil }
        return URL(string: "\(origin.absoluteString)/?sg_token=\(token)")
    }

    func startIfNeeded() async {
        if case .ready = phase { 
            if await ping() { return }
        }
        await start()
    }

    func start() async {
        phase = .starting
        do {
            try preparePython()
            port = try Self.freePort()
            token = Self.makeToken()
            let data = try Self.dataDirectory()
            let appPath = try Self.payloadDirectory()
            let boot = """
            import os, sys
            os.environ['SAVEGARAGE_DATA'] = \(Self.pyQuote(data.path))
            os.environ['SAVEGARAGE_PORT'] = '\(port)'
            os.environ['SAVEGARAGE_TOKEN'] = \(Self.pyQuote(token))
            os.environ['SAVEGARAGE_INPROC'] = '1'
            os.environ['SAVEGARAGE_HTTP'] = 'python'
            os.environ['SAVEGARAGE_NETIFS'] = '1'
            os.environ['SAVEGARAGE_NO_BROWSER'] = '1'
            os.environ['SAVEGARAGE_SHELL'] = 'ios/1.69.1'
            sys.path.insert(0, \(Self.pyQuote(appPath.path)))
            import savegarage_ios
            savegarage_ios.start()
            """
            if let error = SGPythonRun(boot) {
                throw EngineError.message(error)
            }
            try await waitUntilReady()
            phase = .ready
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// Returns true when the embedded engine had stopped and was started again.
    @discardableResult
    func resume() async -> Bool {
        if await ping() {
            phase = .ready
            return false
        }
        await start()
        return true
    }

    func ping() async -> Bool {
        guard let origin else { return false }
        var request = URLRequest(url: origin.appendingPathComponent("api/state"))
        request.setValue(token, forHTTPHeaderField: "X-SaveGarage-Token")
        request.timeoutInterval = 2
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return false }
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let ver = json["version"] as? String {
                version = ver
            }
            return true
        } catch {
            return false
        }
    }

    func inspect(file data: Data) async throws -> [String: Any] {
        try await postOctets(path: "/api/xbox/inspect", body: data)
    }

    func uploadKeys(_ data: Data) async throws -> [String: Any] {
        try await postOctets(path: "/api/xbox/keys", body: data)
    }

    func postXboxCloud(action: String, body: [String: Any] = [:]) async throws -> [String: Any] {
        guard let origin else { throw EngineError.message("The engine is not running.") }
        var request = URLRequest(url: origin.appendingPathComponent("api/xbox-cloud/\(action)"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(token, forHTTPHeaderField: "X-SaveGarage-Token")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            throw EngineError.message((json["detail"] as? String) ?? (json["error"] as? String) ?? "Xbox Cloud request failed")
        }
        return json
    }

    private func waitUntilReady() async throws {
        for _ in 0..<80 {
            if await ping() { return }
            try await Task.sleep(nanoseconds: 150_000_000)
        }
        throw EngineError.message("The save engine did not start.")
    }

    private func preparePython() throws {
        guard let resource = Bundle.main.resourcePath else {
            throw EngineError.message("The app bundle is missing.")
        }
        let home = (resource as NSString).appendingPathComponent("python")
        let app = (resource as NSString).appendingPathComponent("app")
        let packages = (resource as NSString).appendingPathComponent("app_packages")
        if let error = SGPythonStart(home, app, packages) {
            throw EngineError.message(error)
        }
    }

    private func postOctets(path: String, body: Data) async throws -> [String: Any] {
        guard let origin else { throw EngineError.message("The engine is not running.") }
        var request = URLRequest(url: origin.appendingPathComponent(String(path.dropFirst())))
        request.httpMethod = "POST"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.setValue(token, forHTTPHeaderField: "X-SaveGarage-Token")
        request.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: request)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            throw EngineError.message((json["detail"] as? String) ?? (json["error"] as? String) ?? "Request failed")
        }
        return json
    }

    private static func payloadDirectory() throws -> URL {
        guard let resource = Bundle.main.resourceURL else {
            throw EngineError.message("The app bundle is missing.")
        }
        return resource.appendingPathComponent("app", isDirectory: true)
    }

    static func dataDirectory() throws -> URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SaveGarage", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private static func freePort() throws -> Int {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw EngineError.message("Could not open a local port.") }
        defer { close(fd) }
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        let bindResult = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else { throw EngineError.message("Could not bind a local port.") }
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        let nameResult = withUnsafeMutablePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(fd, $0, &len)
            }
        }
        guard nameResult == 0 else { throw EngineError.message("Could not read the local port.") }
        return Int(UInt16(bigEndian: addr.sin_port))
    }

    private static func makeToken() -> String {
        let chars = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
        return String((0..<48).map { _ in chars.randomElement()! })
    }

    private static func pyQuote(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
        return "'\(escaped)'"
    }
}

struct SaveOpenRequest: Equatable {
    let name: String
    let data: Data
}

enum EngineError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}
