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
        "ghost", "vampire", "zombie", "wizard", "witch", "pirate", "astronaut",

        // More animals
        "camel", "koala", "panda", "kangaroo", "hippo", "rhino", "cheetah",
        "zebra", "squirrel", "hedgehog", "badger", "otter", "seal", "dolphin",
        "octopus", "crab", "lobster", "jellyfish", "starfish", "seahorse",
        "parrot", "flamingo", "peacock", "swan", "goose", "turkey", "rooster",
        "goat", "donkey", "llama", "hamster", "goldfish", "ant", "ladybug",
        "beetle", "grasshopper", "dragonfly", "caterpillar", "worm", "bat",
        "eagle", "hawk",

        // More places
        "river", "lake", "ocean", "forest", "desert", "cave", "cliff", "hill",
        "valley", "meadow", "field", "path", "road", "tunnel", "pier", "harbor",
        "tower", "church", "well", "fountain", "statue", "pyramid", "temple",
        "igloo", "cabin", "hut", "barn",

        // More things around the house
        "spoon", "fork", "knife", "plate", "bowl", "cup", "kettle", "toaster",
        "oven", "fridge", "washing machine", "vacuum", "broom", "mop", "bucket",
        "soap", "towel", "pillow", "blanket", "bed", "sofa", "stool", "shelf",
        "drawer", "wardrobe", "painting", "frame", "poster", "calendar",
        "envelope", "stamp", "package", "box", "basket", "backpack", "suitcase",
        "wallet", "purse", "raincoat", "boot", "sandal", "glove", "scarf",
        "belt", "tie", "shirt", "dress", "trousers", "sock", "button", "needle",
        "thread",

        // More food
        "orange", "lemon", "cherry", "grape", "pear", "peach", "pineapple",
        "coconut", "avocado", "tomato", "potato", "onion", "garlic", "pepper",
        "corn", "sandwich", "burger", "hot dog", "taco", "sushi", "noodle",
        "soup", "salad", "pancake", "waffle", "muffin", "cupcake", "chocolate",
        "candy", "honey", "jam", "cereal",

        // Actions
        "jump", "run", "swim", "dance", "sleep", "laugh", "cry", "wave", "climb",
        "kick", "throw", "catch", "read", "write", "sing", "cook", "drive",
        "fly", "dig", "paint", "build", "skate", "ski", "surf", "camp", "hike",

        // More transport
        "truck", "van", "taxi", "ambulance", "fire truck", "police car",
        "motorcycle", "sailboat", "canoe", "kayak", "ferry", "spaceship",
        "satellite", "ufo",

        // More people
        "cowboy", "ninja", "knight", "king", "queen", "princess", "prince",
        "fairy", "genie", "troll", "ogre", "elf", "gnome", "superhero", "clown",
        "chef", "doctor", "teacher", "farmer", "artist", "singer"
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

    /// A fresh seed whose words have not been drawn recently.
    ///
    /// Only the seed is shared with the room; every device still derives the
    /// word order from it, so the round does not need to store a word list.
    /// The host is the only caller. If the bank were ever too small to avoid
    /// every recent word, the seed with the fewest repeats wins rather than
    /// looping forever.
    static func seed(avoiding recent: [String]) -> UInt32 {
        let blocked = Set(recent)
        guard !blocked.isEmpty else { return randomSeed() }

        var bestSeed = randomSeed()
        var fewestRepeats = Int.max

        for _ in 0..<256 {
            let candidate = randomSeed()
            let repeats = draw(seed: candidate).reduce(into: 0) { count, word in
                if blocked.contains(word) { count += 1 }
            }
            if repeats == 0 { return candidate }
            if repeats < fewestRepeats {
                fewestRepeats = repeats
                bestSeed = candidate
            }
        }

        return bestSeed
    }

    private static func randomSeed() -> UInt32 {
        UInt32.random(in: 0...UInt32.max)
    }

    /// Words that a table would accept for another word in this bank. These
    /// are synonyms, not categories: "bike" is a bicycle, but "fruit" is not an
    /// apple.
    private static let aliases: [String: [String]] = [
        "bicycle": ["bike", "cycle"],
        "plane": ["airplane", "aeroplane", "aircraft"],
        "boat": ["ship"],
        "car": ["automobile"],
        "phone": ["telephone", "mobile phone", "cellphone"],
        "glasses": ["spectacles", "eyeglasses"],
        "gift": ["present"],
        "house": ["home"],
        "teddy bear": ["teddy"],
        "magnifying glass": ["magnifier"],

        // Short forms. The note was "abbreviations should work as a valid
        // guess": somebody drawing a dinosaur should not lose the point to
        // "dino", which is how the word is said out loud.
        "dinosaur": ["dino"],
        "helicopter": ["heli", "chopper"],
        "submarine": ["sub"],
        "skateboard": ["skate", "board"],
        "telescope": ["scope"],
        "lollipop": ["lolly"],
        "watermelon": ["melon"],
        "strawberry": ["berry"],
        "broccoli": ["broc"],
        "headphones": ["headphone", "earphones"],
        "snowflake": ["flake"],
        "mushroom": ["shroom"],
        "jellyfish": ["jelly"],
        "windmill": ["mill"],
        "campfire": ["camp"],
        "hot air balloon": ["blimp"],
    ]

    /// What a typed guess is compared as.
    ///
    /// Case, punctuation and spacing are not the game. "Ice cream",
    /// "ice-cream" and "icecream" are the same drawing; a player who has the
    /// right word should not lose the point to a keyboard.
    static func normalise(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private static let normalisedBank: Set<String> = Set(all.map(normalise))

    /// The accepted spellings and synonyms for an answer.
    static func acceptedAnswers(for answer: String) -> Set<String> {
        var accepted: Set<String> = [normalise(answer)]
        for alias in aliases[answer] ?? [] {
            accepted.insert(normalise(alias))
        }
        for value in accepted {
            accepted.formUnion(pluralForms(of: value))
        }
        return accepted
    }

    /// Every word and alias in the bank, so a near-miss that is actually a
    /// different word ("house" for "horse") is not accepted as a typo.
    private static let knownAnswers: Set<String> = {
        var known = normalisedBank
        for word in all {
            known.formUnion(pluralForms(of: normalise(word)))
        }
        for (word, values) in aliases {
            known.insert(normalise(word))
            for value in values {
                known.insert(normalise(value))
                known.formUnion(pluralForms(of: normalise(value)))
            }
        }
        return known
    }()

    /// A correct answer also allows simple typing mistakes.
    ///
    /// The threshold is deliberately small, and a guess that is exactly another
    /// bank word is refused first. It should accept "bycicle" for bicycle, not
    /// "train" for rain or "fruit" for apple.
    static func matches(_ guess: String, _ answer: String) -> Bool {
        let typed = normalise(guess)
        guard !typed.isEmpty else { return false }

        let accepted = acceptedAnswers(for: answer)
        if accepted.contains(typed) { return true }
        if knownAnswers.contains(typed) { return false }

        // An abbreviation: the start of a long word, which is how people say
        // them ("dino", "broc", "skel"). Four letters is enough to mean
        // something and short enough to be how somebody speaks; a shorter
        // guess could be anything, and a guess that is another word in the
        // bank has already been refused above.
        if typed.count >= 4, accepted.contains(where: { $0.count >= 6 && $0.hasPrefix(typed) }) {
            return true
        }

        guard typed.count >= 5 else { return false }

        for candidate in accepted {
            guard let first = typed.first, first == candidate.first else { continue }
            let longest = max(typed.count, candidate.count)
            let limit = longest >= 7 ? 2 : 1
            guard abs(typed.count - candidate.count) <= limit else { continue }
            if editDistance(typed, candidate) <= limit { return true }
        }
        return false
    }

    private static func pluralForms(of word: String) -> Set<String> {
        guard !word.isEmpty else { return [] }
        var forms: Set<String> = [word + "s"]
        if word.hasSuffix("s") || word.hasSuffix("x")
            || word.hasSuffix("ch") || word.hasSuffix("sh") {
            forms.insert(word + "es")
        }
        if word.hasSuffix("y"), word.count > 1 {
            let vowels: Set<Character> = ["a", "e", "i", "o", "u"]
            if let before = word.dropLast().last, !vowels.contains(before) {
                forms.insert(String(word.dropLast()) + "ies")
            }
        }
        return forms
    }

    /// Damerau-Levenshtein, so a swapped pair of letters is one mistake rather
    /// than two — "bicylce" is a very ordinary typo for bicycle.
    private static func editDistance(_ first: String, _ second: String) -> Int {
        let a = Array(first)
        let b = Array(second)
        var distance = Array(repeating: Array(repeating: 0, count: b.count + 1),
                             count: a.count + 1)
        for i in 0...a.count { distance[i][0] = i }
        for j in 0...b.count { distance[0][j] = j }

        for i in 1...max(1, a.count) where i <= a.count {
            for j in 1...max(1, b.count) where j <= b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                distance[i][j] = min(
                    distance[i - 1][j] + 1,
                    distance[i][j - 1] + 1,
                    distance[i - 1][j - 1] + cost
                )
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] {
                    distance[i][j] = min(distance[i][j], distance[i - 2][j - 2] + 1)
                }
            }
        }
        return distance[a.count][b.count]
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

