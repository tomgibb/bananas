import Foundation

enum GoodID: String, Codable, CaseIterable, Equatable {
    case fingerLimes
    case fiddleheads
    case hornedMelon
    case rambutan
    case romanesco
    case buddhasHand
    case wasabiRhizomes
    case ackee
    case durian
    case frozenBananas
}

enum LocationID: String, Codable, CaseIterable, Equatable {
    case huntsPoint
    case hippyCoOp
    case smoothieKing
    case jamFactory
    case keyFood
    case canalStreet
    case communityGarden
    case bananaStand

    static let markets: [LocationID] = [
        .huntsPoint,
        .hippyCoOp,
        .smoothieKing,
        .jamFactory,
        .keyFood,
        .canalStreet,
        .communityGarden,
    ]

    var tag: Int {
        switch self {
        case .huntsPoint: return 1
        case .hippyCoOp: return 2
        case .smoothieKing: return 3
        case .jamFactory: return 4
        case .keyFood: return 5
        case .canalStreet: return 6
        case .communityGarden: return 7
        case .bananaStand: return 8
        }
    }

    init?(tag: Int) {
        guard let match = LocationID.allCases.first(where: { $0.tag == tag }) else { return nil }
        self = match
    }

    var name: String {
        switch self {
        case .huntsPoint: return "Hunts Point"
        case .hippyCoOp: return "Brooklyn Hippy Co-Op"
        case .smoothieKing: return "Smoothie King"
        case .jamFactory: return "Jam and Jelly Factory"
        case .keyFood: return "KeyFood Produce"
        case .canalStreet: return "Canal Street"
        case .communityGarden: return "Community Garden"
        case .bananaStand: return "Banana Stand"
        }
    }

    var hunter: EncounterKind? {
        self == .bananaStand ? nil : .vegan
    }

    var canPayCompany: Bool {
        self == .huntsPoint || self == .bananaStand
    }

    /// Fixed Jet numbers. Banana Stand is hijack-only, not a numbered stall.
    static let jetOrder: [LocationID] = markets

    /// What this stall actually stocks. Not every SKU, on purpose.
    var stock: [GoodID] {
        switch self {
        case .huntsPoint:
            return [.fingerLimes, .fiddleheads, .hornedMelon, .rambutan, .romanesco, .durian, .frozenBananas]
        case .hippyCoOp:
            return [.fiddleheads, .romanesco, .buddhasHand, .wasabiRhizomes, .ackee]
        case .smoothieKing:
            return [.fingerLimes, .hornedMelon, .rambutan, .buddhasHand, .frozenBananas]
        case .jamFactory:
            return [.fiddleheads, .hornedMelon, .romanesco, .ackee, .durian]
        case .keyFood:
            return [.fingerLimes, .fiddleheads, .hornedMelon, .rambutan, .romanesco, .wasabiRhizomes, .frozenBananas]
        case .canalStreet:
            return [.fingerLimes, .hornedMelon, .rambutan, .romanesco, .buddhasHand, .wasabiRhizomes, .ackee, .durian]
        case .communityGarden:
            return [.fingerLimes, .fiddleheads, .romanesco, .buddhasHand]
        case .bananaStand:
            return [.frozenBananas]
        }
    }
}

enum EncounterKind: String, Codable, Equatable {
    case vegan

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        switch raw {
        case "vegan", "fruitarian", "goon":
            // Older saves used fruitarian / goon; heat is vegans only now.
            self = .vegan
        default:
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Unknown encounter: \(raw)")
            )
        }
    }
}

enum EncounterAction: String, Equatable {
    case listen
    case run
    case bribe
}

enum Rank: Int, Comparable {
    case cartKid
    case crateRunner
    case marketDipper
    case produceMagnate
    case kingpin

    static func < (lhs: Rank, rhs: Rank) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var title: String {
        switch self {
        case .cartKid: return "Cart Kid"
        case .crateRunner: return "Crate Runner"
        case .marketDipper: return "Market Dipper"
        case .produceMagnate: return "Produce Magnate"
        case .kingpin: return "Kingpin"
        }
    }

    static func from(score: Int) -> Rank {
        if score >= 1_000_000 { return .kingpin }
        if score >= 500_000 { return .produceMagnate }
        if score >= 200_000 { return .marketDipper }
        if score >= 50_000 { return .crateRunner }
        return .cartKid
    }
}

struct GoodSpec: Equatable {
    var id: GoodID
    var name: String
    var minPrice: Int
    var maxPrice: Int
    var extraHeat: Bool
    /// Canal Street: asian produce runs cheap; everything else runs dear.
    var asianMarket: Bool
}

enum Catalog {
    static let startingCash = 2_000
    static let startingDebt = 5_500
    static let startingHold = 100
    static let maxSuits = 3
    /// 1st / 2nd / 3rd suit pockets.
    static let suitHoldBonuses = [25, 50, 100]
    static let lastDay = 31
    static let debtInterestBps = 1_000 // 10%
    /// Starter coat. Gob's ladder in `Copy.json` only runs once you already own a suit.
    static let firstSuitPrice = 1_000
    static let suitPriceStep = 1_000
    static let standLockChance = 1.0 / 6.0
    static let suitScoreBonus = 40_000

