import Foundation

struct GameEngine {
    var state: GameState
    var standLockChance: Double
    var heatChanceOverride: Double?
    /// When set, used instead of `Catalog.flavorEventChance` (tests).
    var flavorChanceOverride: Double?
    /// When set, the next flavor roll uses this kind (tests).
    var flavorKindOverride: Catalog.FlavorKind?
    /// In-game toast (Banana Stand arrival). Not persisted.
    var pendingToast: (title: String, body: String)?

    init(state: GameState, standLockChance: Double = Catalog.standLockChance) {
        self.state = state
        self.standLockChance = standLockChance
        self.heatChanceOverride = nil
        self.flavorChanceOverride = nil
        self.flavorKindOverride = nil
        self.pendingToast = nil
    }

    static func newGame(seed: UInt64 = 0xBA5A_5A10) -> GameEngine {
        let firstSuit = GameCopy.firstSuitOffer
        var engine = GameEngine(
            state: GameState(
                day: 1,
                location: .huntsPoint,
                cash: Catalog.startingCash,
                debt: Catalog.startingDebt,
                holdLimit: Catalog.startingHold,
                inventory: [:],
                prices: [:],
                suits: 0,
                nextSuitPrice: firstSuit.price,
                suitQuote: firstSuit.quote,
                suitTierIndex: 0,
                suitOfferedThisVisit: false,
                suitPurchasedThisVisit: false,
                encounter: nil,
                isOver: false,
                endedByCompany: false,
                marquee: [],
                log: [],
                rng: GameRNG(seed: seed)
            )
        )
        engine.rollPrices(for: .huntsPoint)
        for line in GameCopy.intro {
            engine.append(line)
        }
        return engine
    }

    mutating func clearToast() {
        pendingToast = nil
    }

    /// Test / debug hook for street flavor events.
    mutating func triggerFlavorEvent() {
        fireFlavorEvent()
    }

    /// Test / debug hook for the Company (bank) visit.
    mutating func triggerCompanyVisit() {
        eventCompanyCallback()
    }

    /// Test hook: apply tip-off heat bump without rolling travel.
    mutating func applyTipOffBoost() {
        state.pendingHeatBoost = Catalog.tipOffHeatBoost
    }

    func currentHeatChance() -> Double {
        min(0.85, (heatChanceOverride ?? computedHeatChance()) + state.pendingHeatBoost)
    }

    var travelOptions: [LocationID] {
        guard !state.isOver, state.encounter == nil else { return [] }
        if state.day >= Catalog.lastDay { return [] }
        return LocationID.jetOrder
    }

    var canAct: Bool {
        !state.isOver && state.encounter == nil
    }

    var canPayCompany: Bool {
        canAct && state.location.canPayCompany && state.debt > 0 && state.cash > 0
    }

    var canBuySuit: Bool {
        canAct
            && state.location == .bananaStand
            && state.suitOfferedThisVisit
            && !state.suitPurchasedThisVisit
            && state.suits < Catalog.maxSuits
            && state.cash >= state.nextSuitPrice
    }

    var canSellSuit: Bool {
        canAct && state.location == .bananaStand && state.ownsSuit
    }

    /// Sell price is this visit's Gob quote tag — sell on the $5,000 bit, get $5,000.
    var suitSellPrice: Int {
        guard state.ownsSuit else { return 0 }
        return state.nextSuitPrice
    }

    mutating func buy(good: GoodID, quantity: Int) {
        guard canAct else {
            append(busyLine())
            return
        }
        state.marquee = []
        guard quantity > 0 else {
            append("How many.")
            return
        }
        guard let price = state.prices[good] else {
            append("They don't sell \(Catalog.name(for: good)) here.")
            return
        }
        let cost = price * quantity
        guard cost <= state.cash else {
            append("You can't afford \(quantity) \(Catalog.name(for: good)).")
            return
        }
        guard quantity <= state.holdRemaining else {
            append("Your van is full. Suits hold more. The Stand sells suits.")
            return
        }
        state.cash -= cost
        addInventory(good, quantity)
        append("Bought \(quantity) \(Catalog.name(for: good)) at \(Money.format(price)).")
    }

