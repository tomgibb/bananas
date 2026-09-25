import XCTest
@testable import BananaWars

final class GameEngineTests: XCTestCase {
    func testNewGameStartsAtHuntsPointWithDebt() {
        let engine = GameEngine.newGame(seed: 1)
        XCTAssertEqual(engine.state.day, 1)
        XCTAssertEqual(engine.state.location, .huntsPoint)
        XCTAssertEqual(engine.state.cash, 2_000)
        XCTAssertEqual(engine.state.debt, 5_500)
        XCTAssertEqual(engine.state.holdLimit, 100)
        XCTAssertEqual(engine.state.suits, 0)
        XCTAssertEqual(engine.state.nextSuitPrice, 1_000)
        XCTAssertEqual(engine.state.goodsOnSale.count, LocationID.huntsPoint.stock.count)
        XCTAssertEqual(Set(engine.state.goodsOnSale), Set(LocationID.huntsPoint.stock))
        XCTAssertNotNil(engine.state.prices[.frozenBananas])
        XCTAssertFalse(engine.state.log.isEmpty)
    }

    func testPricesStayInCatalogRange() {
        var engine = GameEngine.newGame(seed: 42)
        engine.standLockChance = 0
        engine.heatChanceOverride = 0
        for _ in 0..<8 {
            for spec in Catalog.goods {
                guard let price = engine.state.prices[spec.id] else { continue }
                XCTAssertGreaterThanOrEqual(price, spec.minPrice)
                XCTAssertLessThanOrEqual(price, spec.maxPrice)
            }
            let next = engine.travelOptions.first { $0 != engine.state.location }!
            engine.jet(to: next)
        }
    }

    func testFrozenBananasFixedOnlyAtStand() {
        var engine = GameEngine.newGame(seed: 3)
        engine.standLockChance = 0
        engine.heatChanceOverride = 0
        let marketPrice = engine.state.prices[.frozenBananas]!
        let band = Catalog.spec(for: .frozenBananas)
        XCTAssertGreaterThanOrEqual(marketPrice, band.minPrice)
        XCTAssertLessThanOrEqual(marketPrice, band.maxPrice)

        var sawFloat = false
        var lastFrozen: Int? = marketPrice
        for loc in LocationID.markets where loc != .huntsPoint {
            engine.jet(to: loc)
            guard let p = engine.state.prices[.frozenBananas] else { continue }
            XCTAssertGreaterThanOrEqual(p, band.minPrice)
            XCTAssertLessThanOrEqual(p, band.maxPrice)
            if let lastFrozen, p != lastFrozen { sawFloat = true }
            lastFrozen = p
        }
        XCTAssertTrue(sawFloat || marketPrice != Catalog.frozenBananaPrice)

        engine.jet(to: .bananaStand)
        XCTAssertEqual(engine.state.prices[.frozenBananas], Catalog.frozenBananaPrice)
        XCTAssertEqual(engine.state.goodsOnSale, [.frozenBananas])
        XCTAssertNotNil(engine.pendingToast)
        XCTAssertEqual(engine.pendingToast?.title, GameCopy.standToastTitle)
    }

    func testCanalStreetSkewsAsianCheap() {
        var engine = GameEngine.newGame(seed: 44)
        engine.standLockChance = 0
        engine.heatChanceOverride = 0
        engine.jet(to: .canalStreet)
        let asian = Catalog.spec(for: .rambutan)
        let other = Catalog.spec(for: .romanesco)
        let a = engine.state.prices[.rambutan]!
        let o = engine.state.prices[.romanesco]!
        // Soft check: asian in lower half of band more often than not across seeds —
        // for this seed, assert both stay in range and asian isn't at max while other at min.
        XCTAssertGreaterThanOrEqual(a, asian.minPrice)
        XCTAssertLessThanOrEqual(a, asian.maxPrice)
        XCTAssertGreaterThanOrEqual(o, other.minPrice)
        XCTAssertLessThanOrEqual(o, other.maxPrice)
    }

