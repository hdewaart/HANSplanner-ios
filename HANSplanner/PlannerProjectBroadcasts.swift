import Foundation
import OSLog

struct PlannerProjectBroadcastChange: Equatable {
    enum Action: String, Equatable {
        case created
        case updated
        case deleted
    }

    let projectID: Int
    let action: Action
}

private let projectRealtimeLogger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.hansplanner.ios",
    category: "ProjectRealtime"
)

func decodeProjectBroadcastChange(_ value: Any?) -> PlannerProjectBroadcastChange? {
    let payload: Any?
    if let string = value as? String, let data = string.data(using: .utf8) {
        payload = try? JSONSerialization.jsonObject(with: data)
    } else {
        payload = value
    }

    guard let object = payload as? [String: Any],
          let rawID = object["id"],
          let projectID = (rawID as? Int) ?? (rawID as? String).flatMap(Int.init),
          projectID > 0,
          let rawAction = object["action"] as? String,
          let action = PlannerProjectBroadcastChange.Action(rawValue: rawAction) else {
        return nil
    }
    return PlannerProjectBroadcastChange(projectID: projectID, action: action)
}

@MainActor
func listenForProjectChanges(
    url: URL,
    onChange: @escaping @MainActor (PlannerProjectBroadcastChange?) async -> Void
) async {
    var retryDelay: UInt64 = 2
    var hasCompletedInitialSubscription = false
    while !Task.isCancelled {
        do {
            try await listenOnProjectSocket(
                url: url,
                onSubscriptionSucceeded: {
                    if hasCompletedInitialSubscription {
                        await onChange(nil)
                    } else {
                        hasCompletedInitialSubscription = true
                    }
                },
                onEvent: { await onChange($0) }
            )
            retryDelay = 2
        } catch {
            guard !Task.isCancelled else { return }
            projectRealtimeLogger.warning(
                "Project realtime connection failed: \(error.localizedDescription, privacy: .public)"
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

@MainActor
private func listenOnProjectSocket(
    url: URL,
    onSubscriptionSucceeded: @escaping @MainActor () async -> Void,
    onEvent: @escaping @MainActor (PlannerProjectBroadcastChange?) async -> Void
) async throws {
    let socket = URLSession.shared.webSocketTask(with: url)
    socket.resume()
    defer { socket.cancel(with: .goingAway, reason: nil) }

    try await withTaskCancellationHandler {
        var isSubscribed = false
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
                projectRealtimeLogger.warning("Ignoring an invalid project realtime frame.")
                await onEvent(nil)
                continue
            }

            switch event {
            case "pusher:connection_established":
                guard !isSubscribed else { continue }
                try await sendPlannerRealtimeEvent(
                    "pusher:subscribe",
                    data: ["channel": "projects"],
                    on: socket
                )
                isSubscribed = true
            case "pusher_internal:subscription_succeeded":
                guard frame["channel"] as? String == "projects" else { continue }
                await onSubscriptionSucceeded()
            case "ProjectChanged":
                guard frame["channel"] as? String == "projects" else { continue }
                let change = decodeProjectBroadcastChange(frame["data"])
                if change == nil {
                    projectRealtimeLogger.warning("Received an invalid ProjectChanged payload.")
                }
                await onEvent(change)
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
