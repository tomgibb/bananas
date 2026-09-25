import ChatCore
import ChatMessaging
import Darwin
import Foundation
import SystemConfiguration
import XMPPFramework

/// XMPPFramework adapter. The app signs in through this client.
public final class XMPPMessagingClient: NSObject, MessagingClient, @unchecked Sendable {
    public let events: AsyncStream<MessagingEvent>
    public private(set) var connectionState: ConnectionState = .offline

    private let continuation: AsyncStream<MessagingEvent>.Continuation
    private let endpoint: MessagingEndpoint
    private let stream: XMPPStream
    private let rosterStorage: XMPPRosterMemoryStorage
    private let roster: XMPPRoster
    private let reconnect: XMPPReconnect
    private let blocking: XMPPBlocking

    private var password = ""
    private var signedInUsername: Username?
    private var ownDisplayName: DisplayName?
    private var login: CheckedContinuation<Void, Error>?
    private var wantsReconnect = false
    private var blocked: Set<String> = []
    private var pendingRegister: PendingRegister?
    private var lastStreamErrorXML: String?
    private var accountLookups: [String: CheckedContinuation<Bool, Error>] = [:]
    private var inviteCreations: [String: PendingInviteCreation] = [:]
    private var profileFetches: [String: CheckedContinuation<UserProfile, Error>] = [:]
    private var profilePublishes: [String: CheckedContinuation<Void, Error>] = [:]
    private var ownAvatarJPEG: Data?
    private var awaitingPreauthID: String?

    private struct PendingInviteCreation {
        var continuation: CheckedContinuation<Invite, Error>
        /// `true` while waiting on `urn:xmpp:invite#create-account` (shell-equivalent).
        var usingCreateAccount: Bool
    }

    private struct PendingRegister {
        var username: Username
        var password: String
        var displayName: DisplayName
        var inviteToken: String
    }

    public init(endpoint: MessagingEndpoint = .production) {
        self.endpoint = endpoint
        let events = AsyncStream<MessagingEvent>.makeStream()
        self.events = events.stream
        self.continuation = events.continuation

        let stream = XMPPStream()
        stream.hostName = endpoint.host
        stream.hostPort = endpoint.port
        stream.startTLSPolicy = endpoint.trustSelfSignedCertificates ? .allowed : .required
        self.stream = stream

        let rosterStorage = XMPPRosterMemoryStorage()!
        self.rosterStorage = rosterStorage
        let roster = XMPPRoster(rosterStorage: rosterStorage)
        roster.autoFetchRoster = true
        roster.autoAcceptKnownPresenceSubscriptionRequests = true
        self.roster = roster

        self.reconnect = XMPPReconnect()
        self.blocking = XMPPBlocking()

        super.init()

        stream.addDelegate(self, delegateQueue: DispatchQueue.main)
        roster.addDelegate(self, delegateQueue: DispatchQueue.main)
        reconnect.addDelegate(self, delegateQueue: DispatchQueue.main)
        roster.activate(stream)
        reconnect.activate(stream)
        blocking.activate(stream)
    }

    public func connect() async throws {
        guard let username = signedInUsername, !password.isEmpty else {
            throw MessagingClientError("Sign in before connecting.")
        }
        try await authenticate(username: username, password: password)
    }

    public func disconnect() async {
        wantsReconnect = false
        pendingRegister = nil
        awaitingPreauthID = nil
        stream.disconnect()
        setConnectionState(.offline)
    }

    public func register(
        username: Username,
        password: String,
        displayName: DisplayName,
        inviteToken: String
    ) async throws {
        let token = InviteToken.normalize(inviteToken)
        guard !token.isEmpty else {
            throw MessagingClientError("Invite required.")
        }
        guard !password.isEmpty else {
            throw MessagingClientError("Password required.")
        }
        pendingRegister = PendingRegister(
            username: username,
            password: password,
            displayName: displayName,
            inviteToken: token
        )
        ownDisplayName = displayName
        try await authenticate(username: username, password: password)
    }

