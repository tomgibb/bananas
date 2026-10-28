import Foundation

/// Comic briefing — one idea per card, shown every Instant Action load.
enum IntroBriefing {
    static var cardCount: Int { cards.count }
    /// Body type — bump this to test size.
    static let bodySize: CGFloat = 36

    struct Card {
        var titleLines: [String]
        var body: [String]
    }

    static let cards: [Card] = [
        Card(
            titleLines: ["YOU ARE A", "BANANA"],
            body: [
                "You are a banana tank on a nameless moon.",
                "Click once to look. W drives. Mouse turns. Space shoots bananas.",
                "The yellow dot on the radar is home. If home falls, you lose.",
            ]
        ),
        Card(
            titleLines: ["FRIENDS"],
            body: [
                "You start with three citrus cruisers.",
                "Pick up scrap to build more — press V, then 4.",
                "When you have scrap, press B.",
                "Bag Bros guard home. The Bomb rams.",
                "Strawberries, raspberries, and cruisers fight with you.",
                "A mothership unlocks after bases 1–6. Park at home to bake faster.",
            ]
        ),
        Card(
            titleLines: ["BOSS THEM"],
            body: [
                "Press V. Pick a job. Your friends listen.",
                "1 — attack towers",
                "2 — attack enemy units",
                "3 — attack the main base",
                "4 — collect scrap",
                "5 — regroup",
            ]
        ),
        Card(
            titleLines: ["PRIZES"],
            body: [
                "Drive through the lunar objects.",
                "Some send you high. Some make you fast. Some turn you into a hot dog.",
                "Some shock you.",
                "Gold caves hide bigger prizes. Eject with E and walk in.",
            ]
        ),
        Card(
            titleLines: ["ENEMIES"],
            body: [
                "Each base is a mothership, gun towers, and fruit tanks.",
                "Power Towers throw a force field around the mothership.",
                "While they stand, the base is tough and the guns hit harder.",
                "Knock the Power Towers down first. Then the mothership can die.",
                "Each base is meaner than the last.",
            ]
        ),
        Card(
            titleLines: ["NINE ENEMY", "BASES"],
            body: [
                "8 are on the map. Beat them and the 9th appears.",
            ]
        ),
    ]

    static func card(at index: Int) -> Card {
        let clamped = min(max(index, 0), cards.count - 1)
        return cards[clamped]
    }

    static func footer(for index: Int) -> String {
        index >= cardCount - 1 ? "SPACE  PLAY    ESC  SKIP" : "SPACE  NEXT    ESC  SKIP"
    }
}