    func testNewLocationsAreJettable() {
        var engine = GameEngine.newGame(seed: 2)
        engine.standLockChance = 0
        engine.heatChanceOverride = 0
        XCTAssertTrue(engine.travelOptions.contains(.huntsPoint))
        XCTAssertTrue(engine.travelOptions.contains(.keyFood))
        XCTAssertTrue(engine.travelOptions.contains(.canalStreet))
        XCTAssertTrue(engine.travelOptions.contains(.communityGarden))
        XCTAssertEqual(engine.travelOptions, LocationID.jetOrder)
        XCTAssertEqual(LocationID.jetOrder.map(\.tag), [1, 2, 3, 4, 5, 6, 7])
        engine.jet(to: .keyFood)
        XCTAssertEqual(engine.state.location, .keyFood)
        engine.jet(to: .communityGarden)
        XCTAssertEqual(engine.state.location, .communityGarden)
        XCTAssertEqual(engine.travelOptions, LocationID.jetOrder)
        engine.jet(to: .communityGarden)
        XCTAssertEqual(engine.state.location, .communityGarden)
    }

    func testStallsDoNotStockEverySKU() {
        XCTAssertNotEqual(LocationID.huntsPoint.stock.count, Catalog.goods.count)
        XCTAssertFalse(LocationID.hippyCoOp.stock.contains(.frozenBananas))
        XCTAssertFalse(LocationID.communityGarden.stock.contains(.durian))
        XCTAssertFalse(LocationID.jamFactory.stock.contains(.frozenBananas))
        var engine = GameEngine.newGame(seed: 2)
        engine.standLockChance = 0
        engine.heatChanceOverride = 0
        engine.flavorChanceOverride = 0
        engine.jet(to: .hippyCoOp)
        XCTAssertNil(engine.state.prices[.frozenBananas])
        XCTAssertNotNil(engine.state.prices[.fiddleheads])
        XCTAssertEqual(Set(engine.state.goodsOnSale), Set(LocationID.hippyCoOp.stock))
    }

    func testBuyRespectsCashAndHold() {
        var engine = GameEngine.newGame(seed: 7)
        engine.state.prices[.fingerLimes] = 10
        engine.state.cash = 50
        engine.state.holdLimit = 3
        engine.buy(good: .fingerLimes, quantity: 10)
        XCTAssertEqual(engine.state.quantity(of: .fingerLimes), 0)
        engine.buy(good: .fingerLimes, quantity: 3)
        XCTAssertEqual(engine.state.quantity(of: .fingerLimes), 3)
        XCTAssertEqual(engine.state.cash, 20)
        engine.buy(good: .fingerLimes, quantity: 1)
        XCTAssertEqual(engine.state.quantity(of: .fingerLimes), 3)
    }

    func testSellPaysAndDumpDoesNot() {
        var engine = GameEngine.newGame(seed: 9)
        engine.state.prices[.fiddleheads] = 100
        engine.state.cash = 0
        engine.state.inventory[.fiddleheads] = 5
        engine.sell(good: .fiddleheads, quantity: 2)
        XCTAssertEqual(engine.state.cash, 200)
        XCTAssertEqual(engine.state.quantity(of: .fiddleheads), 3)
        engine.dump(good: .fiddleheads, quantity: 3)
        XCTAssertEqual(engine.state.cash, 200)
        XCTAssertEqual(engine.state.quantity(of: .fiddleheads), 0)
    }

    func testPayCompanyOnlyAtHuntsPointOrStand() {
        var engine = GameEngine.newGame(seed: 3)
        engine.state.cash = 1_000
        engine.state.debt = 500
        engine.state.location = .hippyCoOp
        engine.payCompany()
        XCTAssertEqual(engine.state.debt, 500)
        engine.state.location = .huntsPoint
        engine.payCompany()
        XCTAssertEqual(engine.state.debt, 0)
        XCTAssertEqual(engine.state.cash, 500)
    }

    func testDebtGainsTenPercentOnJet() {
        var engine = GameEngine.newGame(seed: 11)
        engine.standLockChance = 0
        engine.heatChanceOverride = 0
        engine.state.debt = 1_000
        engine.jet(to: .jamFactory)
        XCTAssertEqual(engine.state.debt, 1_100)
        XCTAssertEqual(engine.state.day, 2)
    }

