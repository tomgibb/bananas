import Foundation

/// Player-facing BananaWars language. Edit `Resources/Copy.json`, then rebuild.
enum GameCopy {
    private static let file = CopyFile.load()

    static var intro: [String] {
        file.intro.map(Self.catalogTokens)
    }

    static var standToastTitle: String { file.stand.toastTitle }
    static var standToastBody: String { file.stand.toastBody }

    static var helpTitle: String { file.help.title }

    /// Rules + per-SKU blurbs with live catalog price bands.
    static var helpBody: [String] {
        var lines = file.help.rules.map(Self.catalogTokens)
        lines.append("— Produce —")
        for spec in Catalog.goods {
            let blurb = file.help.produce[spec.id.rawValue]
                ?? "Weird produce. Prices move."
            let band = "\(Money.format(spec.minPrice))–\(Money.format(spec.maxPrice))"
            let standNote = spec.id == .frozenBananas
                ? " Stand lock: \(Money.format(Catalog.frozenBananaPrice))."
                : ""
            let canal = spec.asianMarket ? " Canal-cheap." : ""
            lines.append(
                catalogTokens("\(spec.name) (\(band)): \(blurb)\(canal)\(standNote)")
            )
        }
        return lines
    }

    private static var vegan: CopyFile.Heat.Vegan { file.heat.vegan }

    static var encounterPrompt: String { vegan.prompt }
    static var veganSceneCount: Int { vegan.orderedScenes.count }

    static func veganLine(scene: Int) -> String { veganScene(at: scene).line }
    static func veganListenRants(scene: Int) -> [String] { veganScene(at: scene).listen.rant }
    static func veganListenOk(scene: Int) -> [String] { veganScene(at: scene).listen.ok }
    static func veganListenFail(scene: Int) -> [String] { veganScene(at: scene).listen.fail }
    static func veganRunOk(scene: Int) -> [String] { veganScene(at: scene).run.ok }
    static func veganRunFail(scene: Int) -> [String] { veganScene(at: scene).run.fail }
    static func veganBribeOk(scene: Int) -> [String] { veganScene(at: scene).bribe.ok }
    static func veganBribeFail(scene: Int) -> [String] { veganScene(at: scene).bribe.fail }

    fileprivate static func veganScene(at index: Int) -> CopyFile.Heat.Vegan.Scene {
        let scenes = vegan.orderedScenes
        guard !scenes.isEmpty else {
            return CopyFile.Heat.Vegan.Scene.empty
        }
        return scenes[max(0, min(index, scenes.count - 1))]
    }
    static var tipOff: [String] { file.street.tipOff }

    static var muggingFruit: String { file.street.muggingFruit }
    static var muggingEmpty: String { file.street.muggingEmpty }
    static var produceDoctorBroke: String { file.street.produceDoctorBroke }
    static var standLootFull: String { file.stand.lootFull }
    static var standFrozenAlways: String { catalogTokens(file.stand.frozenAlways) }
    static var stoleNothing: String { vegan.took.nothing }

    static var companyPayWrongPlace: String { file.company.payWrongPlace }
    static var companyPayClean: String { file.company.payClean }
    static var companyPayBroke: String { file.company.payBroke }
    static var companyVisitBroke: String { file.company.visitBroke }
    static var companyTakeover: String { file.company.takeover }
    static var companyVisit: [String] { file.company.visit }

    static var suitAlready: String { file.stand.suitAlready }
    static var suitGone: String { file.stand.suitGone }
    static var suitWrongPlace: String { file.stand.suitWrongPlace }
    static var suitSellWrongPlace: String { file.stand.suitSellWrongPlace }
    static var suitNotWearing: String { file.stand.suitNotWearing }

    /// First coat is a fixed $1,000. Quote lives with the other Gob bits in `Copy.json`.
    static var firstSuitOffer: (price: Int, quote: String) {
        let quote = file.stand.suitTiers.first?.quote ?? ""
        return (Catalog.firstSuitPrice, quote)
    }

