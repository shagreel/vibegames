import Foundation

/// The words Vibe Doodle asks people to draw.
///
/// Simple nouns and a few actions, chosen so that a short sketch can
/// communicate one: a shape, an animal, a thing on a table. Nothing abstract,
/// nothing that needs a caption, and nothing longer than a short phrase.
///
/// The list is deliberately much larger than the fifteen a round uses. Every
/// round draws from the whole bank, so the same three words do not come round
/// every evening.
enum DoodleWords {

    static let all: [String] = [
        // Animals
        "dog", "cat", "fish", "bird", "owl", "fox", "bear", "lion", "tiger",
        "elephant", "giraffe", "monkey", "penguin", "whale", "shark", "spider",
        "butterfly", "bee", "snail", "turtle", "frog", "duck", "horse", "cow",
        "pig", "sheep", "rabbit", "mouse", "dragon", "dinosaur", "unicorn",
        "mermaid", "robot", "alien",

        // Outside
        "house", "castle", "tree", "flower", "cactus", "mushroom", "sun", "moon",
        "star", "cloud", "rainbow", "snowman", "snowflake", "fire", "volcano",
        "mountain", "beach", "island", "waterfall", "lighthouse", "windmill",
        "bridge", "tent", "campfire", "garden", "fence", "door", "window",
        "stairs", "ladder",

        // Travel
        "boat", "car", "train", "plane", "rocket", "bicycle", "bus", "tractor",
        "helicopter", "submarine", "hot air balloon", "skateboard", "scooter",
        "anchor", "map", "compass", "telescope",

        // Food
        "apple", "banana", "pizza", "cake", "ice cream", "donut", "cookie",
        "coffee", "teapot", "cheese", "egg", "bread", "popcorn", "lollipop",
        "watermelon", "strawberry", "carrot", "broccoli",

        // Things
        "hat", "shoe", "glasses", "crown", "key", "clock", "umbrella", "camera",
        "phone", "book", "pencil", "scissors", "toothbrush", "guitar", "drum",
        "trumpet", "headphones", "balloon", "kite", "teddy bear", "gift",
        "candle", "lamp", "mirror", "chair", "table", "sword", "shield",
        "treasure", "skull", "magnifying glass",

        // Characters and stories
        "ghost", "vampire", "zombie", "wizard", "witch", "pirate", "astronaut"
    ]

    /// Fifteen words, in the order everybody draws them.
    ///
    /// One seed, one order: every device in the room must draw the same words in
    /// the same drawing slots, or the drawings being guessed later would not
    /// line up with the answers.
    static func draw(seed: UInt32, count: Int = DoodleRules.wordCount) -> [String] {
        guard count > 0 else { return [] }
        var generator = SeededGenerator(seed: seed)
        var pool = all
        pool.shuffle(using: &generator)
        return Array(pool.prefix(min(count, pool.count)))
    }

    /// What a typed guess is compared as.
    ///
    /// Case, punctuation and spacing are not the game. "Ice cream",
    /// "ice-cream" and "icecream" are the same drawing; a player who has the
    /// right word should not lose the point to a keyboard.
    static func normalise(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    static func matches(_ guess: String, _ answer: String) -> Bool {
        let typed = normalise(guess)
        return !typed.isEmpty && typed == normalise(answer)
    }
}

/// The clock of one drawing round.
///
/// A drawing window of three, four or five seconds, then one second with the
/// canvas locked, then the next word. Four seconds is the default. Pure
/// arithmetic so the boundaries can be tested without waiting a whole round.
enum DoodleRules {
    static let wordCount = 15
    static let defaultDrawSeconds = 4
    static let allowedDrawSeconds = [3, 4, 5]
    static let pauseSeconds: TimeInterval = 1

    /// A stored value the app does not recognise falls back to the default
    /// rather than producing a clock with no sensible window.
    static func sanitisedDrawSeconds(_ seconds: Int) -> Int {
        allowedDrawSeconds.contains(seconds) ? seconds : defaultDrawSeconds
    }

    static func cycleSeconds(_ drawSeconds: Int) -> TimeInterval {
        Double(sanitisedDrawSeconds(drawSeconds)) + pauseSeconds
    }

    static func totalSeconds(_ drawSeconds: Int) -> TimeInterval {
        cycleSeconds(drawSeconds) * Double(wordCount)
    }
}

/// Where the drawing clock is at a moment.
enum DoodleMoment: Equatable {
    case before
    case drawing(word: Int, remaining: TimeInterval)
    case pause(word: Int, nextIn: TimeInterval)
    case finished
}

extension DoodleRules {
    static func moment(at elapsed: TimeInterval,
                       drawSeconds: Int = defaultDrawSeconds) -> DoodleMoment {
        let drawSeconds = TimeInterval(sanitisedDrawSeconds(drawSeconds))
        let cycle = cycleSeconds(Int(drawSeconds))

        guard elapsed >= 0 else { return .before }
        guard elapsed < totalSeconds(Int(drawSeconds)) else { return .finished }

        let word = min(wordCount - 1, Int(elapsed / cycle))
        let within = elapsed - Double(word) * cycle

        if within < drawSeconds {
            return .drawing(word: word, remaining: drawSeconds - within)
        }
        return .pause(word: word, nextIn: cycle - within)
    }
}

/// A phase of the room, as the database spells it.
enum DoodlePhase: String, Equatable {
    case lobby
    case drawing
    case guessing

    init(raw: String?) {
        self = DoodlePhase(rawValue: raw ?? "") ?? .lobby
    }
}

/// A room's roster entry.
struct DoodlePlayer: Identifiable, Equatable {
    let id: String
    var name: String
}

/// One word's drawing, with the canvas size it was made on.
struct DoodleDrawing: Equatable {
    let data: Data
    let width: Double
    let height: Double
}

/// A guess as stored in the room.
struct DoodleGuess: Equatable {
    let text: String
    let artist: String
    let createdAt: Int
}