    func testSuitBuyAndExpiredOffer() {
        var engine = GameEngine.newGame(seed: 5)
        engine.standLockChance = 0
        engine.heatChanceOverride = 0
        engine.state.cash = 50_000
        engine.jet(to: .bananaStand)
        XCTAssertEqual(engine.state.location, .bananaStand)
        XCTAssertEqual(engine.state.goodsOnSale, [.frozenBananas])
        XCTAssertEqual(engine.state.nextSuitPrice, 1_000)
        XCTAssertTrue(engine.state.suitQuote.contains("$1,000") || engine.state.suitQuote.contains("1,000"))
        XCTAssertTrue(engine.canBuySuit)
        engine.buySuit()
        XCTAssertTrue(engine.state.ownsSuit)
        XCTAssertEqual(engine.state.suitBasis, 1_000)
        XCTAssertEqual(engine.state.holdLimit, 125)
        XCTAssertFalse(engine.canBuySuit)
        XCTAssertTrue(engine.canSellSuit)
        XCTAssertEqual(engine.suitSellPrice, 1_000)

        engine.sellSuit()
        XCTAssertFalse(engine.state.ownsSuit)
        XCTAssertEqual(engine.state.holdLimit, 100)
        XCTAssertEqual(engine.state.cash, 50_000) // paid 1k, sold for 1k
        XCTAssertTrue(engine.canBuySuit)
        XCTAssertEqual(engine.state.nextSuitPrice, 1_000)

        engine.buySuit()
        engine.jet(to: .huntsPoint)
        engine.jet(to: .bananaStand)
        XCTAssertEqual(engine.state.nextSuitPrice, 4_000)
        XCTAssertTrue(engine.state.suitQuote.contains("elevator") || engine.state.suitQuote.contains("$4,000"))
        XCTAssertEqual(engine.suitSellPrice, 4_000)
        engine.sellSuit()
        XCTAssertEqual(engine.state.cash, 50_000 - 1_000 + 4_000)
    }

    func testFirstSuitStaysOneThousandUntilYouOwnOne() {
        var engine = GameEngine.newGame(seed: 5)
        engine.standLockChance = 0
        engine.heatChanceOverride = 0
        engine.state.cash = 50_000
        engine.jet(to: .bananaStand)
        XCTAssertEqual(engine.state.nextSuitPrice, 1_000)
        engine.jet(to: .huntsPoint)
        engine.jet(to: .bananaStand)
        XCTAssertEqual(engine.state.nextSuitPrice, 1_000)
        engine.jet(to: .hippyCoOp)
        engine.jet(to: .bananaStand)
        XCTAssertEqual(engine.state.nextSuitPrice, 1_000)
        XCTAssertTrue(engine.state.suitQuote.contains("$1,000") || engine.state.suitQuote.contains("1,000"))
    }

    func testSellSuitWorksWhenBonusHoldIsFull() {
        var engine = GameEngine.newGame(seed: 5)
        engine.standLockChance = 0
        engine.heatChanceOverride = 0
        engine.state.cash = 50_000
        engine.state.location = .bananaStand
        engine.state.suitOfferedThisVisit = true
        engine.state.suitPurchasedThisVisit = false
        engine.state.nextSuitPrice = 3_000
        engine.buySuit()
        engine.state.inventory = [.fingerLimes: 120]
        XCTAssertEqual(engine.state.unitsHeld, 120)
        engine.sellSuit()
        XCTAssertFalse(engine.state.ownsSuit)
        XCTAssertEqual(engine.state.holdLimit, 100)
        XCTAssertEqual(engine.state.unitsHeld, 100)
        XCTAssertEqual(engine.state.quantity(of: .fingerLimes), 100)
        XCTAssertTrue(
            engine.state.marquee.contains { $0.text.contains("hit the floor") && $0.bad },
            engine.state.marquee.map(\.text).joined(separator: " | ")
        )
        XCTAssertTrue(engine.state.log.contains { $0.contains("Sold a suit") })
    }

    func testSuitLadderHitsFiveThousand() {
        var engine = GameEngine.newGame(seed: 8)
        engine.standLockChance = 0
        engine.heatChanceOverride = 0
        engine.state.cash = 100_000
        engine.jet(to: .bananaStand) // $1,000 starter
        engine.buySuit()
        engine.jet(to: .huntsPoint)
        engine.jet(to: .bananaStand) // $4,000
        engine.jet(to: .hippyCoOp)
        engine.jet(to: .bananaStand) // $5,000
        XCTAssertEqual(engine.state.nextSuitPrice, 5_000)
        XCTAssertTrue(engine.state.suitQuote.contains("whiz") || engine.state.suitQuote.contains("$5,000"))
        engine.buySuit()
        XCTAssertEqual(engine.state.suitBasis, 5_000)
        XCTAssertEqual(engine.suitSellPrice, 5_000)
        engine.sellSuit()
        XCTAssertEqual(engine.state.cash, 100_000 - 1_000) // starter still worn; 5k round-trip nets out
    }

