import Foundation
import ShazamKit

/// "What's playing around me?" — identifies songs through the microphone.
@Observable @MainActor
final class ShazamModel {
    struct Song: Equatable {
        var title: String
        var artist: String
        var artworkURL: URL?
        var appleMusicURL: URL?
    }

    enum State: Equatable { case idle, listening, found(Song), notFound, failed(String) }

    var state: State = .idle
    @ObservationIgnored private var session: SHManagedSession?
    @ObservationIgnored var onResult: (Bool) -> Void = { _ in }

    var isListening: Bool { state == .listening }

    func toggle() {
        if isListening {
            session?.cancel()
            session = nil
            state = .idle
        } else {
            Task { await recognize() }
        }
    }

    private func recognize() async {
        state = .listening
        let s = SHManagedSession()
        session = s
        let result = await s.result()
        guard state == .listening else { return }
        session = nil
        switch result {
        case .match(let match):
            if let item = match.mediaItems.first {
                state = .found(Song(title: item.title ?? "?", artist: item.artist ?? "",
                                    artworkURL: item.artworkURL, appleMusicURL: item.appleMusicURL))
                onResult(true)
            } else {
                state = .notFound; onResult(false)
            }
        case .noMatch:
            state = .notFound; onResult(false)
        case .error(let error, _):
            state = .failed(error.localizedDescription); onResult(false)
        @unknown default:
            state = .notFound
        }
    }
}