    mutating func sell(good: GoodID, quantity: Int) {
        guard canAct else {
            append(busyLine())
            return
        }
        state.marquee = []
        guard quantity > 0 else {
            append("How many.")
            return
        }
        guard let price = state.prices[good] else {
            append("Nobody's buying \(Catalog.name(for: good)) here.")
            return
        }
        let held = state.quantity(of: good)
        guard quantity <= held else {
            append("You don't have \(quantity) \(Catalog.name(for: good)).")
            return
        }
        state.cash += price * quantity
        addInventory(good, -quantity)
        append("Sold \(quantity) \(Catalog.name(for: good)) at \(Money.format(price)).")
    }

    mutating func dump(good: GoodID, quantity: Int) {
        guard canAct else {
            append(busyLine())
            return
        }
        guard quantity > 0 else {
            append("How many.")
            return
        }
        let held = state.quantity(of: good)
        guard quantity <= held else {
            append("You don't have \(quantity) \(Catalog.name(for: good)).")
            return
        }
        addInventory(good, -quantity)
        append("Dumped \(quantity) \(Catalog.name(for: good)). The gutter does not pay.")
    }

    mutating func payCompany() {
        guard canAct else {
            append(busyLine())
            return
        }
        guard state.location.canPayCompany else {
            let line = GameCopy.companyPayWrongPlace
            append(line)
            state.marquee = [MarqueeLine(line)]
            return
        }
        guard state.debt > 0 else {
            let line = GameCopy.companyPayClean
            append(line)
            state.marquee = [MarqueeLine(line)]
            return
        }
        guard state.cash > 0 else {
            let line = GameCopy.companyPayBroke
            append(line)
            state.marquee = [MarqueeLine(line)]
            return
        }
        let amount = min(state.cash, state.debt)
        state.cash -= amount
        state.debt -= amount
        let line = GameCopy.companyPay(amount: amount, debt: state.debt)
        append(line)
        state.marquee = [MarqueeLine(line)]
    }

    mutating func buySuit() {
        guard canAct else {
            append(busyLine())
            return
        }
        guard state.location == .bananaStand else {
            let line = GameCopy.suitWrongPlace
            append(line)
            state.marquee = [MarqueeLine(line)]
            return
        }
        if state.suits >= Catalog.maxSuits {
            let line = GameCopy.suitAlready
            append(line)
            state.marquee = [MarqueeLine(line)]
            return
        }
        guard state.suitOfferedThisVisit, !state.suitPurchasedThisVisit else {
            let line = GameCopy.suitGone
            append(line)
            state.marquee = [MarqueeLine(line)]
            return
        }
        let price = state.nextSuitPrice
        guard state.cash >= price else {
            let line = GameCopy.suitTooPoor(price: price, cash: state.cash)
            append(line)
            state.marquee = [MarqueeLine(line)]
            return
        }
        let bonus = Catalog.nextSuitHoldBonus(owned: state.suits)
        state.cash -= price
        state.suits += 1
        state.suitBasis = price
        state.suitPurchases += 1
        state.holdLimit = Catalog.holdLimit(forSuitCount: state.suits)
        state.suitPurchasedThisVisit = true
        state.suitOfferedThisVisit = false
        let bought = GameCopy.suitBought(price: price, bonus: bonus, hold: state.holdLimit)
        append(state.suitQuote)
        append(bought)
        state.marquee = [MarqueeLine(state.suitQuote), MarqueeLine(bought)]
    }