    static func suitTier(at index: Int) -> (price: Int, quote: String) {
        let tiers = file.stand.suitTiers
        if index == 0 {
            return firstSuitOffer
        }
        if tiers.indices.contains(index) {
            return (tiers[index].price, tiers[index].quote)
        }
        let last = tiers.last ?? CopyFile.SuitTier(price: 6_300, quote: "")
        let extra = max(0, index - max(tiers.count - 1, 0))
        let price = last.price + Catalog.suitPriceStep * extra
        return (price, fill(file.stand.suitOverflow, ["price": Money.format(price)]))
    }

    static func priceBottomed(_ good: GoodID) -> String {
        fill(file.prices.bottomed, ["good": Catalog.name(for: good)])
    }

    static func priceHigh(_ good: GoodID) -> String {
        fill(file.prices.high, ["good": Catalog.name(for: good)])
    }

    static func priceFlooded(_ good: GoodID) -> String {
        fill(file.prices.flooded, ["good": Catalog.name(for: good)])
    }

    static func priceBust(_ good: GoodID) -> String {
        fill(file.prices.bust, ["good": Catalog.name(for: good)])
    }

    static func foundCrate(_ good: GoodID, quantity: Int) -> String {
        fill(file.street.foundCrate, [
            "good": Catalog.name(for: good),
            "qty": "\(quantity)",
        ])
    }

    static func foundCrateNoRoom(_ good: GoodID) -> String {
        fill(file.street.foundCrateNoRoom, ["good": Catalog.name(for: good)])
    }

    static func foundCash(_ amount: Int) -> String {
        fill(file.street.foundCash, ["amount": Money.format(amount)])
    }

    static func muggingCash(_ amount: Int) -> String {
        fill(file.street.muggingCash, ["amount": Money.format(amount)])
    }

    static func companyPay(amount: Int, debt: Int) -> String {
        fill(file.company.pay, [
            "amount": Money.format(amount),
            "debt": Money.format(debt),
        ])
    }

    static func companyInterest(amount: Int, debt: Int) -> String {
        fill(file.company.interest, [
            "amount": Money.format(amount),
            "debt": Money.format(debt),
        ])
    }

    static func companyVisitCollect(amount: Int, cash: Int, debt: Int) -> String {
        fill(file.company.visitCollect, [
            "amount": Money.format(amount),
            "cash": Money.format(cash),
            "debt": Money.format(debt),
        ])
    }

    static func produceDoctor(_ amount: Int) -> String {
        fill(file.street.produceDoctor, ["amount": Money.format(amount)])
    }

    static func standLoot(good: GoodID, quantity: Int, value: Int) -> String {
        fill(file.stand.loot, [
            "good": Catalog.name(for: good),
            "qty": "\(quantity)",
            "amount": Money.format(value),
        ])
    }

    static func hijack(intended: LocationID) -> String {
        fill(file.stand.hijack, ["location": intended.name])
    }

    static func stole(_ good: GoodID, quantity: Int) -> String {
        fill(vegan.took.fruit, [
            "good": Catalog.name(for: good),
            "qty": "\(quantity)",
        ])
    }

    static func stoleCash(_ amount: Int) -> String {
        fill(vegan.took.cash, ["amount": Money.format(amount)])
    }

    static func bribePaid(_ amount: Int) -> String {
        fill(vegan.bribePaid, ["amount": Money.format(amount)])
    }

    static func bribeBounced(_ amount: Int) -> String {
        fill(vegan.bribeBounced, ["amount": Money.format(amount)])
    }

    static func bribeShort(cash: Int, want: Int) -> String {
        fill(vegan.bribeShort, [
            "cash": Money.format(cash),
            "amount": Money.format(want),
        ])
    }

    static func suitOnRack(price: Int, quote: String) -> String {
        fill(file.stand.suitOnRack, [
            "price": Money.format(price),
            "quote": quote,
        ])
    }

    static func standWearing(suits: Int) -> String {
        fill(file.stand.wearing, [
            "suits": "\(suits)",
            "bonus": "\(Catalog.nextSuitHoldBonus(owned: suits))",
        ])
    }

    static func suitBought(price: Int, bonus: Int, hold: Int) -> String {
        fill(file.stand.suitBought, [
            "price": Money.format(price),
            "bonus": "\(bonus)",
            "hold": "\(hold)",
        ])
    }

    static func suitSold(price: Int) -> String {
        fill(file.stand.suitSold, ["price": Money.format(price)])
    }

