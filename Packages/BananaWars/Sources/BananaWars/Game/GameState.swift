import Foundation

/// Bottom-panel narrative. `bad` draws in red (mugging, theft, other losses).
struct MarqueeLine: Equatable {
    var text: String
    var bad: Bool

    init(_ text: String, bad: Bool = false) {
        self.text = text
        self.bad = bad
    }

    static func bad(_ text: String) -> MarqueeLine {
        MarqueeLine(text, bad: true)
    }
}

extension MarqueeLine: ExpressibleByStringLiteral {
    init(stringLiteral value: String) {
        self.init(value)
    }
}

extension MarqueeLine: Codable {
    enum CodingKeys: String, CodingKey {
        case text, bad
    }

    init(from decoder: Decoder) throws {
        if let text = try? decoder.singleValueContainer().decode(String.self) {
            self.init(text)
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let text = try c.decode(String.self, forKey: .text)
        let bad = try c.decodeIfPresent(Bool.self, forKey: .bad) ?? false
        self.init(text, bad: bad)
    }

    func encode(to encoder: Encoder) throws {
        if !bad {
            var c = encoder.singleValueContainer()
            try c.encode(text)
            return
        }
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(text, forKey: .text)
        try c.encode(true, forKey: .bad)
    }
}

struct GameState: Codable, Equatable {
    var day: Int
    var location: LocationID
    var cash: Int
    var debt: Int
    var holdLimit: Int
    var inventory: [GoodID: Int]
    var prices: [GoodID: Int]
    /// 0...3 stacked Gob suits. Each adds pockets: +25, +50, +100.
    var suits: Int
    /// Lifetime suit purchases (rank).
    var suitPurchases: Int
    /// What you paid for the suit you're wearing.
    var suitBasis: Int
    var nextSuitPrice: Int
    /// Gob quote for the current Stand visit's suit price.
    var suitQuote: String
    /// Advances on Banana Stand arrival only while you already own a suit.
    var suitTierIndex: Int
    var suitOfferedThisVisit: Bool
    var suitPurchasedThisVisit: Bool
    var encounter: EncounterKind?
    /// Which numbered vegan scene is in play (0-based into Copy.json scenes 1…n).
    var veganSceneIndex: Int
    var isOver: Bool
    var endedByCompany: Bool
    /// Tip-off bump applied once on the next Jet heat roll, then cleared.
    var pendingHeatBoost: Double
    /// Bottom-panel narrative during/after heat (Listen / Run / Bribe detail).
    var marquee: [MarqueeLine]
    var log: [String]
    var rng: GameRNG

    var ownsSuit: Bool { suits > 0 }

    var unitsHeld: Int {
        inventory.values.reduce(0, +)
    }

    var holdRemaining: Int {
        max(0, holdLimit - unitsHeld)
    }

    var inventoryValue: Int {
        inventory.reduce(0) { sum, pair in
            let price = prices[pair.key] ?? Catalog.spec(for: pair.key).minPrice
            return sum + price * pair.value
        }
    }

    var netWorth: Int {
        cash + inventoryValue - debt
    }

    var rankScore: Int {
        netWorth + suitPurchases * Catalog.suitScoreBonus
    }

    var rank: Rank {
        Rank.from(score: rankScore)
    }

    var goodsOnSale: [GoodID] {
        Catalog.goods.map(\.id).filter { prices[$0] != nil }
    }

    func quantity(of good: GoodID) -> Int {
        inventory[good] ?? 0
    }

    func jsonString() -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func from(json: String) -> GameState? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(GameState.self, from: data)
    }

    enum CodingKeys: String, CodingKey {
        case day, location, cash, debt, holdLimit, inventory, prices, suits
        case suitPurchases, suitBasis
        case nextSuitPrice, suitQuote, suitTierIndex, suitOfferedThisVisit, suitPurchasedThisVisit
        case encounter, veganSceneIndex, isOver, endedByCompany, pendingHeatBoost, marquee, log, rng
    }