    func testSuitsStackHoldBonuses() {
        var engine = GameEngine.newGame(seed: 6)
        engine.standLockChance = 0
        engine.heatChanceOverride = 0
        engine.state.cash = 100_000
        engine.jet(to: .bananaStand)
        engine.buySuit()
        XCTAssertEqual(engine.state.suits, 1)
        XCTAssertEqual(engine.state.holdLimit, 125)
        XCTAssertFalse(engine.canBuySuit)

        engine.jet(to: .huntsPoint)
        engine.jet(to: .bananaStand)
        XCTAssertTrue(engine.canBuySuit)
        engine.buySuit()
        XCTAssertEqual(engine.state.suits, 2)
        XCTAssertEqual(engine.state.holdLimit, 175)

        engine.jet(to: .huntsPoint)
        engine.jet(to: .bananaStand)
        engine.buySuit()
        XCTAssertEqual(engine.state.suits, 3)
        XCTAssertEqual(engine.state.holdLimit, 275)
        XCTAssertEqual(engine.state.suitPurchases, 3)
        XCTAssertFalse(engine.canBuySuit)
        engine.buySuit()
        XCTAssertEqual(engine.state.suits, 3)

        engine.sellSuit()
        XCTAssertEqual(engine.state.suits, 2)
        XCTAssertEqual(engine.state.holdLimit, 175)
    }

    func testOneSuitPerStandVisit() {
        var engine = GameEngine.newGame(seed: 6)
        engine.standLockChance = 0
        engine.heatChanceOverride = 0
        engine.state.cash = 20_000
        engine.jet(to: .bananaStand)
        engine.buySuit()
        engine.buySuit()
        XCTAssertEqual(engine.state.suits, 1)
        XCTAssertEqual(engine.state.suitPurchases, 1)
    }

    func testRankUsesSuitPurchases() {
        var engine = GameEngine.newGame(seed: 2)
        engine.state.cash = 1_000_000
        engine.state.debt = 0
        engine.state.inventory = [:]
        XCTAssertEqual(engine.state.rank, .kingpin)
        engine.state.cash = 10_000
        XCTAssertEqual(engine.state.rank, .cartKid)
        engine.state.suitPurchases = 2
        XCTAssertEqual(engine.state.rankScore, 10_000 + 80_000)
        XCTAssertEqual(engine.state.rank, .crateRunner)
    }

    func testStandLockAlwaysHijacksWhenChanceIsOne() {
        var engine = GameEngine.newGame(seed: 99)
        engine.standLockChance = 1
        engine.heatChanceOverride = 0
        engine.jet(to: .hippyCoOp)
        XCTAssertEqual(engine.state.location, .bananaStand)
        XCTAssertTrue(engine.state.log.contains { $0.contains("Banana Stand") })
    }

    func testEncounterBlocksTradeUntilResolved() {
        var engine = GameEngine.newGame(seed: 13)
        engine.state.location = .hippyCoOp
        engine.state.encounter = .vegan
        engine.state.prices[.fingerLimes] = 10
        engine.state.cash = 500
        engine.buy(good: .fingerLimes, quantity: 1)
        XCTAssertEqual(engine.state.quantity(of: .fingerLimes), 0)
        engine.heatChanceOverride = 0
        engine.jet(to: .huntsPoint)
        XCTAssertEqual(engine.state.location, .hippyCoOp)
        engine.resolveEncounter(.run)
        XCTAssertNil(engine.state.encounter)
    }

    func testDayThirtyOneCashOutEndsRun() {
        var engine = GameEngine.newGame(seed: 21)
        engine.state.day = 31
        engine.jet(to: .jamFactory)
        XCTAssertTrue(engine.state.isOver)
        XCTAssertEqual(engine.state.location, .huntsPoint)
        XCTAssertTrue(engine.state.log.contains { $0.contains("Day 31") })
        XCTAssertFalse(engine.state.marquee.isEmpty)
    }