    static func suitDumped(_ dumped: String) -> String {
        fill(file.stand.suitDumped, ["dumped": dumped])
    }

    static func suitTooPoor(price: Int, cash: Int) -> String {
        fill(file.stand.suitTooPoor, [
            "price": Money.format(price),
            "cash": Money.format(cash),
        ])
    }

    static func suitLeftWithoutBuying(oldPrice: Int, newPrice: Int, quote: String) -> String {
        fill(file.stand.suitLeft, [
            "oldPrice": Money.format(oldPrice),
            "newPrice": Money.format(newPrice),
            "quote": quote,
        ])
    }

    static func ending(rank: Rank, netWorth: Int, suits: Int) -> [String] {
        let money = Money.format(netWorth)
        let suitLine = suits == 0
            ? file.stand.suitLineNone
            : fill(file.stand.suitLineWearing, ["suits": "\(suits)"])
        let lines: [String]
        switch rank {
        case .kingpin: lines = file.endings.kingpin
        case .produceMagnate: lines = file.endings.produceMagnate
        case .marketDipper: lines = file.endings.marketDipper
        case .crateRunner: lines = file.endings.crateRunner
        case .cartKid: lines = file.endings.cartKid
        }
        return lines.map {
            fill($0, [
                "money": money,
                "suitLine": suitLine,
            ])
        }
    }

    private static func catalogTokens(_ text: String) -> String {
        fill(text, [
            "frozen": Money.format(Catalog.frozenBananaPrice),
            "startingDebt": Money.format(Catalog.startingDebt),
            "holdBonus": "25 / +50 / +100",
            "lootValue": Money.format(Catalog.standArrivalLootValue),
        ])
    }

    private static func fill(_ template: String, _ vars: [String: String]) -> String {
        vars.reduce(template) { partial, pair in
            partial.replacingOccurrences(of: "{\(pair.key)}", with: pair.value)
        }
    }
}

private struct CopyFile: Codable {
    var intro: [String]
    var help: Help
    var stand: Stand
    var company: Company
    var prices: Prices
    var street: Street
    var heat: Heat
    var endings: Endings

    struct Help: Codable {
        var title: String
        var rules: [String]
        var produce: [String: String]
    }

    struct SuitTier: Codable {
        var price: Int
        var quote: String
    }

    struct Stand: Codable {
        var toastTitle: String
        var toastBody: String
        var hijack: String
        var loot: String
        var lootFull: String
        var frozenAlways: String
        var wearing: String
        var suitTiers: [SuitTier]
        var suitOverflow: String
        var suitOnRack: String
        var suitBought: String
        var suitSold: String
        var suitDumped: String
        var suitLeft: String
        var suitAlready: String
        var suitGone: String
        var suitTooPoor: String
        var suitWrongPlace: String
        var suitSellWrongPlace: String
        var suitNotWearing: String
        var suitLineNone: String
        var suitLineWearing: String
    }

    struct Company: Codable {
        var pay: String
        var payWrongPlace: String
        var payClean: String
        var payBroke: String
        var interest: String
        var visit: [String]
        var visitCollect: String
        var visitBroke: String
        var takeover: String
    }

    struct Prices: Codable {
        var bottomed: String
        var high: String
        var flooded: String
        var bust: String
    }

    struct Street: Codable {
        var foundCrate: String
        var foundCrateNoRoom: String
        var foundCash: String
        var muggingFruit: String
        var muggingCash: String
        var muggingEmpty: String
        var tipOff: [String]
        var produceDoctor: String
        var produceDoctorBroke: String
    }

    struct Heat: Codable {
        var vegan: Vegan

        struct Vegan: Codable {
            var prompt: String
            var bribePaid: String
            var bribeBounced: String
            var bribeShort: String
            var took: Took
            var scenes: [String: Scene]

            var orderedScenes: [Scene] {
                scenes.keys.compactMap(Int.init).sorted().compactMap { scenes[String($0)] }
            }

            struct Scene: Codable {
                var line: String
                var listen: Listen
                var run: Outcome
                var bribe: Outcome

                static let empty = Scene(
                    line: "Trouble.",
                    listen: Listen(rant: ["…"], ok: ["…"], fail: ["…"]),
                    run: Outcome(ok: ["…"], fail: ["…"]),
                    bribe: Outcome(ok: ["…"], fail: ["…"])
                )
            }

