import AppKit
import AppPlugins
import ChatCore
import ClassicUI

/// Dopewars terminal: grey frame, black panels, soft yellow type, lettered markets.
final class BananaWarsController: NSViewController, PluginContentControlling {
    private static let saveKey = "save"
    private static let letters = Array("ABCDEFGHIJ")

    private enum InputMode: Equatable {
        case idle
        case buyPick
        case sellPick
        case dumpPick
        case jetPick
        case qty(action: QtyAction, good: GoodID)
        case confirmNewGame
    }

    private enum QtyAction: Equatable {
        case buy
        case sell
        case dump
    }

    private var appearance: Appearance
    private let defaults: PluginDefaults
    private var engine: GameEngine
    private var mode: InputMode = .idle
    private var qtyBuffer = ""
    private var keyMonitor: Any?
    private var showingHelp = false

    private var terminal: BananaWarsTerminalView?

    init(appearance: Appearance, defaults: PluginDefaults) {
        self.appearance = appearance
        self.defaults = defaults
        if let json = defaults.string(forKey: Self.saveKey), let saved = GameState.from(json: json) {
            self.engine = GameEngine(state: saved)
        } else {
            self.engine = GameEngine.newGame(seed: UInt64.random(in: 1...UInt64.max))
        }
        super.init(nibName: nil, bundle: nil)
        persist()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
    }

    override func loadView() {
        let terminal = BananaWarsTerminalView(frame: NSRect(x: 0, y: 0, width: 760, height: 560))
        terminal.translatesAutoresizingMaskIntoConstraints = false
        self.terminal = terminal
        view = terminal
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        terminal?.onToastDismiss = { [weak self] in
            self?.dismissToast()
        }
        refresh()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(terminal)
        installKeyMonitor()
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    func applyAppearance(_ appearance: Appearance) {
        self.appearance = appearance
        // Host may call this before loadView; terminal look is fixed either way.
        refresh()
    }

    private func persist() {
        defaults.set(engine.state.jsonString(), forKey: Self.saveKey)
    }

    private func mutate(_ body: (inout GameEngine) -> Void) {
        body(&engine)
        persist()
        refresh()
    }

    private func dismissToast() {
        if showingHelp {
            showingHelp = false
            refresh()
            return
        }
        engine.clearToast()
        refresh()
    }

    private func showHelp() {
        showingHelp = true
        refresh()
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.view.window?.isKeyWindow == true else { return event }
            if self.handleKey(event) {
                return nil
            }
            return event
        }
    }

    private func goodsList() -> [GoodID] {
        engine.state.goodsOnSale
    }

    private func letter(for index: Int) -> Character? {
        guard Self.letters.indices.contains(index) else { return nil }
        return Self.letters[index]
    }

    private enum MarketPick: Equatable {
        case good(GoodID)
        case suit
    }

    private func buyPicks() -> [MarketPick] {
        var picks = goodsList().map { MarketPick.good($0) }
        if engine.state.location == .bananaStand {
            if engine.state.ownsSuit
                || (engine.state.suitOfferedThisVisit
                    && !engine.state.suitPurchasedThisVisit
                    && engine.state.suits < Catalog.maxSuits)
            {
                picks.append(.suit)
            }
        }
        return picks
    }

    /// Anything in the cooler — including Stand loot that has no local price.
    private func dumpPicks() -> [MarketPick] {
        Catalog.goods.map(\.id)
            .filter { engine.state.quantity(of: $0) > 0 }
            .map { MarketPick.good($0) }
    }

    private func activePicks() -> [MarketPick] {
        switch mode {
        case .dumpPick: return dumpPicks()
        default: return buyPicks()
        }
    }

    private func pick(forLetter char: Character) -> MarketPick? {
        let upper = Character(char.uppercased())
        guard let index = Self.letters.firstIndex(of: upper) else { return nil }
        let picks = activePicks()
        guard picks.indices.contains(index) else { return nil }
        return picks[index]
    }

    private func jetTargets() -> [LocationID] {
        engine.travelOptions
    }

    @discardableResult
    private func handleKey(_ event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command) { return false }

