import Foundation

/// The drawings this phone made for a room, on disk.
///
/// A drawing has two homes. The room's copy — `drawings/{shortID}/{word}` in the
/// database — is what everybody else guesses from, and it is sent over the
/// network, which means it can be slow, queued, or refused. This is the player's
/// own copy, written the moment the word ends, so no connection problem can lose
/// a picture somebody just drew.
///
/// It is also what the finish path retries from: the room is told this player is
/// done as soon as the words are captured, and the uploads catch up afterwards
/// from here. A file is deleted once the room has the drawing.
///
/// Deliberately dumb: one JSON file per word, under Application Support, in a
/// folder per room. It is the player's device, the room lasts an evening, and
/// the whole point is that this cannot be the part that fails.
struct DoodleDrawingStore {
    private let root: URL

    init(root: URL? = nil) {
        if let root {
            self.root = root
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory,
                                                   in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.root = support.appendingPathComponent("VibeDoodleDrawings", isDirectory: true)
        }
    }

    private func folder(for gameID: String) -> URL {
        root.appendingPathComponent(gameID, isDirectory: true)
    }

    private func file(for gameID: String, word: Int) -> URL {
        folder(for: gameID).appendingPathComponent("\(word).json")
    }

    /// Writes the drawing, replacing any earlier one for the word.
    func save(_ drawing: DoodleDrawing, gameID: String, word: Int) {
        let folder = folder(for: gameID)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let object: [String: Any] = [
            "data": drawing.data.base64EncodedString(),
            "width": drawing.width,
            "height": drawing.height,
            "format": drawing.format.rawValue,
        ]
        guard let json = try? JSONSerialization.data(withJSONObject: object) else { return }
        try? json.write(to: file(for: gameID, word: word), options: .atomic)
    }

    func load(gameID: String, word: Int) -> DoodleDrawing? {
        guard let json = try? Data(contentsOf: file(for: gameID, word: word)),
              let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let encoded = object["data"] as? String,
              let data = Data(base64Encoded: encoded) else { return nil }
        return DoodleDrawing(data: data,
                             width: (object["width"] as? NSNumber)?.doubleValue ?? 0,
                             height: (object["height"] as? NSNumber)?.doubleValue ?? 0,
                             format: DoodleDrawingFormat(raw: object["format"] as? String))
    }

    /// Every word still waiting to reach the room.
    func pending(gameID: String) -> [Int: DoodleDrawing] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder(for: gameID),
                                                                  includingPropertiesForKeys: nil))
            ?? []
        var drawings: [Int: DoodleDrawing] = [:]
        for url in files where url.pathExtension == "json" {
            guard let word = Int(url.deletingPathExtension().lastPathComponent),
                  let drawing = load(gameID: gameID, word: word) else { continue }
            drawings[word] = drawing
        }
        return drawings
    }

    func delete(gameID: String, word: Int) {
        try? FileManager.default.removeItem(at: file(for: gameID, word: word))
    }

    /// The room is over for this player: nothing here is worth keeping.
    func clear(gameID: String) {
        try? FileManager.default.removeItem(at: folder(for: gameID))
    }
}