    mutating func sellSuit() {
        guard canAct else {
            append(busyLine())
            return
        }
        guard state.location == .bananaStand else {
            let line = GameCopy.suitSellWrongPlace
            append(line)
            state.marquee = [MarqueeLine(line)]
            return
        }
        guard state.ownsSuit else {
            let line = GameCopy.suitNotWearing
            append(line)
            state.marquee = [MarqueeLine(line)]
            return
        }
        let nextCount = state.suits - 1
        let newHold = Catalog.holdLimit(forSuitCount: nextCount)
        let dumped = dumpOverflow(over: newHold)
        let sale = suitSellPrice
        state.cash += sale
        state.suits = nextCount
        if nextCount == 0 {
            state.suitBasis = 0
        }
        state.holdLimit = newHold
        state.suitOfferedThisVisit = nextCount < Catalog.maxSuits
        state.suitPurchasedThisVisit = false
        let sold = GameCopy.suitSold(price: sale)
        let rack = GameCopy.suitOnRack(price: state.nextSuitPrice, quote: state.suitQuote)
        append(state.suitQuote)
        append(sold)
        if let dumped {
            append(dumped)
        }
        append(rack)
        var lines: [MarqueeLine] = [MarqueeLine(state.suitQuote), MarqueeLine(sold)]
        if let dumped {
            lines.append(.bad(dumped))
        }
        lines.append(MarqueeLine(rack))
        state.marquee = lines
    }

    mutating func jet(to intended: LocationID) {
        guard !state.isOver else {
            append("The run is over. New Game if you have another van.")
            return
        }
        guard state.encounter == nil else {
            append(busyLine())
            return
        }
        if state.day >= Catalog.lastDay {
            finishRun(takenByCompany: false)
            return
        }
        guard intended != state.location else {
            append("You are already there.")
            return
        }
        guard intended == .bananaStand || LocationID.markets.contains(intended) else {
            append("The van doesn't go there.")
            return
        }

        if state.location == .bananaStand {
            leaveBananaStand()
        }

        state.marquee = []

        var destination = intended
        if state.location != .bananaStand, intended != .bananaStand, state.rng.chance(standLockChance) {
            destination = .bananaStand
            append(GameCopy.hijack(intended: intended))
        }

        state.day += 1
        applyInterest()
        state.location = destination
        rollPrices(for: destination)
        append("Day \(state.day) of \(Catalog.lastDay). \(destination.name).")

        if destination == .bananaStand {
            arriveBananaStand()
        } else {
            rollTravelEvents()
        }

        if checkCompanyTakeover() {
            return
        }
    }

    mutating func resolveEncounter(_ action: EncounterAction) {
        guard !state.isOver, let kind = state.encounter else {
            append("Nobody is talking to you.")
            return
        }
        state.encounter = nil
        switch action {
        case .listen:
            resolveListen(kind)
        case .run:
            resolveRun(kind)
        case .bribe:
            resolveBribe(kind)
        }
    }

    func maxBuy(of good: GoodID) -> Int {
        guard let price = state.prices[good], price > 0 else { return 0 }
        return min(state.cash / price, state.holdRemaining)
    }

    func maxSell(of good: GoodID) -> Int {
        guard state.prices[good] != nil else { return 0 }
        return state.quantity(of: good)
    }

    // MARK: - Internals

    private mutating func arriveBananaStand() {
        state.suitPurchasedThisVisit = false
        advanceSuitTierForVisit()
        pendingToast = (GameCopy.standToastTitle, GameCopy.standToastBody)
        append(GameCopy.standToastTitle)
        append(GameCopy.standToastBody)
        append(GameCopy.standFrozenAlways)
        grantStandArrivalLoot()
        if state.suits >= Catalog.maxSuits {
            state.suitOfferedThisVisit = false
            append(state.suitQuote)
            append(GameCopy.suitAlready)
        } else {
            state.suitOfferedThisVisit = true
            append(GameCopy.suitOnRack(price: state.nextSuitPrice, quote: state.suitQuote))
            if state.ownsSuit {
                append(GameCopy.standWearing(suits: state.suits))
            }
        }
        append("Safe here. The vegans can't find the address.")
    }

