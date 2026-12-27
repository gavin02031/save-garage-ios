import Foundation

/// Lightweight helpers for reading dynamic JSON dictionaries returned by the embedded Python 1.69.1 engine.
extension Dictionary where Key == String, Value == Any {
    func str(_ key: String, default fallback: String = "") -> String {
        if let s = self[key] as? String { return s }
        if let n = self[key] as? NSNumber { return n.stringValue }
        return fallback
    }

    func intVal(_ key: String, default fallback: Int = 0) -> Int {
        if let i = self[key] as? Int { return i }
        if let d = self[key] as? Double { return Int(d) }
        if let n = self[key] as? NSNumber { return n.intValue }
        if let s = self[key] as? String, let i = Int(s) { return i }
        return fallback
    }

    func doubleVal(_ key: String, default fallback: Double = 0) -> Double {
        if let d = self[key] as? Double { return d }
        if let i = self[key] as? Int { return Double(i) }
        if let n = self[key] as? NSNumber { return n.doubleValue }
        if let s = self[key] as? String, let d = Double(s) { return d }
        return fallback
    }

    func boolVal(_ key: String, default fallback: Bool = false) -> Bool {
        if let b = self[key] as? Bool { return b }
        if let n = self[key] as? NSNumber { return n.boolValue }
        return fallback
    }

    func dict(_ key: String) -> [String: Any] {
        (self[key] as? [String: Any]) ?? [:]
    }

    func dictArray(_ key: String) -> [[String: Any]] {
        (self[key] as? [[String: Any]]) ?? []
    }

    func stringArray(_ key: String) -> [String] {
        (self[key] as? [String]) ?? []
    }
}