/// How a stored drawing is encoded.
///
/// PencilKit was the only format before web Doodle. New drawings are PNG so a
/// browser and a phone can show the same picture; the format is detected from
/// the bytes so the database rules did not need a new field.
enum DoodleDrawingFormat: String, Equatable {
    case pencilKit = "pk"
    case png = "png"

    init(raw: String?) {
        self = DoodleDrawingFormat(rawValue: raw ?? "") ?? .pencilKit
    }

    /// The first bytes of a PNG, in the base64 the database stores.
    ///
    /// The format is not written as a field: the live database rules predate web
    /// Doodle and reject an unknown field. Detecting the picture by its signature
    /// keeps new PNGs writable without a rules deployment, and old PencilKit
    /// records still read as PencilKit.
    static func detect(_ data: Data) -> DoodleDrawingFormat {
        data.starts(with: [0x89, 0x50, 0x4E, 0x47]) ? .png : .pencilKit
    }
}

/// One word's drawing, with the canvas size it was made on.
struct DoodleDrawing: Equatable {
    let data: Data
    let width: Double
    let height: Double
    var format: DoodleDrawingFormat = .pencilKit
}

/// A guess as stored in the room.
struct DoodleGuess: Equatable {
    let text: String
    let artist: String
    let createdAt: Int
}