    /// No suit: always $1,000. Owning one starts Gob's $3k+ ladder and it climbs per visit.
    private mutating func advanceSuitTierForVisit() {
        if !state.ownsSuit {
            let first = GameCopy.firstSuitOffer
            state.nextSuitPrice = first.price
            state.suitQuote = first.quote
            return
        }
        let index = max(1, state.suitTierIndex)
        let tier = Catalog.suitTier(at: index)
        state.nextSuitPrice = tier.price
        state.suitQuote = tier.quote
        state.suitTierIndex = index + 1
    }

    private mutating func grantStandArrivalLoot() {
        guard state.holdRemaining > 0 else {
            let line = GameCopy.standLootFull
            append(line)
            state.marquee = [MarqueeLine(line)]
            return
        }
        let good = state.rng.pick(Catalog.produceGoods.map(\.id))
        let unit = max(1, Catalog.midPrice(for: good))
        let ideal = max(1, Catalog.standArrivalLootValue / unit)
        let qty = min(state.holdRemaining, ideal)
        addInventory(good, qty)
        let line = GameCopy.standLoot(good: good, quantity: qty, value: Catalog.standArrivalLootValue)
        append(line)
        state.marquee = [MarqueeLine(line)]
    }

    private mutating func leaveBananaStand() {
        // Price climbs on the next arrival, not when you leave.
        state.suitOfferedThisVisit = false
        state.suitPurchasedThisVisit = false
    }

    private mutating func applyInterest() {
        guard state.debt > 0 else { return }
        let interest = (state.debt * Catalog.debtInterestBps) / 10_000
        if interest > 0 {
            state.debt += interest
            append(GameCopy.companyInterest(amount: interest, debt: state.debt))
        }
    }

    private mutating func rollPrices(for location: LocationID) {
        state.prices = [:]
        if location == .bananaStand {
            state.prices[.frozenBananas] = Catalog.frozenBananaPrice
            return
        }
        for id in location.stock {
            let spec = Catalog.spec(for: id)
            state.prices[id] = price(for: spec, at: location)
        }
    }

    private mutating func price(for spec: GoodSpec, at location: LocationID) -> Int {
        let low = spec.minPrice
        let high = spec.maxPrice
        guard high > low else { return low }
        let span = high - low
        switch location {
        case .canalStreet:
            if spec.asianMarket {
                let ceiling = low + Swift.max(0, span / 3)
                return state.rng.int(in: low...Swift.max(low, ceiling))
            }
            let floor = low + (span * 2) / 3
            return state.rng.int(in: Swift.min(floor, high)...high)
        case .keyFood:
            let floor = low + span / 4
            let ceiling = low + (span * 3) / 4
            return state.rng.int(in: floor...Swift.max(floor, ceiling))
        case .communityGarden:
            let ceiling = low + span / 2
            return state.rng.int(in: low...Swift.max(low, ceiling))
        default:
            return state.rng.int(in: low...high)
        }
    }

    private mutating func rollTravelEvents() {
        var heat = heatChanceOverride ?? computedHeatChance()
        if state.pendingHeatBoost > 0 {
            heat = min(0.85, heat + state.pendingHeatBoost)
            state.pendingHeatBoost = 0
        }
        let hunter = state.location.hunter
        let heatHits = hunter != nil && state.rng.chance(heat)
        let flavorChance = flavorChanceOverride ?? Catalog.flavorEventChance
        let flavorHits = state.rng.chance(flavorChance)
        let flavorKind = flavorHits ? pickFlavorKind() : nil

        // Mugging + vegans on the same Jet is two robberies. Heat wins; skip the alley.
        if let flavorKind, !(heatHits && flavorKind.blocksHeat) {
            applyFlavorEvent(flavorKind)
        }

        if heatHits, let hunter {
            state.encounter = hunter
            let count = max(1, GameCopy.veganSceneCount)
            state.veganSceneIndex = state.rng.int(in: 0...(count - 1))
            let line = GameCopy.veganLine(scene: state.veganSceneIndex)
            append(line)
            state.marquee = state.marquee + [
                MarqueeLine(line),
                MarqueeLine(GameCopy.encounterPrompt),
            ]
        }
    }