/// Direct loopback HTTP client for the embedded Save Garage 1.69.1 Python engine.
@MainActor
final class SaveGarageAPIClient {
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 180
        self.session = URLSession(configuration: config)
    }

    private func makeURL(engine: EngineController, path: String, query: [URLQueryItem] = []) throws -> URL {
        guard let origin = engine.origin else {
            throw EngineError.message("The Save Garage engine is not running yet.")
        }
        let clean = path.hasPrefix("/") ? String(path.dropFirst()) : path
        var components = URLComponents(url: origin.appendingPathComponent(clean), resolvingAgainstBaseURL: false)
        if !query.isEmpty {
            components?.queryItems = query
        }
        guard let url = components?.url else {
            throw EngineError.message("Invalid engine URL for \(path)")
        }
        return url
    }

    func getJSON(engine: EngineController, path: String, query: [URLQueryItem] = []) async throws -> [String: Any] {
        let url = try makeURL(engine: engine, path: path, query: query)
        var request = URLRequest(url: url)
        request.setValue(engine.token, forHTTPHeaderField: "X-SaveGarage-Token")
        let (data, response) = try await session.data(for: request)
        return try decodeJSON(data: data, response: response)
    }

    func postJSON(engine: EngineController, path: String, body: [String: Any] = [:]) async throws -> [String: Any] {
        let url = try makeURL(engine: engine, path: path)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(engine.token, forHTTPHeaderField: "X-SaveGarage-Token")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await session.data(for: request)
        return try decodeJSON(data: data, response: response)
    }

    func postRaw(engine: EngineController, path: String, data: Data, query: [URLQueryItem] = [], extraHeaders: [String: String] = [:]) async throws -> [String: Any] {
        let url = try makeURL(engine: engine, path: path, query: query)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.setValue(engine.token, forHTTPHeaderField: "X-SaveGarage-Token")
        for (k, v) in extraHeaders {
            request.setValue(v, forHTTPHeaderField: k)
        }
        request.httpBody = data
        let (respData, response) = try await session.data(for: request)
        return try decodeJSON(data: respData, response: response)
    }

    func getRaw(engine: EngineController, path: String, query: [URLQueryItem] = []) async throws -> (Data, String?) {
        let url = try makeURL(engine: engine, path: path, query: query)
        var request = URLRequest(url: url)
        request.setValue(engine.token, forHTTPHeaderField: "X-SaveGarage-Token")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw EngineError.message("No response from the Save Garage engine.")
        }
        if !(200..<300).contains(http.statusCode) {
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                throw EngineError.message(Self.formatError(obj, status: http.statusCode))
            }
            throw EngineError.message("Engine returned HTTP \(http.statusCode).")
        }
        let disposition = http.value(forHTTPHeaderField: "Content-Disposition")
        let filename = Self.extractFilename(disposition)
        return (data, filename)
    }

    /// Poll /api/state until the active engine job finishes, reporting stage changes along the way.
    func waitForJob(engine: EngineController, onStage: @MainActor (String) -> Void) async throws -> [String: Any] {
        for _ in 0..<600 {
            let state = try await getJSON(engine: engine, path: "/api/state")
            let job = state.dict("job")
            let status = job.str("status")
            let stage = job.str("stage")
            if !stage.isEmpty {
                onStage(Self.friendlyStage(stage))
            }
            if status == "running" {
                try await Task.sleep(for: .milliseconds(300))
                continue
            }
            if status == "done" || status.isEmpty || status == "idle" {
                return state
            }
            let err = job.dict("error")
            let code = err.str("code")
            let detail = err.str("detail")
            if !detail.isEmpty && !code.isEmpty {
                throw EngineError.message("\(Self.friendlyError(code)): \(detail)")
            }
            if !code.isEmpty {
                throw EngineError.message(Self.friendlyError(code))
            }
            throw EngineError.message("The operation did not complete (status: \(status)).")
        }
        throw EngineError.message("Timed out waiting for the Save Garage engine.")
    }

    private func decodeJSON(data: Data, response: URLResponse) throws -> [String: Any] {
        guard let http = response as? HTTPURLResponse else {
            throw EngineError.message("No response from the Save Garage engine.")
        }
        let parsed = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if !(200..<300).contains(http.statusCode) {
            throw EngineError.message(Self.formatError(parsed, status: http.statusCode))
        }
        return parsed
    }

    static func formatError(_ obj: [String: Any], status: Int) -> String {
        let code = obj.str("error")
        let detail = obj.str("detail")
        if !code.isEmpty && !detail.isEmpty {
            return "\(friendlyError(code)): \(detail)"
        }
        if !code.isEmpty {
            return friendlyError(code)
        }
        return "Engine returned HTTP \(status)."
    }

    static func friendlyStage(_ stage: String) -> String {
        switch stage {
        case "xbox_signing_in": return "Signing in to Xbox Live..."
        case "xbox_discovering": return "Finding GTA VI on Xbox Cloud..."
        case "xbox_downloading": return "Downloading Xbox Cloud saves..."
        case "xbox_fetching_keys": return "Fetching Xbox save keys..."
        case "xbox_opening_editor": return "Decrypting Xbox saves..."
        case "xbox_editor_ready": return "Saves ready to edit"
        case "xbox_preparing": return "Encoding edited saves..."
        case "xbox_uploading": return "Uploading saves to Xbox Cloud..."
        case "xbox_verifying": return "Verifying cloud upload..."
        case "patching": return "Applying save edits..."
        case "restoring": return "Restoring original save..."
        default:
            return stage.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    static func friendlyError(_ code: String) -> String {
        switch code {
        case "xbox_ios_signin_required": return "Sign in with Microsoft first."
        case "xbox_ios_auth_failed": return "Xbox Live authentication failed."
        case "xbox_game_missing": return "GTA VI was not found on this Xbox account."
        case "xbox_no_story_saves": return "No GTA VI story saves were found in Xbox Cloud."
        case "xbox_keys_missing": return "Xbox save keys are not loaded yet."
        case "xbox_no_changes": return "No edited saves to send yet — save your edits first."
        case "xbox_confirm_needed": return "Confirmation is required before writing to Xbox Cloud."
        case "no_change": return "No changes were selected."
        case "busy": return "Another operation is currently running."
        case "xbox_relay_required": return "Windows Upload Relay needed."
        case "xbox_relay_unreachable": return "Windows Relay unreachable."
        case "xbox_relay_pin": return "Windows Relay PIN rejected."
        case "xbox_relay_broker": return "Windows Relay could not upload."
        case "xbox_relay_account": return "Windows Relay account mismatch."
        case "xbox_relay_bad_config": return "Check the relay settings."
        case "bad_slot": return "That save slot is no longer open."
        case "selection_changed": return "The open save changed — refresh and try again."
        default: return code.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    private static func extractFilename(_ disposition: String?) -> String? {
        guard let disposition else { return nil }
        let parts = disposition.split(separator: ";")
        for part in parts {
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            if trimmed.lowercased().hasPrefix("filename=") {
                return trimmed.dropFirst("filename=".count).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            }
        }
        return nil
    }
}