    init(
        day: Int,
        location: LocationID,
        cash: Int,
        debt: Int,
        holdLimit: Int,
        inventory: [GoodID: Int],
        prices: [GoodID: Int],
        suits: Int,
        suitPurchases: Int = 0,
        suitBasis: Int = 0,
        nextSuitPrice: Int,
        suitQuote: String = "",
        suitTierIndex: Int = 0,
        suitOfferedThisVisit: Bool,
        suitPurchasedThisVisit: Bool,
        encounter: EncounterKind?,
        veganSceneIndex: Int = 0,
        isOver: Bool,
        endedByCompany: Bool,
        pendingHeatBoost: Double = 0,
        marquee: [MarqueeLine] = [],
        log: [String],
        rng: GameRNG
    ) {
        self.day = day
        self.location = location
        self.cash = cash
        self.debt = debt
        self.holdLimit = holdLimit
        self.inventory = inventory
        self.prices = prices
        self.suits = min(Catalog.maxSuits, max(0, suits))
        self.suitPurchases = suitPurchases
        self.suitBasis = suitBasis
        self.nextSuitPrice = nextSuitPrice
        self.suitQuote = suitQuote
        self.suitTierIndex = suitTierIndex
        self.suitOfferedThisVisit = suitOfferedThisVisit
        self.suitPurchasedThisVisit = suitPurchasedThisVisit
        self.encounter = encounter
        self.veganSceneIndex = veganSceneIndex
        self.isOver = isOver
        self.endedByCompany = endedByCompany
        self.pendingHeatBoost = pendingHeatBoost
        self.marquee = marquee
        self.log = log
        self.rng = rng
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = try c.decode(Int.self, forKey: .day)
        location = try c.decode(LocationID.self, forKey: .location)
        cash = try c.decode(Int.self, forKey: .cash)
        debt = try c.decode(Int.self, forKey: .debt)
        holdLimit = try c.decode(Int.self, forKey: .holdLimit)
        inventory = try c.decode([GoodID: Int].self, forKey: .inventory)
        prices = try c.decode([GoodID: Int].self, forKey: .prices)
        let rawSuits = try c.decode(Int.self, forKey: .suits)
        suits = min(Catalog.maxSuits, max(0, rawSuits))
        suitPurchases = try c.decodeIfPresent(Int.self, forKey: .suitPurchases) ?? rawSuits
        suitBasis = try c.decodeIfPresent(Int.self, forKey: .suitBasis) ?? 0
        nextSuitPrice = try c.decode(Int.self, forKey: .nextSuitPrice)
        suitQuote = try c.decodeIfPresent(String.self, forKey: .suitQuote) ?? ""
        suitTierIndex = try c.decodeIfPresent(Int.self, forKey: .suitTierIndex) ?? 0
        suitOfferedThisVisit = try c.decode(Bool.self, forKey: .suitOfferedThisVisit)
        suitPurchasedThisVisit = try c.decode(Bool.self, forKey: .suitPurchasedThisVisit)
        encounter = try c.decodeIfPresent(EncounterKind.self, forKey: .encounter)
        veganSceneIndex = try c.decodeIfPresent(Int.self, forKey: .veganSceneIndex) ?? 0
        isOver = try c.decode(Bool.self, forKey: .isOver)
        endedByCompany = try c.decode(Bool.self, forKey: .endedByCompany)
        pendingHeatBoost = try c.decodeIfPresent(Double.self, forKey: .pendingHeatBoost) ?? 0
        marquee = try c.decodeIfPresent([MarqueeLine].self, forKey: .marquee) ?? []
        log = try c.decode([String].self, forKey: .log)
        rng = try c.decode(GameRNG.self, forKey: .rng)
        holdLimit = Catalog.holdLimit(forSuitCount: suits)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(day, forKey: .day)
        try c.encode(location, forKey: .location)
        try c.encode(cash, forKey: .cash)
        try c.encode(debt, forKey: .debt)
        try c.encode(holdLimit, forKey: .holdLimit)
        try c.encode(inventory, forKey: .inventory)
        try c.encode(prices, forKey: .prices)
        try c.encode(suits, forKey: .suits)
        try c.encode(suitPurchases, forKey: .suitPurchases)
        try c.encode(suitBasis, forKey: .suitBasis)
        try c.encode(nextSuitPrice, forKey: .nextSuitPrice)
        try c.encode(suitQuote, forKey: .suitQuote)
        try c.encode(suitTierIndex, forKey: .suitTierIndex)
        try c.encode(suitOfferedThisVisit, forKey: .suitOfferedThisVisit)
        try c.encode(suitPurchasedThisVisit, forKey: .suitPurchasedThisVisit)
        try c.encodeIfPresent(encounter, forKey: .encounter)
        try c.encode(veganSceneIndex, forKey: .veganSceneIndex)
        try c.encode(isOver, forKey: .isOver)
        try c.encode(endedByCompany, forKey: .endedByCompany)
        try c.encode(pendingHeatBoost, forKey: .pendingHeatBoost)
        try c.encode(marquee, forKey: .marquee)
        try c.encode(log, forKey: .log)
        try c.encode(rng, forKey: .rng)
    }
}
