import Foundation

/// Linear vintage HTML scanner — HTML 2 + early Netscape, with semantic aliases.
public final class BoatParser: @unchecked Sendable {
    public static let maxInputCharacters = 400_000
    public static let maxImages = 24
    public var maxFragments = 800

    public init() {}

    public func parse(_ html: String) -> [BoatFragment] {
        let input: String
        if html.count > Self.maxInputCharacters {
            input = String(html.prefix(Self.maxInputCharacters))
        } else {
            input = html
        }

        var fragments: [BoatFragment] = []
        fragments.reserveCapacity(64)
        var state = BoatOpenState()
        var nextID = 0
        var imageCount = 0
        var i = input.startIndex
        let end = input.endIndex

        while i < end {
            if fragments.count >= maxFragments {
                emit(
                    "\n[Document truncated — BananaBrowse ran out of steam.]",
                    state: state,
                    id: &nextID,
                    into: &fragments
                )
                break
            }

            if input[i] == "<" {
                let tagStart = i
                i = input.index(after: i)
                if i < end, input[i] == "!" {
                    if skipCommentOrDoctype(input, from: &i, end: end) { continue }
                }
                while i < end, input[i] != ">" {
                    i = input.index(after: i)
                }
                let tagEnd = i
                if i < end { i = input.index(after: i) }

                let raw = String(input[tagStart ..< (tagEnd < end ? input.index(after: tagEnd) : end)])
                handleTag(
                    raw,
                    state: &state,
                    id: &nextID,
                    imageCount: &imageCount,
                    fragments: &fragments,
                    input: input,
                    index: &i,
                    end: end
                )
            } else {
                let textStart = i
                while i < end, input[i] != "<" {
                    i = input.index(after: i)
                }
                let text = decodeEntities(String(input[textStart ..< i]))
                let normalized: String
                if state.isPreformatted {
                    normalized = text
                } else {
                    normalized = collapseWhitespace(text)
                }
                if !normalized.isEmpty {
                    emit(normalized, state: state, id: &nextID, into: &fragments)
                }
            }
        }

        return fragments
    }

    public func renderModel(from html: String, baseURLString: String = "") -> BoatRenderModel {
        let fragments = parse(html)
        var runs: [BoatRenderRun] = []
        runs.reserveCapacity(fragments.count)
        var hasBlink = false
        var hasShatter = false
        var hasImages = false
        for fragment in fragments {
            if fragment.isBlinking { hasBlink = true }
            if fragment.isShattered { hasShatter = true }
            if fragment.imageURL != nil { hasImages = true }
            runs.append(
                BoatRenderRun(
                    text: fragment.text,
                    isBold: fragment.isBold,
                    isItalic: fragment.isItalic,
                    isCentered: fragment.isCentered,
                    isBlinking: fragment.isBlinking,
                    isPreformatted: fragment.isPreformatted,
                    isTeletype: fragment.isTeletype,
                    isLink: fragment.isLink,
                    textColor: fragment.textColor,
                    linkURL: fragment.linkURL,
                    imageURL: fragment.imageURL,
                    imageAlt: fragment.imageAlt,
                    imageWidth: fragment.imageWidth,
                    imageHeight: fragment.imageHeight,
                    headingLevel: fragment.headingLevel,
                    isShattered: fragment.isShattered,
                    layoutQuirkTriggered: fragment.layoutQuirkTriggered
                )
            )
        }
        return BoatRenderModel(
            runs: runs,
            fragmentCount: fragments.count,
            hasBlink: hasBlink,
            hasShatter: hasShatter,
            hasImages: hasImages,
            baseURLString: baseURLString
        )
    }

