import Foundation

/// Lightweight HTTP client for the LegionIO daemon REST API.
/// All methods are nonisolated and safe to call from any context.
enum DaemonAPI {
    struct Response {
        let data: Any?
        let statusCode: Int?

        var ok: Bool { statusCode == 200 }
    }

    private static var baseURL: String {
        "http://localhost:\(ServiceManager.daemonPort)"
    }

    // MARK: - Public Methods

    static func get(_ path: String, query: [String: String]? = nil) async -> Response {
        guard var components = URLComponents(string: baseURL) else { return Response(data: nil, statusCode: nil) }
        components.percentEncodedPath = path
        if let query, !query.isEmpty {
            components.queryItems = query
                .sorted { $0.key < $1.key }
                .map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = components.url else { return Response(data: nil, statusCode: nil) }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "GET"
        return await perform(request)
    }

    static func post(_ path: String, body: [String: Any]? = nil) async -> Response {
        guard let url = URL(string: "\(baseURL)\(path)") else { return Response(data: nil, statusCode: nil) }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let body {
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        return await perform(request)
    }

    static func put(_ path: String, body: [String: Any]) async -> Response {
        guard let url = URL(string: "\(baseURL)\(path)") else { return Response(data: nil, statusCode: nil) }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        return await perform(request)
    }

    static func patch(_ path: String, body: [String: Any]) async -> Response {
        guard let url = URL(string: "\(baseURL)\(path)") else { return Response(data: nil, statusCode: nil) }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        return await perform(request)
    }

    // MARK: - Response Handling

    static func perform(_ request: URLRequest, session: URLSession = .shared) async -> Response {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return Response(data: nil, statusCode: nil)
            }
            let json = try? JSONSerialization.jsonObject(with: data)
            if let dict = json as? [String: Any] {
                // Preserve error bodies too: GAIA reports started=false with HTTP 503.
                return Response(data: dict["data"] ?? dict, statusCode: http.statusCode)
            }
            if let array = json as? [[String: Any]] {
                return Response(data: array, statusCode: http.statusCode)
            }
            return Response(data: nil, statusCode: http.statusCode)
        } catch {
            return Response(data: nil, statusCode: nil)
        }
    }
}
