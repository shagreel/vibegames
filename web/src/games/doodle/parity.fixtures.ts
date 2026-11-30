export const SWIFT_DRAWS = {
  1: ["fountain", "pear", "ogre", "parrot", "flamingo", "potato", "dig", "hill", "umbrella", "salad", "badger", "washing machine", "llama", "tunnel", "swan"],
  42: ["cherry", "tent", "hat", "mirror", "bee", "cook", "apple", "waffle", "table", "bucket", "compass", "hawk", "hill", "meadow", "box"],
  1234: ["needle", "knife", "helicopter", "pencil", "sock", "purse", "bat", "ice cream", "wizard", "muffin", "snowman", "book", "sushi", "fridge", "queen"],
} as const;

export const SWIFT_PLAN = {
  order: [2, 10, 3, 0, 13, 5, 11, 14, 9, 6, 7, 12, 1, 4, 8],
  artists: {
    0: {"aaaa1111": "bbbb2222", "bbbb2222": "dddd4444", "cccc3333": "aaaa1111", "dddd4444": "cccc3333"},
    1: {"aaaa1111": "cccc3333", "bbbb2222": "dddd4444", "cccc3333": "bbbb2222", "dddd4444": "aaaa1111"},
    2: {"aaaa1111": "bbbb2222", "bbbb2222": "cccc3333", "cccc3333": "dddd4444", "dddd4444": "aaaa1111"},
    3: {"aaaa1111": "bbbb2222", "bbbb2222": "cccc3333", "cccc3333": "dddd4444", "dddd4444": "aaaa1111"},
    4: {"aaaa1111": "bbbb2222", "bbbb2222": "aaaa1111", "cccc3333": "dddd4444", "dddd4444": "cccc3333"},
    5: {"aaaa1111": "dddd4444", "bbbb2222": "aaaa1111", "cccc3333": "bbbb2222", "dddd4444": "cccc3333"},
    6: {"aaaa1111": "dddd4444", "bbbb2222": "cccc3333", "cccc3333": "bbbb2222", "dddd4444": "aaaa1111"},
    7: {"aaaa1111": "bbbb2222", "bbbb2222": "cccc3333", "cccc3333": "dddd4444", "dddd4444": "aaaa1111"},
    8: {"aaaa1111": "dddd4444", "bbbb2222": "cccc3333", "cccc3333": "aaaa1111", "dddd4444": "bbbb2222"},
    9: {"aaaa1111": "cccc3333", "bbbb2222": "dddd4444", "cccc3333": "aaaa1111", "dddd4444": "bbbb2222"},
    10: {"aaaa1111": "bbbb2222", "bbbb2222": "dddd4444", "cccc3333": "aaaa1111", "dddd4444": "cccc3333"},
    11: {"aaaa1111": "bbbb2222", "bbbb2222": "cccc3333", "cccc3333": "dddd4444", "dddd4444": "aaaa1111"},
    12: {"aaaa1111": "dddd4444", "bbbb2222": "aaaa1111", "cccc3333": "bbbb2222", "dddd4444": "cccc3333"},
    13: {"aaaa1111": "cccc3333", "bbbb2222": "dddd4444", "cccc3333": "aaaa1111", "dddd4444": "bbbb2222"},
    14: {"aaaa1111": "dddd4444", "bbbb2222": "aaaa1111", "cccc3333": "bbbb2222", "dddd4444": "cccc3333"},
  },
  words: ["egg", "penguin", "dance", "cactus", "ladder", "donut", "package", "thread", "valley", "well", "tunnel", "coconut", "broccoli", "rooster", "mountain"],
  players: ["aaaa1111", "bbbb2222", "cccc3333", "dddd4444"],
} as const;
