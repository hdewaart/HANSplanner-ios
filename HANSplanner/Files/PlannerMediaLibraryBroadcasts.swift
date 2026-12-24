import Foundation
import OSLog

struct PlannerMediaLibraryItemsChange {
    let action: String
    let itemIDs: Set<Int>
}

func mergeChangedMediaLibraryVersions(
    current: [PlannerMediaLibraryVersion],
    refreshed: [PlannerMediaLibraryVersion],
    changedIDs: Set<Int>
) -> [PlannerMediaLibraryVersion] {
    let refreshedIDs = Set(refreshed.map(\.id))
    let currentByID = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
    let merged = refreshed.compactMap { version in
        changedIDs.contains(version.id) ? version : currentByID[version.id]
    }
    let unchangedVersions = current.filter {
        !refreshedIDs.contains($0.id) && !changedIDs.contains($0.id)
    }
    return merged + unchangedVersions
}

private let mediaLibraryRealtimeLogger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.hansplanner.ios",
    category: "MediaLibraryRealtime"
)

@MainActor
func listenForMediaLibraryChanges(
    url: URL,
    api: PlannerAPI,
    session: PlannerSession,
    companyID: Int,
    invalidate: @escaping @MainActor () -> Void,
    onItemsChanged: @escaping @MainActor (PlannerMediaLibraryItemsChange) -> Void
) async {
    var retryDelay: UInt64 = 2
    while !Task.isCancelled {
        do {
            try await listenOnMediaLibrarySocket(
                url: url,
                api: api,
                session: session,
                companyID: companyID,
                invalidate: invalidate,
                onItemsChanged: onItemsChanged
            )
            retryDelay = 2
        } catch {
            guard !Task.isCancelled else { return }
            mediaLibraryRealtimeLogger.warning(
                "File Library realtime connection failed: \(error.localizedDescription, privacy: .public)"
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
private func listenOnMediaLibrarySocket(
    url: URL,
    api: PlannerAPI,
    session: PlannerSession,
    companyID: Int,
    invalidate: @escaping @MainActor () -> Void,
    onItemsChanged: @escaping @MainActor (PlannerMediaLibraryItemsChange) -> Void
) async throws {
    let socket = URLSession.shared.webSocketTask(with: url)
    socket.resume()
    defer { socket.cancel(with: .goingAway, reason: nil) }

    let channelName = "private-media-library.\(companyID)"
    let itemEvents = Set([
        "MediaLibraryItemsChanged",
        "MediaLibraryFoldersChanged",
        "MediaLibraryItemUpdated"
    ])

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
                mediaLibraryRealtimeLogger.warning("Ignoring an invalid File Library realtime frame.")
                continue
            }

            switch event {
            case "pusher:connection_established":
                guard !isSubscribed else { continue }
                guard let connectionData = realtimeObject(frame["data"]),
                      let socketID = connectionData["socket_id"] as? String else {
                    throw URLError(.cannotParseResponse)
                }
                let authorization = try await api.authorizeBroadcastChannel(
                    session: session,
                    companyID: companyID,
                    channelName: channelName,
                    socketID: socketID
                )
                try await sendPlannerRealtimeEvent(
                    "pusher:subscribe",
                    data: [
                        "channel": channelName,
                        "auth": authorization
                    ],
                    on: socket
                )
                isSubscribed = true
            case "pusher_internal:subscription_succeeded":
                guard frame["channel"] as? String == channelName else { continue }
                invalidate()
            case "pusher:ping":
                try await sendPlannerRealtimeEvent("pusher:pong", data: [:], on: socket)
            case "pusher:error", "pusher:subscription_error":
                throw URLError(.cannotConnectToHost)
            case "MediaLibraryItemUpdated":
                guard frame["channel"] as? String == channelName else {
                    continue
                }
                guard let payload = realtimeObject(frame["data"]),
                      let itemID = (payload["id"] as? NSNumber)?.intValue,
                      itemID > 0 else {
                    invalidate()
                    continue
                }
                onItemsChanged(
                    PlannerMediaLibraryItemsChange(action: "updated", itemIDs: [itemID])
                )
            default:
                guard itemEvents.contains(event),
                      frame["channel"] as? String == channelName else {
                    continue
                }
                if event == "MediaLibraryItemsChanged",
                   let payload = realtimeObject(frame["data"]),
                   let action = payload["action"] as? String,
                   let rawItemIDs = payload["ids"] as? [NSNumber] {
                    let itemIDs = Set(rawItemIDs.map(\.intValue).filter { $0 > 0 })
                    guard !itemIDs.isEmpty else {
                        invalidate()
                        continue
                    }
                    onItemsChanged(
                        PlannerMediaLibraryItemsChange(action: action, itemIDs: itemIDs)
                    )
                } else {
                    invalidate()
                }
            }
        }
    } onCancel: {
        socket.cancel(with: .goingAway, reason: nil)
    }
}

private func realtimeObject(_ value: Any?) -> [String: Any]? {
    if let object = value as? [String: Any] {
        return object
    }
    guard let string = value as? String,
          let data = string.data(using: .utf8) else {
        return nil
    }
    return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
}
