import Foundation
import OSLog

enum PlannerCalendarRealtimeConfiguration {
    static let publicClientKey = "z1xoue4fjgglvsrjdnp8"

    static func webSocketURL(
        apiBaseURL: URL,
        info: [String: Any],
        defaultHost: String
    ) -> URL? {
        let isDefaultAPI = apiBaseURL.scheme == "https"
            && apiBaseURL.host?.lowercased() == defaultHost
            && (apiBaseURL.path.isEmpty || apiBaseURL.path == "/")
            && apiBaseURL.query == nil
        let configuredHost = info["PLANNER_REVERB_HOST"] as? String
        let host = configuredHost ?? (isDefaultAPI ? defaultHost : "")
        guard !host.isEmpty else { return nil }
        guard host.range(of: #"^[A-Za-z0-9.-]+$"#, options: .regularExpression) != nil else {
            return nil
        }

        let configuredKey = info["PLANNER_REVERB_KEY"] as? String
        let key = configuredKey ?? (isDefaultAPI && host == defaultHost ? publicClientKey : "")
        guard key.range(of: #"^[A-Za-z0-9_-]+$"#, options: .regularExpression) != nil else {
            return nil
        }

        let port: Int
        if let configuredPort = info["PLANNER_REVERB_PORT"] {
            if let value = configuredPort as? Int {
                port = value
            } else if let value = configuredPort as? String, let parsed = Int(value) {
                port = parsed
            } else {
                return nil
            }
        } else {
            port = 443
        }
        guard (1...65_535).contains(port) else { return nil }

        var components = URLComponents()
        components.scheme = "wss"
        components.host = host
        components.port = port
        components.path = "/app/\(key)"
        components.queryItems = [
            URLQueryItem(name: "protocol", value: "7"),
            URLQueryItem(name: "client", value: "js"),
            URLQueryItem(name: "version", value: "8.4.0"),
            URLQueryItem(name: "flash", value: "false")
        ]
        return components.url
    }

    static func currentURL() -> URL? {
#if DEBUG
        let defaultHost = "dev.hansplanner.com"
#else
        let defaultHost = "hansplanner.com"
#endif
        return webSocketURL(
            apiBaseURL: PlannerAPI.baseURL,
            info: Bundle.main.infoDictionary ?? [:],
            defaultHost: defaultHost
        )
    }
}

private let calendarRealtimeLogger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.hansplanner.ios",
    category: "CalendarRealtime"
)

func listenForCalendarChanges(
    url: URL,
    invalidate: @escaping @MainActor () -> Void
) async {
    var retryDelay: UInt64 = 2
    while !Task.isCancelled {
        do {
            try await listenOnCalendarSocket(url: url, invalidate: invalidate)
            retryDelay = 2
        } catch {
            guard !Task.isCancelled else { return }
            calendarRealtimeLogger.warning(
                "Calendar realtime connection failed: \(error.localizedDescription, privacy: .public)"
            )
            do {
                try await Task.sleep(nanoseconds: retryDelay * 1_000_000_000)
            } catch {
                return
            }
            retryDelay = min(retryDelay * 2, 30)
        }
    }
}

private func listenOnCalendarSocket(
    url: URL,
    invalidate: @escaping @MainActor () -> Void
) async throws {
    let socket = URLSession.shared.webSocketTask(with: url)
    socket.resume()
    defer { socket.cancel(with: .goingAway, reason: nil) }

    try await withTaskCancellationHandler {
        var subscribed = false
        while !Task.isCancelled {
            let message = try await socket.receive()
            let data: Data
            switch message {
            case let .string(value):
                data = Data(value.utf8)
            case let .data(value):
                data = value
            @unknown default:
                continue
            }

            guard let frame = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let event = frame["event"] as? String else {
                calendarRealtimeLogger.warning("Ignoring an invalid Calendar realtime frame.")
                continue
            }

            switch event {
            case "pusher:connection_established":
                guard !subscribed else { continue }
                try await sendPlannerRealtimeEvent(
                    "pusher:subscribe",
                    data: ["channel": "calendar"],
                    on: socket
                )
                subscribed = true
            case "pusher_internal:subscription_succeeded", "CalendarEventChanged":
                await invalidate()
            case "pusher:ping":
                try await sendPlannerRealtimeEvent("pusher:pong", data: [:], on: socket)
            case "pusher:error":
                throw URLError(.cannotConnectToHost)
            default:
                continue
            }
        }
    } onCancel: {
        socket.cancel(with: .goingAway, reason: nil)
    }
}

func sendPlannerRealtimeEvent(
    _ event: String,
    data: [String: String],
    on socket: URLSessionWebSocketTask
) async throws {
    let payload: [String: Any] = ["event": event, "data": data]
    let encoded = try JSONSerialization.data(withJSONObject: payload)
    try await socket.send(.string(String(decoding: encoded, as: UTF8.self)))
}