    private func emit(
        _ text: String,
        state: BoatOpenState,
        quirk: Bool = false,
        shattered: Bool = false,
        imageURL: String? = nil,
        imageAlt: String? = nil,
        imageWidth: Int? = nil,
        imageHeight: Int? = nil,
        id: inout Int,
        into fragments: inout [BoatFragment]
    ) {
        var outgoing = text
        if imageURL == nil, outgoing == "\n" || outgoing == "\n\n" {
            if let last = fragments.last, last.text.hasSuffix("\n") {
                return
            }
            outgoing = "\n"
        }

        guard !outgoing.isEmpty || imageURL != nil else { return }

        if imageURL == nil,
           var last = fragments.last,
           last.imageURL == nil,
           !last.isBlinking,
           !state.isBlinking,
           !quirk,
           !last.layoutQuirkTriggered,
           !shattered,
           !last.isShattered,
           last.isBold == (state.isBold || state.headingLevel > 0),
           last.isItalic == state.isItalic,
           last.isCentered == state.isCentered,
           last.isPreformatted == state.isPreformatted,
           last.isTeletype == state.isTeletype,
           last.isLink == state.isLink,
           last.textColor == state.textColor,
           last.linkURL == state.linkURL,
           last.headingLevel == state.headingLevel,
           last.inTable == state.inTable,
           last.gridRow == state.gridRow,
           last.gridColumn == state.gridColumn
        {
            if outgoing.hasPrefix("\n"), last.text.hasSuffix("\n") {
                outgoing = String(outgoing.drop(while: { $0 == "\n" }))
                if outgoing.isEmpty { return }
            }
            last.text += outgoing
            fragments[fragments.count - 1] = last
            return
        }

        fragments.append(
            BoatFragment(
                id: id,
                text: outgoing,
                isBold: state.isBold || state.headingLevel > 0,
                isItalic: state.isItalic,
                isCentered: state.isCentered,
                isBlinking: state.isBlinking,
                isPreformatted: state.isPreformatted,
                isTeletype: state.isTeletype,
                isLink: state.isLink,
                textColor: state.textColor,
                linkURL: state.linkURL,
                imageURL: imageURL,
                imageAlt: imageAlt,
                imageWidth: imageWidth,
                imageHeight: imageHeight,
                headingLevel: state.headingLevel,
                inTable: state.inTable,
                gridRow: state.gridRow,
                gridColumn: state.gridColumn,
                isShattered: shattered,
                layoutQuirkTriggered: quirk
            )
        )
        id += 1
    }

    private func handleTag(
        _ token: String,
        state: inout BoatOpenState,
        id: inout Int,
        imageCount: inout Int,
        fragments: inout [BoatFragment],
        input: String,
        index: inout String.Index,
        end: String.Index
    ) {
        guard token.count >= 3, token.first == "<" else { return }
        let innerEnd = token.index(before: token.endIndex)
        var inner = token[token.index(after: token.startIndex) ..< innerEnd]
        while inner.first?.isWhitespace == true {
            inner = inner.dropFirst()
        }
        guard !inner.isEmpty else { return }

        let isEnd = inner.first == "/"
        if isEnd {
            inner = inner.dropFirst()
            while inner.first?.isWhitespace == true {
                inner = inner.dropFirst()
            }
        }

        var nameEnd = inner.startIndex
        while nameEnd < inner.endIndex, inner[nameEnd].isLetter || inner[nameEnd].isNumber {
            nameEnd = inner.index(after: nameEnd)
        }
        let name = String(inner[inner.startIndex ..< nameEnd])

        if !isEnd, isSkippedContainer(name) {
            skipUntilClosingTag(named: name, in: input, index: &index, end: end)
            return
        }

        let tag = BoatTag(rawName: name)
        if tag == .unknownTag {
            return
        }

        if isEnd {
            applyEndTag(tag, state: &state)
            return
        }

        if state.paragraphOpen, tag.closesParagraphImplicitly {
            state.paragraphOpen = false
            emit(
                "Layout error: unclosed <p> before <\(tag.rawValue)>",
                state: state,
                quirk: true,
                id: &id,
                into: &fragments
            )
        }

        applyStartTag(
            tag,
            token: token,
            state: &state,
            id: &id,
            imageCount: &imageCount,
            fragments: &fragments
        )
    }