            struct Listen: Codable {
                var rant: [String]
                var ok: [String]
                var fail: [String]
            }

            struct Outcome: Codable {
                var ok: [String]
                var fail: [String]
            }

            struct Took: Codable {
                var fruit: String
                var cash: String
                var nothing: String
            }
        }
    }

    struct Endings: Codable {
        var kingpin: [String]
        var produceMagnate: [String]
        var marketDipper: [String]
        var crateRunner: [String]
        var cartKid: [String]
    }

    static func load() -> CopyFile {
        let url = Bundle.module.url(forResource: "Copy", withExtension: "json")
        if let url,
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(CopyFile.self, from: data)
        {
            return decoded
        }
        assertionFailure("BananaWars Copy.json missing or invalid — using empty fallbacks")
        return .empty
    }

    private static let empty = CopyFile(
        intro: [],
        help: Help(title: "Help", rules: [], produce: [:]),
        stand: Stand(
            toastTitle: "",
            toastBody: "",
            hijack: "Diverted from {location}.",
            loot: "{qty} {good} (~{amount}).",
            lootFull: "Full.",
            frozenAlways: "Frozen bananas: {frozen}.",
            wearing: "Wearing it.",
            suitTiers: [
                SuitTier(
                    price: 1_000,
                    quote: "Yeah, like I'm going to spill coffee all over this $1,000 suit! COME ON!"
                ),
            ],
            suitOverflow: "Yeah, like I'm going to risk this {price} suit! COME ON!",
            suitOnRack: "{quote}",
            suitBought: "Bought {price}. +{bonus} pockets. Hold {hold}.",
            suitSold: "Sold {price}.",
            suitDumped: "Dumped {dumped}.",
            suitLeft: "Left {oldPrice} → {newPrice}. {quote}",
            suitAlready: "Three suits. Gob is out of pockets.",
            suitGone: "Suit gone.",
            suitTooPoor: "Wants {price}. Have {cash}.",
            suitWrongPlace: "Banana Stand only.",
            suitSellWrongPlace: "Sell at the Stand.",
            suitNotWearing: "No suit.",
            suitLineNone: "No suit.",
            suitLineWearing: "Wearing {suits}.",
        ),
        company: Company(
            pay: "Paid {amount}. Debt {debt}.",
            payWrongPlace: "Pay at Hunts Point.",
            payClean: "Note clean.",
            payBroke: "No cash.",
            interest: "Interest {amount}. Debt {debt}.",
            visit: ["The Company visited."],
            visitCollect: "Took {amount}. Debt {debt}.",
            visitBroke: "Empty pockets.",
            takeover: "The Company took the stand."
        ),
        prices: Prices(
            bottomed: "{good} bottomed.",
            high: "{good} high.",
            flooded: "{good} flooded.",
            bust: "{good} bust."
        ),
        street: Street(
            foundCrate: "Found {qty} {good}.",
            foundCrateNoRoom: "No room.",
            foundCash: "Found {amount}.",
            muggingFruit: "Mugged.",
            muggingCash: "Lost {amount}.",
            muggingEmpty: "Empty pockets.",
            tipOff: ["Tip."],
            produceDoctor: "Doctor {amount}.",
            produceDoctorBroke: "Broke doctor."
        ),
        heat: Heat(
            vegan: Heat.Vegan(
                prompt: "Will you L>isten, R>un, or B>ribe?",
                bribePaid: "Bribe {amount}.",
                bribeBounced: "Bribe {amount}. Bounced.",
                bribeShort: "Offered {cash}. Wanted {amount}.",
                took: Heat.Vegan.Took(
                    fruit: "Lost {qty} {good}.",
                    cash: "Lost {amount}.",
                    nothing: "Nothing to take."
                ),
                scenes: [
                    "1": Heat.Vegan.Scene.empty,
                ]
            )
        ),
        endings: Endings(
            kingpin: ["Kingpin. {money}. {suitLine}"],
            produceMagnate: ["Magnate. {money}. {suitLine}"],
            marketDipper: ["Dipper. {money}. {suitLine}"],
            crateRunner: ["Runner. {money}. {suitLine}"],
            cartKid: ["Cart Kid. {money}. {suitLine}"]
        )
    )
}