    private func computedHeatChance() -> Double {
        let fill = Double(state.unitsHeld) / Double(max(1, state.holdLimit))
        let coke = Double(state.quantity(of: .frozenBananas)) / Double(max(1, state.holdLimit))
        return min(0.55, 0.10 + 0.20 * fill + 0.28 * coke)
    }

    private mutating func pickFlavorKind() -> Catalog.FlavorKind {
        flavorKindOverride ?? state.rng.pickWeighted(Catalog.flavorWeights.map { ($0.kind, $0.weight) })
    }

    private mutating func fireFlavorEvent() {
        applyFlavorEvent(pickFlavorKind())
    }

    private mutating func applyFlavorEvent(_ kind: Catalog.FlavorKind) {
        switch kind {
        case .priceBottomed:
            eventPriceBottomed()
        case .priceHigh:
            eventPriceHigh()
        case .priceFlooded:
            eventPriceFlooded()
        case .priceBust:
            eventPriceBust()
        case .foundCrate:
            eventFoundCrate()
        case .foundCash:
            eventFoundCash()
        case .mugging:
            eventMugging()
        case .tipOff:
            eventTipOff()
        case .company:
            eventCompanyCallback()
        case .doctor:
            eventProduceDoctor()
        }
    }

    private mutating func eventPriceBottomed() {
        guard let good = randomPricedGood() else { return }
        let spec = Catalog.spec(for: good)
        state.prices[good] = spec.minPrice
        let line = GameCopy.priceBottomed(good)
        append(line)
        state.marquee = [MarqueeLine(line)]
    }

    private mutating func eventPriceHigh() {
        guard let good = randomPricedGood() else { return }
        let spec = Catalog.spec(for: good)
        state.prices[good] = spec.maxPrice
        let line = GameCopy.priceHigh(good)
        append(line)
        state.marquee = [MarqueeLine(line)]
    }

    private mutating func eventPriceFlooded() {
        guard let good = randomPricedGood() else { return }
        let spec = Catalog.spec(for: good)
        let span = spec.maxPrice - spec.minPrice
        state.prices[good] = spec.minPrice + max(0, span / 10)
        let line = GameCopy.priceFlooded(good)
        append(line)
        state.marquee = [MarqueeLine(line)]
    }

    private mutating func eventPriceBust() {
        guard let good = randomPricedGood() else { return }
        let spec = Catalog.spec(for: good)
        let span = spec.maxPrice - spec.minPrice
        state.prices[good] = min(spec.maxPrice, spec.minPrice + (span * 9) / 10)
        let line = GameCopy.priceBust(good)
        append(line)
        state.marquee = [MarqueeLine(line)]
    }

    private mutating func eventFoundCrate() {
        let good = state.rng.pick(Catalog.produceGoods.map(\.id))
        let qty = min(state.holdRemaining, state.rng.int(in: 2...8))
        if qty > 0 {
            addInventory(good, qty)
            let line = GameCopy.foundCrate(good, quantity: qty)
            append(line)
            state.marquee = [MarqueeLine(line)]
        } else {
            let line = GameCopy.foundCrateNoRoom(good)
            append(line)
            state.marquee = [MarqueeLine(line)]
        }
    }

    private mutating func eventFoundCash() {
        let amount = state.rng.int(in: 40...220)
        state.cash += amount
        let line = GameCopy.foundCash(amount)
        append(line)
        state.marquee = [MarqueeLine(line)]
    }

    private mutating func eventMugging() {
        let protection = state.ownsSuit ? 0.55 : 1.0
        if state.unitsHeld > 0, state.rng.chance(0.45) {
            let stolen = stealReturning(runFail: false)
            let head = GameCopy.muggingFruit
            append(head)
            state.marquee = [.bad(head)] + stolen
            return
        }
        let take = min(
            Catalog.maxCashSteal,
            min(state.cash, max(25, Int(Double(state.cash) * Catalog.muggingCashFraction * protection)))
        )
        if take > 0 {
            state.cash -= take
            let line = GameCopy.muggingCash(take)
            append(line)
            state.marquee = [.bad(line)]
        } else {
            let line = GameCopy.muggingEmpty
            append(line)
            state.marquee = [.bad(line)]
        }
    }