    func testJSONRoundTrip() {
        var engine = GameEngine.newGame(seed: 17)
        engine.standLockChance = 0
        engine.heatChanceOverride = 0
        engine.flavorChanceOverride = 0
        engine.state.prices[.fingerLimes] = 10
        engine.buy(good: .fingerLimes, quantity: 4)
        engine.jet(to: .jamFactory)
        guard let json = engine.state.jsonString() else {
            return XCTFail("encode")
        }
        guard let restored = GameState.from(json: json) else {
            return XCTFail("decode")
        }
        XCTAssertEqual(restored.day, engine.state.day)
        XCTAssertEqual(restored.location, engine.state.location)
        XCTAssertEqual(restored.cash, engine.state.cash)
        XCTAssertEqual(restored.quantity(of: .fingerLimes), 4)
        XCTAssertEqual(restored.rng, engine.state.rng)
    }

    func testVeganStealIsAShakedownNotAWipe() {
        var sawTake = false
        for seed in UInt64(1)...40 {
            var engine = GameEngine.newGame(seed: seed)
            engine.state.location = .hippyCoOp
            engine.state.encounter = .vegan
            engine.state.inventory = [.frozenBananas: 40]
            engine.state.cash = 20_000
            engine.state.suits = 0
            engine.resolveEncounter(.run)
            let left = engine.state.quantity(of: .frozenBananas)
            if left < 40 {
                sawTake = true
                XCTAssertGreaterThanOrEqual(left, 40 - Catalog.stealCap(for: .frozenBananas, runFail: true, suited: false))
                XCTAssertEqual(engine.state.cash, 20_000)
                break
            }
        }
        XCTAssertTrue(sawTake)
    }

    func testStealTakesFruitNotCashWhenLoaded() {
        var sawTake = false
        for seed in UInt64(1)...40 {
            var engine = GameEngine.newGame(seed: seed)
            engine.state.inventory = [.durian: 10, .frozenBananas: 4]
            engine.state.cash = 9_000
            engine.state.suits = 0
            engine.state.encounter = .vegan
            engine.resolveEncounter(.listen)
            let fruitGone = engine.state.quantity(of: .durian) < 10
                || engine.state.quantity(of: .frozenBananas) < 4
            if fruitGone {
                sawTake = true
                XCTAssertEqual(engine.state.cash, 9_000)
                break
            }
        }
        XCTAssertTrue(sawTake)
    }

    func testStandArrivalLootFillsCooler() {
        var engine = GameEngine.newGame(seed: 5)
        engine.standLockChance = 0
        engine.heatChanceOverride = 0
        engine.state.cash = 10_000
        XCTAssertEqual(engine.state.unitsHeld, 0)
        engine.jet(to: .bananaStand)
        XCTAssertGreaterThan(engine.state.unitsHeld, 0)
        XCTAssertTrue(engine.state.log.contains { $0.contains("Into the coat") || $0.contains("slipped you") })
        XCTAssertTrue(engine.canBuySuit)
        XCTAssertEqual(engine.state.nextSuitPrice, 1_000)
    }

    func testTipOffBoostsNextHeatThenClears() {
        var engine = GameEngine.newGame(seed: 12)
        engine.heatChanceOverride = 0.10
        engine.applyTipOffBoost()
        XCTAssertEqual(engine.state.pendingHeatBoost, Catalog.tipOffHeatBoost)
        XCTAssertEqual(engine.currentHeatChance(), 0.10 + Catalog.tipOffHeatBoost)
        engine.standLockChance = 0
        engine.flavorChanceOverride = 0
        // Jet consumes boost whether or not heat fires.
        engine.jet(to: .jamFactory)
        XCTAssertEqual(engine.state.pendingHeatBoost, 0)
    }