    public func authenticate(username: Username, password: String) async throws {
        guard !password.isEmpty else {
            throw MessagingClientError("Password required.")
        }
        self.password = password
        signedInUsername = username
        wantsReconnect = pendingRegister == nil
        stream.myJID = XMPPJID(user: username.rawValue, domain: endpoint.domain, resource: "whatevski")
        if stream.isAuthenticated, pendingRegister == nil {
            return
        }
        if stream.isConnected || stream.isConnecting {
            throw MessagingClientError("Still connecting.")
        }
        setConnectionState(.connecting)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            self.login = continuation
            do {
                try self.stream.connect(withTimeout: XMPPStreamTimeoutNone)
            } catch {
                self.login = nil
                continuation.resume(throwing: self.clientError(
                    "Could not start connecting.",
                    error: error
                ))
            }
        }
    }

    public func createInvite() async throws -> Invite {
        guard stream.isAuthenticated else {
            throw MessagingClientError("Not connected.")
        }
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.main.async {
                self.startInviteCreation(continuation: continuation)
            }
        }
    }

    public func sendMessage(to counterpart: Username, text: String, localID: MessageID) async throws {
        guard stream.isAuthenticated, let jid = jid(for: counterpart) else {
            continuation.yield(.messageSendStateChanged(localID, .failed))
            throw MessagingClientError("Not connected.")
        }
        let message = XMPPMessage(type: "chat", to: jid, elementID: localID.rawValue)
        message.addBody(text)
        message.addOriginId(localID.rawValue)
        stream.send(message)
        continuation.yield(.messageSendStateChanged(localID, .sent))
    }

    public func addBuddy(username: Username) async throws {
        guard stream.isAuthenticated, let jid = jid(for: username) else {
            throw MessagingClientError("Not connected.")
        }
        // Don't disco#info first — offline local accounts often error and look "missing".
        roster.addUser(jid, withNickname: username.rawValue)
    }

    public func acceptRequest(_ username: Username) async throws {
        guard let jid = jid(for: username) else { return }
        roster.acceptPresenceSubscriptionRequest(from: jid, andAddToRoster: true)
    }

    public func declineRequest(_ username: Username) async throws {
        guard let jid = jid(for: username) else { return }
        roster.rejectPresenceSubscriptionRequest(from: jid)
    }

    public func removeBuddy(_ username: Username) async throws {
        guard let jid = jid(for: username) else { return }
        roster.removeUser(jid)
    }

    public func block(_ username: Username) async throws {
        guard let jid = jid(for: username) else { return }
        blocked.insert(username.rawValue)
        blocking.blockJID(jid)
        publishRoster()
    }

    public func publishAvatar(_ jpeg: Data) async throws {
        guard stream.isAuthenticated else {
            throw MessagingClientError("Not connected.")
        }
        ownAvatarJPEG = jpeg
        sendVCard(jpeg: jpeg, displayName: ownDisplayName)
    }

    public func publishDisplayName(_ name: DisplayName) async throws {
        guard stream.isAuthenticated else {
            throw MessagingClientError("Not connected.")
        }
        ownDisplayName = name
        sendVCard(jpeg: ownAvatarJPEG, displayName: name)
    }

    public func publishProfile(_ profile: UserProfile) async throws {
        guard stream.isAuthenticated else {
            throw MessagingClientError("Not connected.")
        }
        let payload = try profile.clamped().jsonData()
        let json = String(data: payload, encoding: .utf8) ?? "{}"
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.main.async {
                self.sendProfilePublish(json: json, continuation: continuation)
            }
        }
    }

    public func fetchProfile(for username: Username) async throws -> UserProfile {
        guard stream.isAuthenticated, jid(for: username) != nil else {
            throw MessagingClientError("Not connected.")
        }
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.main.async {
                guard let jid = self.jid(for: username) else {
                    continuation.resume(throwing: MessagingClientError("Not connected."))
                    return
                }
                self.sendProfileFetch(to: jid, continuation: continuation)
            }
        }
    }

    public func setPresence(_ presence: Presence, statusText: String) async throws {
        guard stream.isAuthenticated else {
            throw MessagingClientError("Not connected.")
        }
        if presence == .offline {
            stream.send(XMPPPresence(type: "unavailable"))
            return
        }
        let stanza = XMPPPresence()
        if let show = Self.show(for: presence) {
            stanza.addChild(XMLElement(name: "show", stringValue: show))
        }
        if !statusText.isEmpty {
            stanza.addChild(XMLElement(name: "status", stringValue: statusText))
        }
        stream.send(stanza)
    }

    private func jid(for username: Username) -> XMPPJID? {
        XMPPJID(user: username.rawValue, domain: endpoint.domain, resource: nil)
    }

    private func setConnectionState(_ state: ConnectionState) {
        connectionState = state
        continuation.yield(.connectionStateChanged(state))
    }

    private func finishLogin(_ result: Result<Void, Error>) {
        guard let login else { return }
        self.login = nil
        login.resume(with: result)
    }

    private func failLogin(_ summary: String, error: Error? = nil, stanza: XMLElement? = nil) {
        finishLogin(.failure(clientError(summary, error: error, stanza: stanza)))
    }

    private func clientError(
        _ summary: String,
        error: Error? = nil,
        stanza: XMLElement? = nil
    ) -> MessagingClientError {
        MessagingClientError(summary, detail: diagnosticDump(error: error, stanza: stanza))
    }

    private func diagnosticDump(error: Error?, stanza: XMLElement?) -> String {
        var lines = [
            "host: \(endpoint.host)",
            "port: \(endpoint.port)",
            "resolved: \(resolvedIPs())",
            "domain: \(endpoint.domain)",
            "tls: \(endpoint.trustSelfSignedCertificates ? "allow self-signed" : "required, public CA")",
            "startTLSPolicy: \(tlsPolicyName)",
            "operation: \(pendingRegister == nil ? "sign in" : "create account")",
        ]
        if let username = signedInUsername {
            lines.append("username: \(username.rawValue)")
        }
        lines.append("jid: \(stream.myJID?.full ?? "(none)")")
        lines.append("connected: \(stream.isConnected)")
        lines.append("connecting: \(stream.isConnecting)")
        lines.append("authenticated: \(stream.isAuthenticated)")
        lines.append("secure: \(stream.isSecure)")
        if let stanza {
            lines.append("")
            lines.append("stanza:")
            lines.append(Self.dumpXML(stanza))
        }
        if let lastStreamErrorXML, stanza == nil {
            lines.append("")
            lines.append("last stream error:")
            lines.append(lastStreamErrorXML)
        }
        if let error {
            let ns = error as NSError
            if ns.domain == NSPOSIXErrorDomain, ns.code == 60 {
                lines.append("hint: TCP connect timed out. This Mac never reached \(endpoint.host):\(endpoint.port). If resolved is a parking or URL-forward IP, flush DNS and retry.")
            }
            lines.append("")
            lines.append("error:")
            lines.append(ErrorDump.describe(error))
        } else if stanza == nil {
            lines.append("")
            lines.append("No NSError was provided. The TCP socket closed before sign-in finished.")
            lines.append("Common causes: host unreachable, port \(endpoint.port) filtered, or DNS not pointing at the XMPP host.")
        }
        return lines.joined(separator: "\n")
    }

    private func resolvedIPs() -> String {
        var hints = addrinfo(
            ai_flags: 0,
            ai_family: AF_UNSPEC,
            ai_socktype: SOCK_STREAM,
            ai_protocol: IPPROTO_TCP,
            ai_addrlen: 0,
            ai_canonname: nil,
            ai_addr: nil,
            ai_next: nil
        )
        var result: UnsafeMutablePointer<addrinfo>?
        let status = getaddrinfo(endpoint.host, String(endpoint.port), &hints, &result)
        guard status == 0 else {
            return String(cString: gai_strerror(status))
        }
        defer { freeaddrinfo(result) }
        var ips: [String] = []
        var cursor = result
        while let info = cursor {
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if let addr = info.pointee.ai_addr,
               getnameinfo(
                addr,
                info.pointee.ai_addrlen,
                &host,
                socklen_t(host.count),
                nil,
                0,
                NI_NUMERICHOST
               ) == 0 {
                let ip = String(cString: host)
                if !ips.contains(ip) {
                    ips.append(ip)
                }
            }
            cursor = info.pointee.ai_next
        }
        return ips.isEmpty ? "(none)" : ips.joined(separator: ", ")
    }

    private var tlsPolicyName: String {
        switch stream.startTLSPolicy {
        case .allowed: return "allowed"
        case .preferred: return "preferred"
        case .required: return "required"
        @unknown default: return "\(stream.startTLSPolicy.rawValue)"
        }
    }

    private static func dumpXML(_ element: XMLElement) -> String {
        if let pretty = element.prettyXMLString, !pretty.isEmpty {
            return pretty
        }
        if let compact = element.compactXMLString, !compact.isEmpty {
            return compact
        }
        return element.xmlString
    }

    private func publishRoster() {
        let users = rosterStorage.unsortedUsers() as? [XMPPUserMemoryStorageObject] ?? []
        let buddies = users.compactMap(buddy(from:))
        continuation.yield(.rosterUpdated(buddies))
        for buddy in buddies {
            requestVCard(for: buddy.username)
        }
    }

    private func lookupAccount(_ jid: XMPPJID) async throws -> Bool {
        let address = jid.bare
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.main.async {
                self.startAccountLookup(address: address, continuation: continuation)
            }
        }
    }

    private func startAccountLookup(address: String, continuation: CheckedContinuation<Bool, Error>) {
        guard let jid = XMPPJID(string: address) else {
            continuation.resume(throwing: MessagingClientError("No account with that username."))
            return
        }
        let id = "account-lookup-\(UUID().uuidString)"
        accountLookups[id] = continuation
        let query = XMLElement(name: "query", xmlns: "http://jabber.org/protocol/disco#info")
        let iq = XMPPIQ(type: "get", to: jid, elementID: id, child: query)
        stream.send(iq)
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            self?.finishAccountLookup(id: id, result: .failure(MessagingClientError("Could not check that username.")))
        }
    }

    private func finishAccountLookup(id: String, result: Result<Bool, Error>) {
        guard let continuation = accountLookups.removeValue(forKey: id) else { return }
        continuation.resume(with: result)
    }

    private func handleAccountLookup(_ iq: XMPPIQ) -> Bool {
        guard let id = iq.elementID, accountLookups[id] != nil else { return false }
        if iq.isResultIQ {
            finishAccountLookup(id: id, result: .success(true))
            return true
        }
        if iq.isErrorIQ {
            let condition = stanzaErrorCondition(iq)
            if condition == "remote-server-timeout" || condition == "resource-constraint" {
                finishAccountLookup(id: id, result: .failure(MessagingClientError("Could not check that username.")))
            } else {
                finishAccountLookup(id: id, result: .success(false))
            }
            return true
        }
        return false
    }

    private func startInviteCreation(continuation: CheckedContinuation<Invite, Error>) {
        // Same as `prosodyctl shell invite create_account buttle.me` (admin).
        // Falls back to contact/account invite (`allow_user_invites`) if that fails.
        sendInviteCommand(
            node: "urn:xmpp:invite#create-account",
            usingCreateAccount: true,
            continuation: continuation
        )
    }

    private func sendInviteCommand(
        node: String,
        usingCreateAccount: Bool,
        continuation: CheckedContinuation<Invite, Error>
    ) {
        guard let host = XMPPJID(string: endpoint.domain) else {
            continuation.resume(throwing: MessagingClientError("Could not create an invite."))
            return
        }
        let id = "invite-\(UUID().uuidString)"
        inviteCreations[id] = PendingInviteCreation(
            continuation: continuation,
            usingCreateAccount: usingCreateAccount
        )
        let command = XMLElement(name: "command", xmlns: "http://jabber.org/protocol/commands")
        command.addAttribute(withName: "node", stringValue: node)
        command.addAttribute(withName: "action", stringValue: "execute")
        let iq = XMPPIQ(type: "set", to: host, elementID: id, child: command)
        stream.send(iq)
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            self?.finishInviteCreation(id: id, result: .failure(MessagingClientError("Could not create an invite.")))
        }
    }

    private func finishInviteCreation(id: String, result: Result<Invite, Error>) {
        guard let pending = inviteCreations.removeValue(forKey: id) else { return }
        pending.continuation.resume(with: result)
    }

    private func handleInviteCreation(_ iq: XMPPIQ) -> Bool {
        guard let id = iq.elementID, let pending = inviteCreations[id] else { return false }
        if iq.isErrorIQ {
            if pending.usingCreateAccount {
                inviteCreations.removeValue(forKey: id)
                sendInviteCommand(
                    node: "urn:xmpp:invite#invite",
                    usingCreateAccount: false,
                    continuation: pending.continuation
                )
                return true
            }
            finishInviteCreation(
                id: id,
                result: .failure(clientError("Could not create an invite.", stanza: iq))
            )
            return true
        }
        guard iq.isResultIQ else { return true }
        if let invite = Self.parseInvite(from: iq), invite.allowsRegistration {
            finishInviteCreation(id: id, result: .success(invite))
            return true
        }
        if pending.usingCreateAccount {
            inviteCreations.removeValue(forKey: id)
            sendInviteCommand(
                node: "urn:xmpp:invite#invite",
                usingCreateAccount: false,
                continuation: pending.continuation
            )
            return true
        }
        if Self.parseInvite(from: iq) != nil {
            finishInviteCreation(
                id: id,
                result: .failure(MessagingClientError(
                    "This server only created a contact invite. On Prosody set allow_user_invites = true under the VirtualHost (or add yourself to admins), then reload."
                ))
            )
            return true
        }
        finishInviteCreation(
            id: id,
            result: .failure(clientError("Invite response was empty.", stanza: iq))
        )
        return true
    }

    private static func parseInvite(from iq: XMPPIQ) -> Invite? {
        let command = iq.elements(forName: "command").first
            ?? iq.childElement
        guard let command else { return nil }

        let form = command.elements(forName: "x").first
            ?? command.elements(forLocalName: "x", uri: "jabber:x:data").first

        var fields: [String: String] = [:]
        let fieldElements = form?.elements(forName: "field")
            ?? command.elements(forName: "field")
        for field in fieldElements {
            let name = field.attributeStringValue(forName: "var")
                ?? field.attribute(forName: "var")?.stringValue
            guard let name, !name.isEmpty else { continue }
            let value = field.elements(forName: "value").first?.stringValue ?? ""
            if !value.isEmpty {
                fields[name] = value
            }
        }

        let uri = nonEmpty(fields["uri"])
            ?? nonEmpty(fields["url"])
            ?? nonEmpty(fields["landing-url"])
            ?? nonEmpty(fields["token"])
        // Last resort: scrape preauth out of the whole stanza text.
        let raw = uri ?? command.xmlString
        let token = InviteToken.normalize(raw)
        guard !token.isEmpty else { return nil }

        var expiresAt: Date?
        if let expire = fields["expire"], !expire.isEmpty {
            let iso = ISO8601DateFormatter()
            expiresAt = iso.date(from: expire)
            if expiresAt == nil {
                iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                expiresAt = iso.date(from: expire)
            }
        }
        return Invite(token: token, uri: uri ?? fields["uri"], expiresAt: expiresAt)
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func stanzaErrorCondition(_ iq: XMPPIQ) -> String {
        let error = iq.childErrorElement ?? iq.elements(forName: "error").first
        guard let error else { return "" }
        let names = [
            "item-not-found",
            "service-unavailable",
            "recipient-unavailable",
            "remote-server-not-found",
            "gone",
            "jid-malformed",
            "remote-server-timeout",
            "resource-constraint",
        ]
        for name in names where error.elements(forName: name).first != nil {
            return name
        }
        return (error.children?.compactMap { ($0 as? XMLElement)?.name }.first) ?? ""
    }

    private func buddy(from user: XMPPUserMemoryStorageObject) -> Buddy? {
        guard let local = user.jid.user, let username = Username(local) else { return nil }
        let display = DisplayName.visibleName(
            nickname: user.nickname.isEmpty ? nil : user.nickname,
            username: username
        )
        return Buddy(
            username: username,
            displayName: display,
            presence: Self.presence(from: user),
            statusText: user.primaryResource?.presence.status ?? "",
            blocked: blocked.contains(username.rawValue)
        )
    }

    private func sendRegistration() throws {
        guard let pending = pendingRegister else { return }
        guard let host = XMPPJID(string: endpoint.domain) else {
            throw MessagingClientError("Could not create the account.")
        }
        // XEP-0445: submit preauth token first, then IBR.
        let id = "preauth-\(UUID().uuidString)"
        awaitingPreauthID = id
        let preauth = XMLElement(name: "preauth", xmlns: "urn:xmpp:pars:0")
        preauth.addAttribute(withName: "token", stringValue: pending.inviteToken)
        let iq = XMPPIQ(type: "set", to: host, elementID: id, child: preauth)
        stream.send(iq)
    }

    private func sendRegisterForm() throws {
        guard let pending = pendingRegister else { return }
        let username = XMLElement(name: "username", stringValue: pending.username.rawValue)
        let password = XMLElement(name: "password", stringValue: pending.password)
        let name = XMLElement(name: "name", stringValue: pending.displayName.rawValue)
        try stream.register(with: [username, password, name])
    }

    private func handlePreauth(_ iq: XMPPIQ) -> Bool {
        guard let id = iq.elementID, id == awaitingPreauthID else { return false }
        awaitingPreauthID = nil
        if iq.isErrorIQ {
            setConnectionState(.authenticationFailed)
            failLogin("Invite was rejected.", stanza: iq)
            pendingRegister = nil
            stream.disconnect()
            return true
        }
        guard iq.isResultIQ else { return true }
        do {
            try sendRegisterForm()
        } catch {
            setConnectionState(.authenticationFailed)
            failLogin("Could not start registration.", error: error)
            pendingRegister = nil
            stream.disconnect()
        }
        return true
    }

    private func sendProfilePublish(json: String, continuation: CheckedContinuation<Void, Error>) {
        let id = "profile-set-\(UUID().uuidString)"
        profilePublishes[id] = continuation
        let entry = XMLElement(name: "profile", xmlns: UserProfile.node)
        entry.stringValue = json
        let item = XMLElement(name: "item")
        item.addAttribute(withName: "id", stringValue: "current")
        item.addChild(entry)
        let publish = XMLElement(name: "publish")
        publish.addAttribute(withName: "node", stringValue: UserProfile.node)
        publish.addChild(item)
        let pubsub = XMLElement(name: "pubsub", xmlns: "http://jabber.org/protocol/pubsub")
        pubsub.addChild(publish)
        // Open + persistent so friends (and a future HTTP gateway) can read the page.
        let options = XMLElement(name: "publish-options")
        let form = XMLElement(name: "x", xmlns: "jabber:x:data")
        form.addAttribute(withName: "type", stringValue: "submit")
        form.addChild(Self.dataField(varName: "FORM_TYPE", type: "hidden", value: "http://jabber.org/protocol/pubsub#publish-options"))
        form.addChild(Self.dataField(varName: "pubsub#persist_items", value: "true"))
        form.addChild(Self.dataField(varName: "pubsub#access_model", value: "open"))
        form.addChild(Self.dataField(varName: "pubsub#max_items", value: "1"))
        options.addChild(form)
        pubsub.addChild(options)
        let iq = XMPPIQ(type: "set", elementID: id, child: pubsub)
        stream.send(iq)
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            self?.finishProfilePublish(id: id, result: .failure(MessagingClientError("Could not save profile.")))
        }
    }

    private func sendProfileFetch(to jid: XMPPJID, continuation: CheckedContinuation<UserProfile, Error>) {
        let id = "profile-get-\(UUID().uuidString)"
        profileFetches[id] = continuation
        let items = XMLElement(name: "items")
        items.addAttribute(withName: "node", stringValue: UserProfile.node)
        items.addAttribute(withName: "max_items", stringValue: "1")
        let pubsub = XMLElement(name: "pubsub", xmlns: "http://jabber.org/protocol/pubsub")
        pubsub.addChild(items)
        let iq = XMPPIQ(type: "get", to: jid, elementID: id, child: pubsub)
        stream.send(iq)
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            self?.finishProfileFetch(id: id, result: .failure(MessagingClientError("Could not load profile.")))
        }
    }

    private func finishProfilePublish(id: String, result: Result<Void, Error>) {
        guard let continuation = profilePublishes.removeValue(forKey: id) else { return }
        continuation.resume(with: result)
    }

    private func finishProfileFetch(id: String, result: Result<UserProfile, Error>) {
        guard let continuation = profileFetches.removeValue(forKey: id) else { return }
        continuation.resume(with: result)
    }

    private func handleProfileIQ(_ iq: XMPPIQ) -> Bool {
        guard let id = iq.elementID else { return false }
        if profilePublishes[id] != nil {
            if iq.isErrorIQ {
                finishProfilePublish(id: id, result: .failure(clientError("Could not save profile.", stanza: iq)))
            } else {
                finishProfilePublish(id: id, result: .success(()))
            }
            return true
        }
        if profileFetches[id] != nil {
            if iq.isErrorIQ {
                let condition = stanzaErrorCondition(iq)
                if condition == "item-not-found" {
                    finishProfileFetch(id: id, result: .success(UserProfile()))
                } else {
                    finishProfileFetch(id: id, result: .failure(clientError("Could not load profile.", stanza: iq)))
                }
                return true
            }
            finishProfileFetch(id: id, result: .success(Self.parseProfile(from: iq)))
            return true
        }
        return false
    }

    private static func parseProfile(from iq: XMPPIQ) -> UserProfile {
        let pubsub = iq.elements(forName: "pubsub").first
            ?? iq.childElement
        let items = pubsub?.elements(forName: "items").first
        let item = items?.elements(forName: "item").first
        let profileEl = item?.elements(forName: "profile").first
            ?? item?.children?.compactMap { $0 as? XMLElement }.first
        guard let raw = profileEl?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let profile = try? UserProfile.decodeJSON(data) else {
            return UserProfile()
        }
        return profile
    }

    private static func dataField(varName: String, type: String? = nil, value: String) -> XMLElement {
        let field = XMLElement(name: "field")
        field.addAttribute(withName: "var", stringValue: varName)
        if let type {
            field.addAttribute(withName: "type", stringValue: type)
        }
        field.addChild(XMLElement(name: "value", stringValue: value))
        return field
    }

    private func sendVCard(jpeg: Data?, displayName: DisplayName?) {
        let vCard = XMLElement(name: "vCard", xmlns: "vcard-temp")
        if let displayName {
            vCard.addChild(XMLElement(name: "FN", stringValue: displayName.rawValue))
            vCard.addChild(XMLElement(name: "NICKNAME", stringValue: displayName.rawValue))
        }
        if let jpeg {
            let photo = XMLElement(name: "PHOTO")
            photo.addChild(XMLElement(name: "TYPE", stringValue: "image/jpeg"))
            photo.addChild(XMLElement(name: "BINVAL", stringValue: jpeg.base64EncodedString()))
            vCard.addChild(photo)
        }
        let iq = XMPPIQ(type: "set", elementID: "vcard-set-\(UUID().uuidString)", child: vCard)
        stream.send(iq)
    }

    private func requestVCard(for username: Username) {
        guard let jid = jid(for: username) else { return }
        let vCard = XMLElement(name: "vCard", xmlns: "vcard-temp")
        let iq = XMPPIQ(type: "get", to: jid, elementID: "vcard-\(username.rawValue)", child: vCard)
        stream.send(iq)
    }

    private func handleVCardIQ(_ iq: XMPPIQ) -> Bool {
        guard let vCard = iq.childElement, vCard.name == "vCard" else { return false }
        let local = iq.from?.user ?? signedInUsername?.rawValue
        guard let local, let username = Username(local) else { return true }
        if let jpeg = Self.jpeg(from: vCard) {
            if username == signedInUsername {
                ownAvatarJPEG = jpeg
            }
            continuation.yield(.avatarReceived(username: username, jpeg: jpeg))
        }
        return true
    }

    private static func jpeg(from vCard: XMLElement) -> Data? {
        guard let photo = vCard.elements(forName: "PHOTO").first else { return nil }
        let raw = photo.elements(forName: "BINVAL").first?.stringValue ?? photo.stringValue
        guard let raw else { return nil }
        return Data(base64Encoded: raw, options: .ignoreUnknownCharacters)
    }

    private static func presence(from user: XMPPUserMemoryStorageObject) -> Presence {
        guard user.isOnline else { return .offline }
        switch user.primaryResource?.presence.show {
        case "away": return .away
        case "xa": return .idle
        case "dnd": return .busy
        default: return .online
        }
    }

    private static func show(for presence: Presence) -> String? {
        switch presence {
        case .online, .offline: return nil
        case .away: return "away"
        case .idle: return "xa"
        case .busy: return "dnd"
        }
    }
}