    private mutating func eventTipOff() {
        state.pendingHeatBoost = Catalog.tipOffHeatBoost
        let line = state.rng.pick(GameCopy.tipOff)
        append(line)
        state.marquee = [MarqueeLine(line)]
    }

    private mutating func eventCompanyCallback() {
        let arrive = state.rng.pick(GameCopy.companyVisit)
        append(arrive)
        guard state.debt > 0, state.cash > 0 else {
            append(GameCopy.companyVisitBroke)
            state.marquee = [MarqueeLine(arrive), MarqueeLine(GameCopy.companyVisitBroke)]
            return
        }
        let slice = min(state.cash, max(50, state.debt / 20))
        state.cash -= slice
        state.debt = max(0, state.debt - slice)
        let collect = GameCopy.companyVisitCollect(
            amount: slice,
            cash: state.cash,
            debt: state.debt
        )
        append(collect)
        state.marquee = [MarqueeLine(arrive), .bad(collect)]
    }

    private mutating func eventProduceDoctor() {
        let fee = min(state.cash, state.rng.int(in: 30...120))
        if fee > 0 {
            state.cash -= fee
            let line = GameCopy.produceDoctor(fee)
            append(line)
            state.marquee = [.bad(line)]
        } else {
            let line = GameCopy.produceDoctorBroke
            append(line)
            state.marquee = [MarqueeLine(line)]
        }
    }

    private mutating func resolveListen(_: EncounterKind) {
        var beats: [MarqueeLine] = []
        let scene = state.veganSceneIndex
        let rant = state.rng.pick(GameCopy.veganListenRants(scene: scene))
        append(rant)
        beats.append(MarqueeLine(rant))
        if state.rng.chance(0.65) {
            let ok = state.rng.pick(GameCopy.veganListenOk(scene: scene))
            append(ok)
            beats.append(MarqueeLine(ok))
        } else {
            let fail = state.rng.pick(GameCopy.veganListenFail(scene: scene))
            append(fail)
            beats.append(.bad(fail))
            beats.append(contentsOf: stealReturning(runFail: false))
        }
        state.marquee = beats
    }

    private mutating func resolveRun(_: EncounterKind) {
        var beats: [MarqueeLine] = []
        let scene = state.veganSceneIndex
        if state.rng.chance(0.50) {
            let ok = state.rng.pick(GameCopy.veganRunOk(scene: scene))
            append(ok)
            beats.append(MarqueeLine(ok))
        } else {
            let fail = state.rng.pick(GameCopy.veganRunFail(scene: scene))
            append(fail)
            beats.append(.bad(fail))
            beats.append(contentsOf: stealReturning(runFail: true))
        }
        state.marquee = beats
    }

    private mutating func resolveBribe(_: EncounterKind) {
        var beats: [MarqueeLine] = []
        let scene = state.veganSceneIndex
        let cost = bribeCost()
        if state.cash < cost {
            let line = GameCopy.bribeShort(cash: state.cash, want: cost)
            append(line)
            beats.append(.bad(line))
            let fail = state.rng.pick(GameCopy.veganBribeFail(scene: scene))
            append(fail)
            beats.append(.bad(fail))
            beats.append(contentsOf: stealReturning(runFail: false))
            state.marquee = beats
            return
        }
        state.cash -= cost
        let paid = GameCopy.bribePaid(cost)
        append(paid)
        beats.append(MarqueeLine(paid))
        let ok = state.rng.pick(GameCopy.veganBribeOk(scene: scene))
        append(ok)
        beats.append(MarqueeLine(ok))
        state.marquee = beats
    }