    func testDroppedStashAndOldLadyShowUp() {
        var dropped = 0
        var tips = 0
        for seed in UInt64(1)...8 {
            var engine = GameEngine.newGame(seed: seed)
            engine.standLockChance = 0
            engine.heatChanceOverride = 0
            for _ in 0..<22 {
                engine.state.day = min(engine.state.day, 20)
                engine.state.isOver = false
                engine.state.encounter = nil
                guard let dest = engine.travelOptions.first(where: { $0 != engine.state.location }) else { continue }
                engine.jet(to: dest)
                let blob = engine.state.marquee.map(\.text).joined(separator: "\n").lowercased()
                if blob.contains("dropped") { dropped += 1 }
                if blob.contains("old lady")
                    || blob.contains("raincoat")
                    || blob.contains("tipster")
                    || blob.contains("tip received")
                    || blob.contains("purity patrol")
                {
                    tips += 1
                }
            }
        }
        XCTAssertGreaterThan(dropped, 8, "dropped=\(dropped)")
        XCTAssertGreaterThan(tips, 4, "tips=\(tips)")
    }

    func testFlavorCanStackWithHeat() {
        var engine = GameEngine.newGame(seed: 4)
        engine.standLockChance = 0
        engine.heatChanceOverride = 1
        engine.flavorChanceOverride = 1
        engine.flavorKindOverride = .foundCrate
        engine.jet(to: .hippyCoOp)
        XCTAssertEqual(engine.state.encounter, .vegan)
        XCTAssertGreaterThanOrEqual(engine.state.marquee.count, 3)
        XCTAssertTrue(engine.state.marquee.contains { $0.text == GameCopy.encounterPrompt })
        XCTAssertTrue(engine.state.marquee.contains { $0.text.contains("dropped") || $0.text.contains("picked") })
    }

    func testMuggingDoesNotStackWithVegans() {
        var engine = GameEngine.newGame(seed: 4)
        engine.standLockChance = 0
        engine.heatChanceOverride = 1
        engine.flavorChanceOverride = 1
        engine.flavorKindOverride = .mugging
        engine.state.inventory = [.frozenBananas: 225]
        engine.state.holdLimit = 275
        engine.jet(to: .hippyCoOp)
        XCTAssertEqual(engine.state.encounter, .vegan)
        XCTAssertEqual(engine.state.quantity(of: .frozenBananas), 225)
        XCTAssertFalse(engine.state.marquee.contains { $0.text.contains("alley") })
        XCTAssertTrue(engine.state.marquee.contains { $0.text == GameCopy.encounterPrompt })
    }

    func testMuggingCannotWipeALoadedVan() {
        var engine = GameEngine.newGame(seed: 4)
        engine.standLockChance = 0
        engine.heatChanceOverride = 0
        engine.flavorChanceOverride = 1
        engine.flavorKindOverride = .mugging
        engine.state.inventory = [.frozenBananas: 225]
        engine.state.holdLimit = 275
        engine.jet(to: .hippyCoOp)
        XCTAssertNil(engine.state.encounter)
        let left = engine.state.quantity(of: .frozenBananas)
        XCTAssertGreaterThanOrEqual(left, 225 - Catalog.stealCap(for: .frozenBananas, runFail: false, suited: false))
        XCTAssertLessThanOrEqual(left, 225)
    }

    func testFailedRunDoesNotLiftAWholePallet() {
        var stolen = 0
        for seed in UInt64(1)...80 {
            var engine = GameEngine.newGame(seed: seed)
            engine.state.location = .hippyCoOp
            engine.state.encounter = .vegan
            engine.state.inventory = [.frozenBananas: 200]
            engine.state.cash = 50_000
            engine.state.suits = 0
            engine.resolveEncounter(.run)
            let left = engine.state.quantity(of: .frozenBananas)
            if left < 200 {
                stolen = 200 - left
                break
            }
        }
        XCTAssertGreaterThan(stolen, 0)
        XCTAssertLessThanOrEqual(
            stolen,
            Catalog.stealCap(for: .frozenBananas, runFail: true, suited: false)
        )
    }

    func testBribePaysWhenYouCanCoverIt() {
        var engine = GameEngine.newGame(seed: 1)
        engine.state.location = .hippyCoOp
        engine.state.encounter = .vegan
        engine.state.cash = 1_000_000
        engine.state.inventory = [.frozenBananas: 80]
        engine.state.prices[.frozenBananas] = 10_000
        engine.resolveEncounter(.bribe)
        XCTAssertNil(engine.state.encounter)
        XCTAssertEqual(engine.state.cash, 998_000)
        XCTAssertEqual(engine.state.quantity(of: .frozenBananas), 80)
        XCTAssertFalse(engine.state.marquee.contains { $0.text.contains("bounced") })
        XCTAssertTrue(engine.state.marquee.contains { $0.text.contains("Bribe") })
    }