    static func holdBonus(forSuitCount count: Int) -> Int {
        suitHoldBonuses.prefix(max(0, min(count, maxSuits))).reduce(0, +)
    }

    static func holdLimit(forSuitCount count: Int) -> Int {
        startingHold + holdBonus(forSuitCount: count)
    }

    /// Pockets added by buying one more suit (`owned` is how many you already wear).
    static func nextSuitHoldBonus(owned: Int) -> Int {
        guard owned >= 0, owned < maxSuits else { return 0 }
        return suitHoldBonuses[owned]
    }

    static func suitTier(at index: Int) -> (price: Int, quote: String) {
        GameCopy.suitTier(at: index)
    }
    /// Fixed price at the Banana Stand only. Elsewhere they float in the catalog band.
    static let frozenBananaPrice = 9_999
    /// Approximate wholesale value gifted into the cooler on each Stand arrival.
    static let standArrivalLootValue = 1_200
    static let flavorEventChance = 0.85
    static let tipOffHeatBoost = 0.25
    static let minBribe = 80
    static let maxBribe = 2_000
    /// Crates lifted in one shakedown. Never a percent of the cooler.
    static let maxStealUnits = 3
    static let maxStealFrozen = 2
    static let cashStealFraction = 0.08
    static let maxCashSteal = 400
    static let muggingCashFraction = 0.08
    static let logCap = 250

    static func stealCap(for good: GoodID, runFail: Bool, suited: Bool) -> Int {
        var cap = good == .frozenBananas ? maxStealFrozen : maxStealUnits
        if runFail { cap += 1 }
        if suited { cap = max(1, cap - 1) }
        return cap
    }

    enum FlavorKind: Equatable {
        case priceBottomed, priceHigh, priceFlooded, priceBust
        case foundCrate, foundCash, mugging, tipOff, company, doctor

        /// Alley / Company / doctor already took a swing — don't also start vegan heat.
        var blocksHeat: Bool {
            switch self {
            case .mugging, .company, .doctor: return true
            default: return false
            }
        }
    }

    /// Relative weights inside a flavor roll. Dropped stash + old lady are the classic signatures.
    static let flavorWeights: [(kind: FlavorKind, weight: Int)] = [
        (.priceBottomed, 12),
        (.priceHigh, 12),
        (.priceFlooded, 10),
        (.priceBust, 10),
        (.foundCrate, 20),
        (.foundCash, 8),
        (.mugging, 8),
        (.tipOff, 16),
        (.company, 6),
        (.doctor, 4),
    ]

    static var produceGoods: [GoodSpec] {
        goods.filter { $0.id != .frozenBananas }
    }

    static func midPrice(for id: GoodID) -> Int {
        let spec = spec(for: id)
        return (spec.minPrice + spec.maxPrice) / 2
    }

    static let goods: [GoodSpec] = [
        GoodSpec(id: .fingerLimes, name: "Finger Limes", minPrice: 10, maxPrice: 60, extraHeat: false, asianMarket: true),
        GoodSpec(id: .fiddleheads, name: "Fiddleheads", minPrice: 70, maxPrice: 250, extraHeat: false, asianMarket: false),
        GoodSpec(id: .hornedMelon, name: "Horned Melon", minPrice: 300, maxPrice: 900, extraHeat: false, asianMarket: true),
        GoodSpec(id: .rambutan, name: "Rambutan", minPrice: 450, maxPrice: 1_500, extraHeat: false, asianMarket: true),
        GoodSpec(id: .romanesco, name: "Romanesco", minPrice: 800, maxPrice: 2_500, extraHeat: false, asianMarket: false),
        GoodSpec(id: .buddhasHand, name: "Buddha's Hand", minPrice: 1_000, maxPrice: 4_500, extraHeat: false, asianMarket: true),
        GoodSpec(id: .wasabiRhizomes, name: "Wasabi Rhizomes", minPrice: 2_000, maxPrice: 8_000, extraHeat: false, asianMarket: true),
        GoodSpec(id: .ackee, name: "Ackee", minPrice: 5_000, maxPrice: 14_000, extraHeat: false, asianMarket: true),
        GoodSpec(id: .durian, name: "Durian", minPrice: 8_000, maxPrice: 20_000, extraHeat: false, asianMarket: true),
        GoodSpec(id: .frozenBananas, name: "Frozen Bananas", minPrice: 2_000, maxPrice: 25_000, extraHeat: true, asianMarket: false),
    ]

    static func spec(for id: GoodID) -> GoodSpec {
        goods.first { $0.id == id }!
    }

    static func name(for id: GoodID) -> String {
        spec(for: id).name
    }
}

enum Money {
    static func format(_ value: Int) -> String {
        let sign = value < 0 ? "-" : ""
        let digits = String(abs(value))
        var grouped = ""
        for (index, character) in digits.reversed().enumerated() {
            if index > 0, index % 3 == 0 {
                grouped.append(",")
            }
            grouped.append(character)
        }
        return sign + "$" + String(grouped.reversed())
    }
}