    private func bribeCost() -> Int {
        let fromGoods = state.inventoryValue / 8
        let raw = max(Catalog.minBribe, fromGoods + 50)
        return min(Catalog.maxBribe, raw)
    }

    @discardableResult
    private mutating func stealReturning(runFail: Bool) -> [MarqueeLine] {
        var weighted: [GoodID] = []
        for (good, qty) in state.inventory where qty > 0 {
            let weight = good == .frozenBananas ? 2 : 1
            for _ in 0..<weight {
                weighted.append(good)
            }
        }
        if weighted.isEmpty {
            let cashTake = min(
                Catalog.maxCashSteal,
                min(state.cash, max(20, Int(Double(state.cash) * Catalog.cashStealFraction * (runFail ? 1.25 : 1.0))))
            )
            if cashTake > 0 {
                state.cash -= cashTake
                let line = GameCopy.stoleCash(cashTake)
                append(line)
                return [.bad(line)]
            }
            let line = GameCopy.stoleNothing
            append(line)
            return [MarqueeLine(line)]
        }
        let good = state.rng.pick(weighted)
        let held = state.quantity(of: good)
        let cap = Catalog.stealCap(for: good, runFail: runFail, suited: state.ownsSuit)
        let take = min(held, state.rng.int(in: 1...cap))
        addInventory(good, -take)
        let line = GameCopy.stole(good, quantity: take)
        append(line)
        return [.bad(line)]
    }

    private mutating func steal(runFail: Bool) {
        _ = stealReturning(runFail: runFail)
    }

    private mutating func checkCompanyTakeover() -> Bool {
        if state.debt >= 20_000, state.cash == 0, state.unitsHeld == 0, state.day >= 5 {
            finishRun(takenByCompany: true)
            return true
        }
        return false
    }

    private mutating func finishRun(takenByCompany: Bool) {
        state.isOver = true
        state.encounter = nil
        state.endedByCompany = takenByCompany
        if takenByCompany {
            append(GameCopy.companyTakeover)
        }
        let ending = GameCopy.ending(rank: state.rank, netWorth: state.netWorth, suits: state.suits)
        for line in ending {
            append(line)
        }
        var marquee: [MarqueeLine] = []
        if takenByCompany {
            marquee.append(.bad(GameCopy.companyTakeover))
        }
        marquee.append(contentsOf: ending.map { MarqueeLine($0) })
        state.marquee = marquee
    }

    /// Cheapest crates first, so a full van doesn't trap the suit at the Stand.
    private mutating func dumpOverflow(over capacity: Int) -> String? {
        var extra = state.unitsHeld - capacity
        guard extra > 0 else { return nil }
        var parts: [String] = []
        let cheapest = Catalog.goods.sorted { $0.minPrice < $1.minPrice }.map(\.id)
        for good in cheapest {
            guard extra > 0 else { break }
            let have = state.quantity(of: good)
            guard have > 0 else { continue }
            let take = min(have, extra)
            addInventory(good, -take)
            extra -= take
            parts.append("\(take) \(Catalog.name(for: good))")
        }
        guard !parts.isEmpty else { return nil }
        return GameCopy.suitDumped(parts.joined(separator: ", "))
    }

    private mutating func addInventory(_ good: GoodID, _ delta: Int) {
        let next = state.quantity(of: good) + delta
        if next <= 0 {
            state.inventory[good] = nil
        } else {
            state.inventory[good] = next
        }
    }

    private mutating func randomPricedGood() -> GoodID? {
        let ids = state.goodsOnSale
        guard !ids.isEmpty else { return nil }
        return state.rng.pick(ids)
    }

    private func busyLine() -> String {
        if state.isOver { return "The run is over." }
        if state.encounter != nil { return "They're still talking. LISTEN, RUN, or BRIBE." }
        return "Not now."
    }

    private mutating func append(_ line: String) {
        guard !line.isEmpty else { return }
        state.log.append(line)
        if state.log.count > Catalog.logCap {
            state.log.removeFirst(state.log.count - Catalog.logCap)
        }
    }
}