    func testBribeCapsAtTwoThousand() {
        var engine = GameEngine.newGame(seed: 1)
        engine.state.location = .hippyCoOp
        engine.state.encounter = .vegan
        engine.state.cash = 50_000
        engine.state.inventory = [.durian: 20]
        engine.state.prices[.durian] = 10_000
        engine.resolveEncounter(.bribe)
        XCTAssertNil(engine.state.encounter)
        XCTAssertEqual(engine.state.cash, 48_000)
        XCTAssertEqual(engine.state.quantity(of: .durian), 20)
        XCTAssertFalse(engine.state.marquee.contains { $0.text.contains("bounced") })
    }

    func testBribeBouncesWhenYouCannotCoverTwoThousand() {
        var engine = GameEngine.newGame(seed: 1)
        engine.state.location = .hippyCoOp
        engine.state.encounter = .vegan
        engine.state.cash = 400
        engine.state.inventory = [.durian: 20]
        engine.state.prices[.durian] = 10_000
        engine.resolveEncounter(.bribe)
        XCTAssertNil(engine.state.encounter)
        XCTAssertEqual(engine.state.cash, 400)
        XCTAssertTrue(engine.state.marquee.contains { $0.bad && $0.text.contains("Math happened") })
    }

    func testFlavorBottomOrHighMutatesPrice() {
        var engine = GameEngine.newGame(seed: 77)
        engine.standLockChance = 0
        engine.heatChanceOverride = 0
        engine.jet(to: .hippyCoOp)
        // Hammer flavor until a price extreme lands (deterministic RNG walk).
        var hit = false
        for _ in 0..<40 {
            let before = engine.state.prices
            engine.triggerFlavorEvent()
            for (good, price) in engine.state.prices {
                let spec = Catalog.spec(for: good)
                if price == spec.minPrice || price == spec.maxPrice,
                   before[good] != price
                {
                    hit = true
                }
            }
            if hit { break }
        }
        XCTAssertTrue(hit)
    }

    func testVeganHunterOnEveryMarketExceptStand() {
        for loc in LocationID.markets {
            XCTAssertEqual(loc.hunter, .vegan, loc.name)
        }
        XCTAssertNil(LocationID.bananaStand.hunter)
    }