extension XMPPMessagingClient: XMPPStreamDelegate {
    public func xmppStream(_ sender: XMPPStream, willSecureWithSettings settings: NSMutableDictionary) {
        if endpoint.trustSelfSignedCertificates {
            settings["GCDAsyncSocketManuallyEvaluateTrust"] = true
        }
    }

    public func xmppStream(
        _ sender: XMPPStream,
        didReceive trust: SecTrust,
        completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(endpoint.trustSelfSignedCertificates)
    }

    public func xmppStreamDidConnect(_ sender: XMPPStream) {
        setConnectionState(.authenticating)
        do {
            if pendingRegister != nil {
                try sendRegistration()
            } else {
                try sender.authenticate(withPassword: password)
            }
        } catch {
            setConnectionState(.authenticationFailed)
            failLogin("Could not start authentication.", error: error)
        }
    }

    public func xmppStreamDidRegister(_ sender: XMPPStream) {
        wantsReconnect = true
        do {
            try sender.authenticate(withPassword: password)
        } catch {
            setConnectionState(.authenticationFailed)
            failLogin("Account created, but sign-in failed.", error: error)
        }
    }

    public func xmppStream(_ sender: XMPPStream, didNotRegister error: XMLElement) {
        setConnectionState(.authenticationFailed)
        failLogin("Could not create the account.", stanza: error)
        pendingRegister = nil
        awaitingPreauthID = nil
        sender.disconnect()
    }