    private func applyStartTag(
        _ tag: BoatTag,
        token: String,
        state: inout BoatOpenState,
        id: inout Int,
        imageCount: inout Int,
        fragments: inout [BoatFragment]
    ) {
        switch tag {
        case .html, .body:
            break
        case .p:
            state.paragraphOpen = true
            emit("\n", state: state, id: &id, into: &fragments)
        case .b:
            state.isBold = true
        case .i:
            state.isItalic = true
        case .tt:
            state.isTeletype = true
        case .center:
            state.isCentered = true
            emit("\n", state: state, id: &id, into: &fragments)
        case .blink:
            state.isBlinking = true
        case .font:
            if let color = attribute("color", from: token) {
                state.textColor = color
            }
        case .h1, .h2, .h3, .h4, .h5, .h6:
            state.headingLevel = tag.headingLevel
            state.isBold = true
            emit("\n", state: state, id: &id, into: &fragments)
        case .a:
            state.isLink = true
            state.linkURL = attribute("href", from: token)
            if state.textColor == nil {
                state.textColor = "blue"
            }
        case .img:
            guard imageCount < Self.maxImages else { break }
            imageCount += 1
            let src = attribute("src", from: token) ?? ""
            let alt = attribute("alt", from: token) ?? "[image]"
            let width = dimensionAttribute("width", from: token)
            let height = dimensionAttribute("height", from: token)
            if !src.isEmpty {
                emit(
                    "\n",
                    state: state,
                    imageURL: src,
                    imageAlt: decodeEntities(alt),
                    imageWidth: width,
                    imageHeight: height,
                    id: &id,
                    into: &fragments
                )
                emit("\n", state: state, id: &id, into: &fragments)
            } else {
                emit("[\(decodeEntities(alt))]", state: state, id: &id, into: &fragments)
            }
        case .ul, .ol:
            state.listDepth += 1
            emit("\n", state: state, id: &id, into: &fragments)
        case .li:
            let indent = String(repeating: "  ", count: max(state.listDepth, 1))
            emit("\n\(indent)• ", state: state, id: &id, into: &fragments)
        case .pre:
            state.isPreformatted = true
            state.isTeletype = true
            emit("\n", state: state, id: &id, into: &fragments)
        case .blockquote:
            emit("\n  ", state: state, id: &id, into: &fragments)
        case .table:
            state.tableDepth += 1
            state.gridColumn = 0
            emit("\n", state: state, id: &id, into: &fragments)
        case .tr:
            if state.inTable {
                state.gridRow += 1
                state.gridColumn = 0
                emit("\n", state: state, id: &id, into: &fragments)
            }
        case .td:
            if state.inTable {
                state.gridColumn += 1
                emit("\t", state: state, id: &id, into: &fragments)
            }
        case .br:
            emit("\n", state: state, id: &id, into: &fragments)
        case .hr:
            emit("\n────────\n", state: state, id: &id, into: &fragments)
        case .unknownTag:
            break
        }
    }

    private func applyEndTag(_ tag: BoatTag, state: inout BoatOpenState) {
        switch tag {
        case .p:
            state.paragraphOpen = false
        case .b:
            state.isBold = false
        case .i:
            state.isItalic = false
        case .tt:
            if !state.isPreformatted {
                state.isTeletype = false
            }
        case .center:
            state.isCentered = false
        case .blink:
            state.isBlinking = false
        case .font:
            state.textColor = nil
        case .h1, .h2, .h3, .h4, .h5, .h6:
            state.headingLevel = 0
            state.isBold = false
            // Trailing break after heading
        case .a:
            state.isLink = false
            state.linkURL = nil
            if state.textColor == "blue" {
                state.textColor = nil
            }
        case .ul, .ol:
            if state.listDepth > 0 { state.listDepth -= 1 }
        case .pre:
            state.isPreformatted = false
            state.isTeletype = false
        case .table:
            if state.tableDepth > 0 { state.tableDepth -= 1 }
            if state.tableDepth == 0 {
                state.gridRow = 0
                state.gridColumn = 0
            }
        default:
            break
        }
    }

