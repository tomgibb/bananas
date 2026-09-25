import Foundation

/// Deterministic SplitMix64. State is part of the save so a restored run stays honest.
struct GameRNG: Codable, Equatable {
    var state: UInt64

    init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    mutating func nextUInt64() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func int(in range: ClosedRange<Int>) -> Int {
        let lower = range.lowerBound
        let upper = range.upperBound
        precondition(upper >= lower)
        let span = UInt64(upper - lower) + 1
        return lower + Int(nextUInt64() % span)
    }

    /// Unit interval, 0..<1.
    mutating func unit() -> Double {
        Double(nextUInt64() >> 11) / Double(1 << 53)
    }

    mutating func chance(_ probability: Double) -> Bool {
        unit() < probability
    }

    mutating func pick<T>(_ items: [T]) -> T {
        precondition(!items.isEmpty)
        return items[int(in: 0...(items.count - 1))]
    }

    mutating func pickWeighted<T>(_ items: [(T, Int)]) -> T {
        precondition(!items.isEmpty)
        let total = items.reduce(0) { $0 + $1.1 }
        precondition(total > 0)
        var tick = int(in: 1...total)
        for (item, weight) in items {
            tick -= weight
            if tick <= 0 { return item }
        }
        return items[items.count - 1].0
    }
}