    public func xmppStreamDidAuthenticate(_ sender: XMPPStream) {
        sender.send(XMPPPresence())
        if let pending = pendingRegister {
            sendVCard(jpeg: nil, displayName: pending.displayName)
            pendingRegister = nil
        }
        if let username = signedInUsername {
            requestVCard(for: username)
        }
        setConnectionState(.online)
        finishLogin(.success(()))
    }

    public func xmppStream(_ sender: XMPPStream, didNotAuthenticate error: XMLElement) {
        setConnectionState(.authenticationFailed)
        failLogin("Authentication failed.", stanza: error)
        sender.disconnect()
    }

    public func xmppStream(_ sender: XMPPStream, didReceiveError error: XMLElement) {
        lastStreamErrorXML = Self.dumpXML(error)
    }

    public func xmppStreamConnectDidTimeout(_ sender: XMPPStream) {
        failLogin("Connection timed out.")
    }

    public func xmppStream(_ sender: XMPPStream, didReceive iq: XMPPIQ) -> Bool {
        if handlePreauth(iq) { return true }
        if handleAccountLookup(iq) { return true }
        if handleInviteCreation(iq) { return true }
        if handleProfileIQ(iq) { return true }
        return handleVCardIQ(iq)
    }

    public func xmppStream(_ sender: XMPPStream, didReceive message: XMPPMessage) {
        guard message.isChatMessageWithBody,
              let body = message.body,
              let local = message.from?.user,
              let username = Username(local),
              local != sender.myJID?.user else {
            return
        }
        continuation.yield(.messageReceived(Message(
            counterpart: username,
            direction: .incoming,
            body: body,
            stanzaID: message.elementID,
            originID: message.originId
        )))
    }