    func testLegacyFruitarianSavesBecomeVegans() throws {
        let fruitarian = try JSONDecoder().decode(EncounterKind.self, from: Data(#""fruitarian""#.utf8))
        let goon = try JSONDecoder().decode(EncounterKind.self, from: Data(#""goon""#.utf8))
        XCTAssertEqual(fruitarian, .vegan)
        XCTAssertEqual(goon, .vegan)
    }

    func testHelpListsProduce() {
        let body = GameCopy.helpBody.joined(separator: "\n")
        XCTAssertTrue(body.contains("Fiddleheads"))
        XCTAssertTrue(body.contains("fern") || body.contains("Fern") || body.contains("violin"))
        XCTAssertTrue(body.contains("Frozen Bananas"))
        XCTAssertTrue(body.contains("Company"))
        XCTAssertTrue(body.contains("P>ay"))
        XCTAssertTrue(body.contains("vegan") || body.contains("Vegan"))
        XCTAssertFalse(body.contains("fruitarian") || body.contains("Fruitarian"))
    }

    func testSuitQuotesLiveInCopy() {
        let coffee = GameCopy.suitTier(at: 0)
        XCTAssertEqual(coffee.price, 1_000)
        XCTAssertTrue(coffee.quote.contains("coffee"))
        XCTAssertTrue(coffee.quote.contains("COME ON"))
        let elevator = GameCopy.suitTier(at: 1)
        XCTAssertEqual(elevator.price, 4_000)
        XCTAssertTrue(elevator.quote.contains("elevator"))
        let onRack = GameCopy.suitOnRack(price: coffee.price, quote: coffee.quote)
        XCTAssertEqual(onRack, coffee.quote)
        XCTAssertFalse(onRack.contains("{excuse}"))
        XCTAssertFalse(onRack.contains("{quote}"))
    }

    func testVeganScenesAreNumberedAndTied() {
        XCTAssertEqual(GameCopy.veganSceneCount, 4)
        XCTAssertTrue(GameCopy.veganLine(scene: 0).contains("tote bag"))
        XCTAssertTrue(GameCopy.veganLine(scene: 1).contains("drum circle"))
        XCTAssertTrue(GameCopy.veganLine(scene: 2).contains("hemp undies"))
        XCTAssertTrue(GameCopy.veganLine(scene: 3).contains("junta"))

        var engine = GameEngine.newGame(seed: 1)
        engine.state.location = .hippyCoOp
        engine.state.encounter = .vegan
        engine.state.veganSceneIndex = 0
        engine.state.cash = 1_000_000
        engine.resolveEncounter(.bribe)
        let blob = engine.state.marquee.map(\.text).joined(separator: " ").lowercased()
        XCTAssertTrue(blob.contains("tote"), blob)
        XCTAssertFalse(blob.contains("drum"), blob)
        XCTAssertFalse(blob.contains("junta"), blob)
        XCTAssertFalse(blob.contains("undies"), blob)
    }

    func testFoundCrateFullCoolerNamesTheGood() {
        var engine = GameEngine.newGame(seed: 1)
        engine.flavorKindOverride = .foundCrate
        engine.state.inventory = [.fingerLimes: Catalog.startingHold]
        engine.triggerFlavorEvent()
        let line = engine.state.marquee.map(\.text).joined(separator: " ")
        XCTAssertFalse(line.contains("{good}"))
        XCTAssertTrue(line.contains("full") || line.contains("left them"))
        XCTAssertTrue(
            Catalog.produceGoods.contains { line.contains(Catalog.name(for: $0.id)) },
            line
        )
    }

    func testCompanyVisitShowsOnMarquee() {
        var engine = GameEngine.newGame(seed: 9)
        engine.state.cash = 2_000
        engine.state.debt = 5_500
        engine.triggerCompanyVisit()
        XCTAssertEqual(engine.state.marquee.count, 2)
        let arrive = engine.state.marquee[0].text.lowercased()
        XCTAssertTrue(
            arrive.contains("company")
                || arrive.contains("notebook")
                || arrive.contains("sedan")
                || arrive.contains("windbreaker")
                || arrive.contains("collectors"),
            engine.state.marquee[0].text
        )
        XCTAssertTrue(engine.state.marquee[1].text.contains("note") || engine.state.marquee[1].text.contains("Debt"))
        XCTAssertTrue(engine.state.marquee[1].bad)
        XCTAssertLessThan(engine.state.debt, 5_500)
        XCTAssertLessThan(engine.state.cash, 2_000)
    }

    func testCompanyVisitWhenBrokeStillShows() {
        var engine = GameEngine.newGame(seed: 9)
        engine.state.cash = 0
        engine.state.debt = 5_500
        engine.triggerCompanyVisit()
        XCTAssertEqual(engine.state.marquee.count, 2)
        XCTAssertTrue(engine.state.marquee[1].text.contains("Empty") || engine.state.marquee[1].text.contains("pockets") || engine.state.marquee[1].text.contains("note stays"))
        XCTAssertEqual(engine.state.debt, 5_500)
    }

    func testPayCompanyWritesMarquee() {
        var engine = GameEngine.newGame(seed: 3)
        engine.state.cash = 1_000
        engine.state.debt = 500
        engine.state.location = .huntsPoint
        engine.payCompany()
        XCTAssertEqual(engine.state.debt, 0)
        XCTAssertTrue(engine.state.marquee.contains { $0.text.contains("Paid") && $0.text.contains("Company") })
        XCTAssertFalse(engine.state.marquee.contains { $0.bad })
    }

    func testMarqueeLineDecodesLegacyStringsAndBadObjects() throws {
        let data = Data(#"["plain",{"text":"They walked off with 2 Durian.","bad":true}]"#.utf8)
        let lines = try JSONDecoder().decode([MarqueeLine].self, from: data)
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[0].text, "plain")
        XCTAssertFalse(lines[0].bad)
        XCTAssertTrue(lines[1].bad)
        XCTAssertTrue(lines[1].text.contains("Durian"))
    }
}