    private func isSkippedContainer(_ name: String) -> Bool {
        switch name.lowercased() {
        // Keep head/title out of the visible stream — distill wraps pageTitle in <title>.
        case "script", "style", "noscript", "svg", "template", "head", "title":
            return true
        default:
            return false
        }
    }

    private func skipUntilClosingTag(
        named name: String,
        in input: String,
        index: inout String.Index,
        end: String.Index
    ) {
        let close = "</\(name.lowercased())"
        while index < end {
            if input[index] == "<" {
                let slice = input[index...].prefix(close.count + 1).lowercased()
                if slice.hasPrefix(close) {
                    while index < end, input[index] != ">" {
                        index = input.index(after: index)
                    }
                    if index < end { index = input.index(after: index) }
                    return
                }
            }
            index = input.index(after: index)
        }
    }

    private func skipCommentOrDoctype(
        _ input: String,
        from index: inout String.Index,
        end: String.Index
    ) -> Bool {
        let remaining = input[index...]
        if remaining.hasPrefix("!--") {
            index = input.index(index, offsetBy: 3, limitedBy: end) ?? end
            while index < end {
                if input[index...].hasPrefix("-->") {
                    index = input.index(index, offsetBy: 3, limitedBy: end) ?? end
                    return true
                }
                index = input.index(after: index)
            }
            return true
        }
        while index < end, input[index] != ">" {
            index = input.index(after: index)
        }
        if index < end { index = input.index(after: index) }
        return true
    }

    private func attribute(_ name: String, from token: String) -> String? {
        guard let range = token.range(of: name, options: [.caseInsensitive]) else { return nil }
        var i = range.upperBound
        while i < token.endIndex, token[i].isWhitespace || token[i] == "=" {
            i = token.index(after: i)
        }
        guard i < token.endIndex else { return nil }
        if token[i] == "\"" || token[i] == "'" {
            let quote = token[i]
            i = token.index(after: i)
            let start = i
            while i < token.endIndex, token[i] != quote {
                i = token.index(after: i)
            }
            return String(token[start ..< i])
        }
        let start = i
        while i < token.endIndex, !token[i].isWhitespace, token[i] != ">" {
            i = token.index(after: i)
        }
        return String(token[start ..< i])
    }

    private func dimensionAttribute(_ name: String, from token: String) -> Int? {
        guard let raw = attribute(name, from: token) else { return nil }
        return Self.parseHTMLDimension(raw)
    }

    /// Accepts `320`, `320px`, ignores percentages / junk.
    static func parseHTMLDimension(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("%") else { return nil }
        let digits = trimmed.prefix(while: { $0.isNumber })
        guard let value = Int(digits), value > 0 else { return nil }
        return min(value, 4096)
    }

    private func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = text
        let replacements = [
            "&nbsp;": " ",
            "&amp;": "&",
            "&lt;": "<",
            "&gt;": ">",
            "&quot;": "\"",
            "&#39;": "'",
            "&apos;": "'",
        ]
        for (entity, value) in replacements {
            result = result.replacingOccurrences(of: entity, with: value, options: [.caseInsensitive])
        }
        return result
    }

    private func collapseWhitespace(_ text: String) -> String {
        var out = String()
        out.reserveCapacity(text.count)
        var previousWasSpace = false
        for scalar in text.unicodeScalars {
            if CharacterSet.whitespacesAndNewlines.contains(scalar) {
                if !previousWasSpace {
                    out.append(" ")
                    previousWasSpace = true
                }
            } else {
                out.unicodeScalars.append(scalar)
                previousWasSpace = false
            }
        }
        return out
    }
}