        let chars = event.charactersIgnoringModifiers ?? ""
        guard let raw = chars.first else { return false }

        if engine.pendingToast != nil || showingHelp {
            if raw == "\r" || raw == "\n" || raw == "\u{1b}" || raw.lowercased() == "o" {
                dismissToast()
                return true
            }
            if terminal?.handleToastScroll(event) == true {
                return true
            }
            return true
        }

        if case .qty(let action, let good) = mode {
            return handleQtyKey(raw, action: action, good: good, event: event)
        }

        if engine.state.encounter != nil {
            return handleEncounterKey(raw)
        }

        if engine.state.isOver {
            if raw.lowercased() == "n" || raw == "\r" || raw == "\n" {
                startNewGame()
                return true
            }
            return true
        }

        switch mode {
        case .idle:
            return handleIdleKey(raw)
        case .buyPick:
            return handlePickKey(raw, action: .buy)
        case .sellPick:
            return handlePickKey(raw, action: .sell)
        case .dumpPick:
            return handlePickKey(raw, action: .dump)
        case .jetPick:
            return handleJetPick(raw)
        case .confirmNewGame:
            if raw.lowercased() == "n" || raw == "\r" || raw == "\n" {
                startNewGame()
                return true
            }
            mode = .idle
            refresh()
            return true
        case .qty:
            return false
        }
    }

    private func handleIdleKey(_ raw: Character) -> Bool {
        let key = raw.lowercased()
        switch key {
        case "b":
            mode = .buyPick
            refresh()
            return true
        case "s":
            mode = .sellPick
            refresh()
            return true
        case "d":
            mode = .dumpPick
            refresh()
            return true
        case "j":
            if engine.state.day >= Catalog.lastDay {
                mutate { $0.jet(to: $0.state.location) }
                mode = .idle
                return true
            }
            mode = .jetPick
            refresh()
            return true
        case "p":
            mutate { $0.payCompany() }
            return true
        case "u":
            mutate { $0.buySuit() }
            return true
        case "k":
            mutate { $0.sellSuit() }
            return true
        case "h":
            showHelp()
            return true
        case "n":
            mode = .confirmNewGame
            refresh()
            return true
        case "\u{1b}":
            mode = .idle
            refresh()
            return true
        default:
            return false
        }
    }

    private func handlePickKey(_ raw: Character, action: QtyAction) -> Bool {
        if raw == "\u{1b}" {
            mode = .idle
            refresh()
            return true
        }
        guard let pick = pick(forLetter: raw) else {
            return true
        }
        if case .suit = pick {
            mode = .idle
            switch action {
            case .buy:
                mutate { $0.buySuit() }
            case .sell:
                mutate { $0.sellSuit() }
            case .dump:
                mutate { $0.state.log.append("You can't dump a suit. Sell it at the Stand.") }
            }
            return true
        }
        guard case .good(let good) = pick else { return true }
        qtyBuffer = ""
        mode = .qty(action: action, good: good)
        refresh()
        return true
    }

    private func handleJetPick(_ raw: Character) -> Bool {
        if raw == "\u{1b}" {
            mode = .idle
            refresh()
            return true
        }
        let targets = jetTargets()
        if let digit = Int(String(raw)), let dest = LocationID(tag: digit), targets.contains(dest) {
            mode = .idle
            mutate { $0.jet(to: dest) }
            return true
        }
        if let index = Self.letters.firstIndex(of: Character(raw.uppercased())),
           targets.indices.contains(index)
        {
            let dest = targets[index]
            mode = .idle
            mutate { $0.jet(to: dest) }
            return true
        }
        return true
    }

    private func handleQtyKey(_ raw: Character, action: QtyAction, good: GoodID, event: NSEvent) -> Bool {
        if raw == "\u{1b}" {
            mode = .idle
            qtyBuffer = ""
            refresh()
            return true
        }
        if raw == "\r" || raw == "\n" {
            commitQty(action: action, good: good)
            return true
        }
        if event.keyCode == 51 { // delete
            if !qtyBuffer.isEmpty {
                qtyBuffer.removeLast()
                refresh()
            }
            return true
        }
        if raw == "m" || raw == "M" {
            qtyBuffer = "max"
            commitQty(action: action, good: good)
            return true
        }
        if raw.isNumber {
            qtyBuffer.append(raw)
            refresh()
            return true
        }
        return true
    }

    private func commitQty(action: QtyAction, good: GoodID) {
        let max: Int
        switch action {
        case .buy: max = engine.maxBuy(of: good)
        case .sell: max = engine.maxSell(of: good)
        case .dump: max = engine.state.quantity(of: good)
        }
        let qty: Int
        if qtyBuffer.isEmpty || qtyBuffer.lowercased() == "max" {
            qty = max
        } else if let parsed = Int(qtyBuffer) {
            qty = parsed
        } else {
            mutate { $0.state.log.append("Qty needs to be a number (or M for max).") }
            mode = .idle
            qtyBuffer = ""
            return
        }
        mode = .idle
        qtyBuffer = ""
        mutate { engine in
            switch action {
            case .buy: engine.buy(good: good, quantity: qty)
            case .sell: engine.sell(good: good, quantity: qty)
            case .dump: engine.dump(good: good, quantity: qty)
            }
        }
    }

    private func handleEncounterKey(_ raw: Character) -> Bool {
        switch raw.lowercased() {
        case "l":
            mutate { $0.resolveEncounter(.listen) }
            mode = .idle
            return true
        case "r":
            mutate { $0.resolveEncounter(.run) }
            mode = .idle
            return true
        case "b":
            mutate { $0.resolveEncounter(.bribe) }
            mode = .idle
            return true
        default:
            return true
        }
    }

    private func startNewGame() {
        showingHelp = false
        engine = GameEngine.newGame(seed: UInt64.random(in: 1...UInt64.max))
        mode = .idle
        qtyBuffer = ""
        persist()
        refresh()
    }

    private func refresh() {
        guard let terminal else { return }
        let state = engine.state
        terminal.headerLeft = "Day \(state.day) of \(Catalog.lastDay)"
        terminal.headerRight = "Space \(state.holdRemaining)"
        terminal.locationTitle = state.location.name
        terminal.coolerTitle = "Cooler"
        terminal.statsLines = [
            ("Cash", Money.format(state.cash), false),
            ("Suits", "\(state.suits)/\(Catalog.maxSuits)", false),
            ("Debt", Money.format(state.debt), state.debt > 0),
        ]

        var cooler: [String] = []
        for good in Catalog.goods.map(\.id) {
            let qty = state.quantity(of: good)
            if qty > 0 {
                cooler.append("\(shortName(good)) \(qty)")
            }
        }
        terminal.coolerLines = cooler

        if state.encounter != nil {
            // Active heat — narrative only until L/R/B.
            terminal.detailLines = state.marquee.isEmpty
                ? [(state.log.last ?? "Trouble.", false)]
                : state.marquee.map { ($0.text, $0.bad) }
            terminal.priceColumns = []
            terminal.marketWideLines = []
            terminal.marketIntro = ""
        } else if case .jetPick = mode {
            terminal.detailLines = []
            terminal.marketIntro = "Jet where?"
            terminal.priceColumns = locationColumns(for: jetTargets())
            terminal.marketWideLines = []
        } else {
            // Prices always return after an encounter; outcome stays above as marquee.
            terminal.detailLines = state.marquee.map { ($0.text, $0.bad) }
            terminal.marketIntro = state.marquee.isEmpty
                ? "Hey dude, the prices of produce here are:"
                : ""
            applyMarketList(to: terminal)
        }
        terminal.prompt = promptLine()
        terminal.helpHint = "H>elp"

        if showingHelp {
            terminal.toastVisible = true
            terminal.toastTitle = GameCopy.helpTitle
            terminal.toastLines = GameCopy.helpBody
        } else if let toast = engine.pendingToast {
            terminal.toastVisible = true
            terminal.toastTitle = toast.title
            terminal.toastLines = [toast.body]
        } else {
            terminal.toastVisible = false
            terminal.toastTitle = ""
            terminal.toastLines = []
        }
        terminal.needsDisplay = true
    }

    private func shortName(_ good: GoodID) -> String {
        let name = Catalog.name(for: good)
        if name.count <= 14 { return name }
        return String(name.prefix(14))
    }

    private func applyMarketList(to terminal: BananaWarsTerminalView) {
        var goods: [String] = []
        var wide: [String] = []
        for (index, pick) in activePicks().enumerated() {
            guard let letter = letter(for: index) else { continue }
            switch pick {
            case .good(let good):
                let price = engine.state.prices[good].map(Money.format) ?? "—"
                goods.append("\(letter)> \(shortName(good)) \(price)")
            case .suit:
                wide.append("\(letter)> \(engine.state.suitQuote)")
            }
        }
        terminal.priceColumns = splitIntoColumns(goods, columns: 3)
        terminal.marketWideLines = wide
    }

    private func priceColumns(for goods: [GoodID], prices: [GoodID: Int]) -> [[String]] {
        var lines: [String] = []
        for (index, good) in goods.enumerated() {
            guard let letter = letter(for: index) else { continue }
            let price = prices[good].map(Money.format) ?? "—"
            lines.append("\(letter)> \(shortName(good)) \(price)")
        }
        return splitIntoColumns(lines, columns: 3)
    }

    private func locationColumns(for locations: [LocationID]) -> [[String]] {
        let lines = locations.map { "\($0.tag)> \($0.name)" }
        return splitIntoColumns(lines, columns: 2)
    }

    /// Column-major table: with 6 rows and 2 cols → 1/4, 2/5, 3/6.
    private func splitIntoColumns(_ lines: [String], columns: Int) -> [[String]] {
        guard !lines.isEmpty, columns > 0 else { return [] }
        let rows = max(1, Int(ceil(Double(lines.count) / Double(columns))))
        var result: [[String]] = Array(repeating: [], count: columns)
        for (index, line) in lines.enumerated() {
            let col = min(columns - 1, index / rows)
            result[col].append(line)
        }
        return result.filter { !$0.isEmpty }
    }

    private func promptLine() -> String {
        if engine.state.isOver {
            return "N>ew Game?"
        }
        if engine.state.encounter != nil {
            return GameCopy.encounterPrompt
        }
        switch mode {
        case .idle:
            var bits = ["B>uy"]
            let canSellProduce = engine.state.unitsHeld > 0
            let canSellSuit = engine.state.location == .bananaStand && engine.state.ownsSuit
            if canSellProduce || canSellSuit {
                bits.append("S>ell")
            }
            if engine.canPayCompany {
                bits.append("P>ay")
            }
            bits.append("J>et")
            if bits.count == 2 {
                return "Will you \(bits[0]), or \(bits[1])?"
            }
            let head = bits.dropLast().joined(separator: ", ")
            return "Will you \(head), or \(bits.last!)?"
        case .buyPick:
            return "Buy which? A-\(lastLetter())"
        case .sellPick:
            return "Sell which? A-\(lastLetter())"
        case .dumpPick:
            return "Dump which? A-\(lastLetter())"
        case .jetPick:
            return "Pick a number, or Esc."
        case .qty(let action, let good):
            let verb: String
            let max: Int
            switch action {
            case .buy:
                verb = "Buy"
                max = engine.maxBuy(of: good)
            case .sell:
                verb = "Sell"
                max = engine.maxSell(of: good)
            case .dump:
                verb = "Dump"
                max = engine.state.quantity(of: good)
            }
            let typed = qtyBuffer.isEmpty ? "_" : qtyBuffer
            return "\(verb) \(Catalog.name(for: good)): how many? \(typed)  (M=\(max))"
        case .confirmNewGame:
            return "New game? N> again, or Esc."
        }
    }

    private func lastLetter() -> Character {
        let count = activePicks().count
        guard count > 0 else { return "A" }
        return Self.letters[count - 1]
    }

    private func padded(_ text: String, _ width: Int) -> String {
        if text.count >= width { return String(text.prefix(width)) }
        return text + String(repeating: " ", count: width - text.count)
    }
}