    public func xmppStreamDidDisconnect(_ sender: XMPPStream, withError error: Error?) {
        if login != nil {
            failLogin("Could not connect to the server.", error: error)
        }
        lastStreamErrorXML = nil
        if connectionState != .authenticationFailed {
            setConnectionState(wantsReconnect ? .reconnecting : .offline)
        }
    }
}

extension XMPPMessagingClient: XMPPRosterDelegate {
    public func xmppRosterDidEndPopulating(_ sender: XMPPRoster) {
        publishRoster()
    }

    public func xmppRoster(_ sender: XMPPRoster, didReceivePresenceSubscriptionRequest presence: XMPPPresence) {
        guard let local = presence.from?.user, let username = Username(local) else { return }
        let display = presence.from?.user.flatMap { DisplayName($0) }
        continuation.yield(.buddyRequestReceived(username: username, displayName: display))
    }
}

extension XMPPMessagingClient: XMPPRosterMemoryStorageDelegate {
    public func xmppRosterDidChange(_ sender: XMPPRosterMemoryStorage) {
        publishRoster()
    }

    public func xmppRoster(_ sender: XMPPRosterMemoryStorage, didUpdateUser user: XMPPUserMemoryStorageObject) {
        guard let buddy = buddy(from: user) else { return }
        continuation.yield(.buddyPresenceChanged(buddy))
    }
}

extension XMPPMessagingClient: XMPPReconnectDelegate {
    public func xmppReconnect(_ sender: XMPPReconnect, shouldAttemptAutoReconnect reachabilityFlags: SCNetworkReachabilityFlags) -> Bool {
        wantsReconnect && pendingRegister == nil
    }
}
