import AgenticDeveloperHubSDKCore
import AppKit
import Combine
import Foundation
import os

/// The app's view of the Claude accounts it has saved, and the one place that
/// changes them.
///
/// **The engine changes the accounts; this store shows them.** Every read and
/// write of a saved account goes through `ClaudeAccountEngine`, the same code
/// stenographerd and the CLIs run, so a switch here holds the same
/// cross-process lock theirs do. This store keeps what only an app has: the
/// watcher, the busy and error state a panel draws, and the prompts.
///
/// **The Keychain is the store.** The app's own saved accounts are read and
/// written in-process (`ClaudeKeychain`); Claude Code's login item goes through
/// `security(1)`, exactly as `claude` reaches it, because an in-process access
/// to that item asks for the password on every call and "Always Allow" cannot
/// make it stop (`ClaudeCodeKeychainItem` has the why).
///
/// Two questions still belong to `claude` itself and are still asked of it:
/// whether a login is live at all (`claude auth status`), and the interactive
/// login and logout flows. Those are Claude Code's own business, not a
/// credential read.
///
/// A singleton because the things that need it are scattered across the app and
/// must agree: the settings panel, both Claude menus, and the quotas window's
/// gear popover all draw the same list, and all three would otherwise each run
/// their own `list --json`.
///
/// What is the host app's to decide — whether logins autosave,
/// holding background rounds during a switch, and renewing the target login —
/// it asks of the `ClaudeAuthStoreDelegate` handed to `start(delegate:)`.
@MainActor
public final class ClaudeAuthStore {

    public static let shared = ClaudeAuthStore()

    /// Every saved account, plus who is logged in.
    public private(set) var listing: ClaudeAccountListing = .empty
    /// Whether `listing` has been read at all. Before the first reload lands it
    /// is `.empty` because nothing has looked, not because there is nothing —
    /// and the quotas window must not tell anyone to go and add an account on
    /// the strength of a list nobody has read yet.
    public private(set) var hasListed = false
    /// Whether `claude` reports a live login at all — the one question
    /// `~/.claude.json` cannot answer, since it keeps naming the last account
    /// after a logout. Gates the Logout controls.
    /// False too when `claude` couldn't be asked.
    public private(set) var isLoggedIn = false
    /// Whether `claude` said that there is no login.
    private var isLoggedOut = false
    /// The identity `~/.claude.json` names, refreshed by the watcher.
    public private(set) var identity = ClaudeLoginIdentity()
    /// What a panel has to show: what went wrong in the last operation or read,
    /// else why a login still waiting to be saved isn't. The second is the
    /// waiting retry's own, so it goes when the retry ends. Logged out, there is
    /// no login to save and none is shown.
    public var lastError: String? { reported ?? (isLoggedOut ? nil : autosaveRetry?.shown) }
    /// What went wrong in the last operation or read.
    private var reported: String?
    /// An operation is in flight; the panel disables its buttons on this.
    public var isBusy: Bool { busyCount > 0 }
    /// Operations in flight. A count, not a flag: an autosave can start and
    /// finish in the middle of a switch, and a flag it cleared would report the
    /// switch done while it was still writing.
    private var busyCount = 0
    /// The account a switch is moving to, from the moment it starts until its
    /// reload has landed — by which point `identityChanges` has fired and every
    /// view ordering accounts by who is logged in has redrawn. Nil otherwise.
    public private(set) var switchingTo: String?

    /// Fires whenever any of the above changed. A view subscribes to it with
    /// Combine.
    public let changes = PassthroughSubject<Void, Never>()
    /// Fires with the new identity the moment the machine-wide login becomes
    /// someone else — the one change a view ordering accounts by "who is logged
    /// in" has to hear about, and which `changes` (busy flags, errors, reloads)
    /// would bury.
    public let identityChanges = PassthroughSubject<ClaudeLoginIdentity, Never>()

    /// A machine-wide login is expected shortly, because the user chose Login
    /// from the Auth menu. The watcher then offers to save the credentials it
    /// sees arrive, which an ambient identity change must not do.
    private var isAwaitingLogin = false
    private var watcher: Timer?
    private var lastConfigWrite: Date?
    private var lastSeenIdentity = ClaudeLoginIdentity()
    private var delegate: (any ClaudeAuthStoreDelegate)?
    /// When a failed autosave is tried again, nil when none is waiting.
    private(set) var autosaveRetry: ClaudeAutosaveRetry?
    /// The retry of a failed autosave running now, nil when none is.
    private(set) var autosaveAttempt: Task<Void, Never>?
    /// Every saved-account read and write. Live keychain, live login, the
    /// token endpoint and the shared credential lock.
    private let engine: ClaudeAccountEngine
    /// What this Mac says besides the saved accounts.
    private let machine: ClaudeAuthMachine

    /// An app uses ``shared``. A test gives an engine and a Mac of its own.
    init(engine: ClaudeAccountEngine = ClaudeAccountEngine(), machine: ClaudeAuthMachine = .live) {
        self.engine = engine
        self.machine = machine
    }

    /// The delegate, which `start(delegate:)` must have installed: a store
    /// asked to save or switch before the app said how is a launch-order bug.
    private var host: any ClaudeAuthStoreDelegate {
        guard let delegate else {
            preconditionFailure("ClaudeAuthStore.start(delegate:) must run before the store is used")
        }
        return delegate
    }

    // MARK: - Lifecycle

    /// Begins watching `~/.claude.json` and loads the first listing. Safe to
    /// call more than once; the store keeps the first delegate.
    public func start(delegate: any ClaudeAuthStoreDelegate) {
        guard watcher == nil else { return }
        prepare(delegate: delegate)
        let timer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 1.0
        watcher = timer
        Task { await reload() }
    }

    /// Everything ``start(delegate:)`` does before the watcher runs.
    func prepare(delegate: any ClaudeAuthStoreDelegate) {
        self.delegate = delegate
        lastSeenIdentity = machine.identity()
        identity = lastSeenIdentity
        lastConfigWrite = machine.configModified()
    }

    /// One watcher tick. The mtime is checked first because `~/.claude.json` is
    /// most of a megabyte and `claude` rewrites it wholesale — parsing it every
    /// three seconds to learn nothing would be the whole cost of this feature.
    func tick(at now: Date = Date()) {
        let written = machine.configModified()
        if written != lastConfigWrite {
            lastConfigWrite = written
            noticeIdentity(machine.identity())
        }
        retryAutosave(at: now)
    }

    /// Tries a failed autosave again once its wait is over. Until the login is
    /// saved, the next switch writes over it.
    ///
    /// Only a retry of one that failed since launch. A current login that isn't
    /// saved at launch may be one the user forgot on purpose, which nothing
    /// records, so it waits for the next login like any other.
    ///
    /// The retries end when the login is saved, when it changes, when autosave is
    /// off, and when Claude Code is logged out: by `logout()`, or because `claude`
    /// says so. A check that fails says nothing. Nor, for two minutes after the
    /// login changed, does "logged out": `/login` can write the name first.
    ///
    /// For those two minutes a token that moved on from another account's login is
    /// the new login, landing. Later it is that account's, refreshed, so the engine
    /// is told whose it was and refuses it.
    private func retryAutosave(at now: Date) {
        guard let retry = autosaveRetry, retry.isDue(at: now), autosaveAttempt == nil, !isBusy else { return }
        guard host.autoSavesLogins else {
            autosaveRetry = nil
            changes.send()
            return
        }
        autosaveAttempt = Task {
            defer { autosaveAttempt = nil }
            do {
                try await engine.saveLogin(heldBy: retry.isLanding(at: now) ? nil : retry.holder)
                if autosaveRetry == retry { autosaveRetry = nil }
                await reload()
            } catch {
                await postpone(retry, after: error, at: now)
            }
        }
    }

    /// Lengthens the wait of `retry`, which just failed with `error`.
    ///
    /// Quiet while the reason is the one already shown. A new reason is shown
    /// once: it may be the one the user can do something about.
    private func postpone(_ retry: ClaudeAutosaveRetry, after error: any Error, at now: Date) async {
        // A logout in a terminal leaves `~/.claude.json` as it was, so nothing
        // announced it. A refusal about whose the login is means there is one.
        let isLoggedIn = error is ClaudeLiveLoginError ? true : await machine.isLoggedIn()
        // A logout or another login may have ended this retry meanwhile.
        guard autosaveRetry == retry else { return }
        if isLoggedIn == false {
            let isLanding = retry.isLanding(at: now)
            autosaveRetry = isLanding ? retry.postponed(from: now, after: error, showing: retry.shown) : nil
            // No login is nothing to report: once the reload has seen that, an
            // earlier reason is off the screen.
            if !isLanding || lastError != nil { await reload() }
            return
        }
        let reason = error.localizedDescription
        autosaveRetry = retry.postponed(from: now, after: error, showing: reason)
        guard !isLoggedOut else {
            // The login may be back, and only a reload sees that and shows the reason.
            await reload()
            return
        }
        guard reason != retry.shown else { return }
        reported = nil
        changes.send()
    }

    /// Acts on `current` if it is a different login from the last one seen —
    /// from the watcher, or from a reload after this app switched accounts
    /// itself, which must reorder everything at once rather than wait for a tick
    /// that would then find nothing new.
    private func noticeIdentity(_ current: ClaudeLoginIdentity) {
        identity = current
        guard current != lastSeenIdentity else { return }
        let previous = lastSeenIdentity
        lastSeenIdentity = current
        changes.send()
        identityChanges.send(current)
        Task { await loginChanged(from: previous, to: current) }
    }

    /// The machine-wide login became someone else.
    ///
    /// Autosave is deliberately unconditional about *how* the change happened:
    /// a `/login` in a terminal, an `oauth switch` from this app, someone else's
    /// script — all of them leave a credential in the Keychain that exists
    /// nowhere else until it is captured, and the point of the setting is that
    /// the user stops having to notice. `oauth save` is idempotent for a login
    /// already filed under that name, so the switch case costs a no-op.
    private func loginChanged(from previous: ClaudeLoginIdentity, to current: ClaudeLoginIdentity) async {
        autosaveRetry = nil
        await reload()
        guard !current.isEmpty else { return }
        let wasAwaited = isAwaitingLogin
        isAwaitingLogin = false
        if host.autoSavesLogins {
            await save(isAutosave: true, landsBy: Date().addingTimeInterval(ClaudeAutosaveRetry.landing))
            return
        }
        guard wasAwaited || previous.isEmpty else { return }
        // A login the user asked for, with autosave off: offer to keep it,
        // because the credential now in the Keychain is replaced by the next
        // login and recoverable after that by nothing short of a browser flow.
        guard !listing.currentLoginIsSaved else { return }
        let save = ClaudeAuthPrompts.confirmSaveLogin(named: current.displayName)
        if save { await saveCurrentLogin(silentIfAlreadySaved: false) }
    }

    // MARK: - Reading

    /// Re-reads both keychains and the login state.
    ///
    /// This reads only the app's OWN keychain items, never Claude Code's:
    /// drawing a list of accounts has no use for a credential. Who is logged in
    /// comes from `~/.claude.json`, which is a file read. (Claude Code's item is
    /// read on each publisher round, through `security(1)` so it never prompts —
    /// see the app's `holdingCredentialRounds`.)
    ///
    /// A login that changed since the last look is announced from here too, so
    /// an in-app switch reorders every view the moment its reload lands.
    public func reload() async {
        do {
            listing = try await engine.listing()
            // The accounts that were read are drawn; the error says some weren't.
            reported = listing.readFailure?.localizedDescription
        } catch {
            listing = .empty
            reported = error.localizedDescription
        }
        hasListed = true
        let loginState = await machine.isLoggedIn()
        isLoggedIn = loginState == true
        isLoggedOut = loginState == false
        // Here and not only when it is due, so that a login saved some other way
        // and then forgotten isn't saved again. One still being written is for
        // `postpone` to give up on.
        let isLanding = autosaveRetry?.isLanding(at: Date()) ?? false
        if listing.currentLoginIsSaved || (isLoggedOut && !isLanding) { autosaveRetry = nil }
        lastConfigWrite = machine.configModified()
        noticeIdentity(machine.identity())
        // The saved account matching the login, not the login's email: the two
        // are usually the same string and occasionally are not, and it is the
        // saved *name* the menus draw a checkmark beside.
        let currentName = listing.accounts.first(where: { $0.isCurrentLogin })?.name
        ClaudeAuthSnapshot.publish(ClaudeAuthSnapshot(
            oauthAccountNames: listing.oauthAccountNames,
            currentAccountName: currentName ?? identity.displayName,
            isLoggedIn: isLoggedIn))
        changes.send()
    }

    /// The token stored in one keychain item, fetched only when someone asks to
    /// see or copy it. The table's own read never carries a secret.
    ///
    /// Addressed by item rather than by account name, because a name can have
    /// both a login and a setup token saved under it and the eye button is on
    /// one row, not on the name.
    public func revealToken(forItem itemKey: String) async -> String? {
        do {
            return try await engine.revealToken(itemKey: itemKey)
        } catch {
            reported = error.localizedDescription
            changes.send()
            return nil
        }
    }

    // MARK: - Writing

    /// Stores a long-lived token the user pasted, under `name`.
    ///
    /// Its own record, never merged with a login saved under the same name: the
    /// two bill against different rate-limit buckets, so folding them together
    /// would mean one row and one usage number for two different measurements.
    /// A setup token already saved for this name is replaced — that is the same
    /// credential being re-pasted.
    @discardableResult
    public func saveLongLivedToken(name: String, token: String) async -> Bool {
        await perform {
            try await engine.saveToken(name: name, token: token)
        }
    }

    /// Copies the machine-wide login into the app's store, under the name
    /// the account itself reports.
    ///
    /// It opens Claude Code's own keychain item, through `security(1)`, so no
    /// permission dialog appears.
    ///
    /// Saved as a login record and nothing else. A setup token stored under the
    /// same name is a separate record and is left exactly as it was.
    ///
    /// An autosave (`silentIfAlreadySaved`) that fails, whatever the reason, is
    /// tried again by the watcher (`retryAutosave`).
    @discardableResult
    public func saveCurrentLogin(silentIfAlreadySaved: Bool) async -> Bool {
        await save(isAutosave: silentIfAlreadySaved, landsBy: nil)
    }

    /// `landsBy` is for an autosave set off by a change of login: until then,
    /// `claude` saying that it is logged out may mean the login isn't written yet.
    ///
    /// What an earlier try found out about whose the login is, and how long a login
    /// may still be landing, are kept for the retries. This save isn't told: the
    /// app's own command comes here too, and it is how the user says that the login
    /// is theirs.
    @discardableResult
    private func save(isAutosave: Bool, landsBy: Date?) async -> Bool {
        if isAutosave && listing.currentLoginIsSaved { return true }
        let earlier = autosaveRetry
        var failure: (any Error)?
        let isSaved = await perform {
            do {
                try await engine.saveLogin()
                // Before the reload, which shows what a waiting retry last said.
                autosaveRetry = nil
            } catch {
                failure = error
                throw error
            }
        }
        guard let failure, isAutosave, !listing.currentLoginIsSaved, landsBy != nil || !isLoggedOut else {
            return isSaved
        }
        // From here on the reason is the retry's to show.
        autosaveRetry = ClaudeAutosaveRetry(
            from: Date(), after: failure, heldBy: earlier?.holder, showing: isLoggedOut ? nil : reported,
            landsBy: landsBy ?? earlier?.landsBy)
        reported = nil
        if isLoggedOut { changes.send() }
        return false
    }

    /// Drops one saved credential, from whichever keychain it is in. The other
    /// kind saved under the same name stays, and it never touches the credential
    /// Claude Code itself is using.
    @discardableResult
    public func forget(_ record: ClaudeAccountRecord) async -> Bool {
        await perform {
            try await engine.forget(itemKey: record.itemKey)
        }
    }

    /// Installs saved account `name` as the machine-wide login.
    ///
    /// Two writes, because a login is two things: the credential goes into
    /// Claude Code's keychain item (edited in place, so the MCP-server
    /// authorizations beside it survive), and the account's profile block goes
    /// back into `~/.claude.json`, so every reader of "who is logged in" — this
    /// app, the status line, `claude` itself — agrees immediately rather than at
    /// the next `claude` run. The two land together or not at all
    /// (`switchLiveLogin`).
    ///
    /// In order:
    /// 1. **Refused outright** while another switch is running — two switches
    ///    interleaving their keychain writes leave one account's credential under
    ///    the other's identity — and a no-op for the account already logged in.
    /// 2. **The target is renewed** by the delegate (through the engine), which proves
    ///    its refresh token is alive before anything is overwritten.
    /// 3. **The outgoing login is filed, then the target installed**, from one
    ///    read of Claude Code's item. Installing overwrites that item, which holds
    ///    the only copy of the outgoing account's current refresh token — Claude
    ///    Code has been refreshing it since the account was saved — so a failure
    ///    to file it stops the switch ("login expired" on the way back, 2.159.2).
    ///
    /// No publisher round runs meanwhile: one could be refreshing the very login
    /// this switch is renewing, and a refresh token spent twice leaves one side
    /// holding a dead login.
    @discardableResult
    public func switchTo(account name: String) async -> Bool {
        guard !isBusy else {
            reported = "Another account change is still finishing — try again in a moment."
            changes.send()
            return false
        }
        switchingTo = name
        // `perform` sends `changes` as it starts, which is what tells a view
        // this switch began; this one tells it the reload has landed.
        defer {
            switchingTo = nil
            changes.send()
        }
        return await perform {
            let engine = engine
            try await host.holdingCredentialRounds {
                // The store, not its host, crosses into the engine's
                // `@Sendable` renewer: a main-actor class is Sendable, and the
                // renewer hops back to the main actor to reach the host.
                try await engine.switchTo(account: name) { @MainActor [self] saved in
                    await host.renewLogin(saved)
                }
            }
        }
    }

    /// Logs Claude Code out machine-wide.
    @discardableResult
    public func logout() async -> Bool {
        await perform {
            try await machine.logOut()
            autosaveRetry = nil
        }
    }

    /// Mints a long-lived token via `claude setup-token` and returns it,
    /// unsaved — the caller shows it, and saves it when the user dismisses.
    public func mintLongLivedToken() async -> String? {
        busyCount += 1
        changes.send()
        defer {
            busyCount -= 1
            changes.send()
        }
        do {
            return try await ClaudeSetupTokenMinter.mint()
        } catch {
            reported = error.localizedDescription
            return nil
        }
    }

    /// Opens a terminal running `claude auth login`, and arms the watcher to
    /// offer to save whatever login comes back.
    ///
    /// A terminal and not a subprocess: the flow is interactive, and its output
    /// is a browser handshake the user has to see. The watcher is how the app
    /// learns it finished — there is no process here to await.
    public func beginLogin() {
        isAwaitingLogin = true
        do {
            guard let binary = ClaudeAuthCLI.claudeBinary() else {
                throw ClaudeAuthCLI.CLIError.binaryNotFound("claude")
            }
            // The absolute path, because a `.command` file runs under `sh` with
            // the system PATH and never sees the user's ~/.local/bin.
            try ClaudeAuthTerminal.run(command: "\(binary) auth login")
        } catch {
            isAwaitingLogin = false
            reported = error.localizedDescription
            changes.send()
        }
    }

    /// Runs one mutation, reloading afterwards either way — a failed `oauth
    /// switch` still leaves a store worth re-reading, and a stale panel after a
    /// refusal is how a user deletes the wrong row next.
    private func perform(_ body: () async throws -> Void) async -> Bool {
        busyCount += 1
        reported = nil
        changes.send()
        var succeeded = true
        do {
            try await body()
        } catch {
            reported = error.localizedDescription
            succeeded = false
        }
        busyCount -= 1
        let failure = reported
        await reload()
        // The reload is a fresh read, and it reports its own health — including
        // clearing `reported` when it goes well. Left alone, a successful read
        // after a refused mutation erased the refusal before anything could
        // draw it, which is a mutation that silently does nothing.
        if let failure {
            reported = failure
            changes.send()
        }
        return succeeded
    }
}

/// When a failed autosave is tried again: ten seconds on, then twice as long
/// each time, up to every ten minutes. Each try reads the keychain and runs
/// `security`, and a failure that lasts is waiting for a person.
struct ClaudeAutosaveRetry: Equatable {
    static let first: TimeInterval = 10
    static let longest: TimeInterval = 600
    /// How long after a change of login its credential may still be on the way.
    static let landing: TimeInterval = 120
    /// How long before the end of that the last try is due: more than one tick.
    private static let margin: TimeInterval = 5

    /// The reason last shown for the failure.
    let shown: String?
    /// The saved account a try showed the login to be. Once Claude Code refreshes
    /// that login, nothing else shows it, so every retry after `landsBy` is told.
    let holder: String?
    /// Until when the login may still be being written, nil when no change of login
    /// set this off. `claude` saying it is logged in doesn't end it: the item may
    /// still hold the login from before.
    let landsBy: Date?
    private let id = UUID()
    private let wait: TimeInterval
    private let due: Date

    init(
        from now: Date, wait: TimeInterval = Self.first, after error: any Error, heldBy holder: String?,
        showing reason: String?, landsBy: Date?
    ) {
        self.wait = wait
        self.holder = Self.holder(in: error) ?? holder
        self.landsBy = landsBy
        shown = reason
        // The last try for a login on its way comes before that time is up.
        let last = landsBy?.addingTimeInterval(-Self.margin) ?? .distantPast
        let next = now.addingTimeInterval(wait)
        due = now < last ? min(next, last) : next
    }

    func isDue(at now: Date) -> Bool { now >= due }

    func isLanding(at now: Date) -> Bool { landsBy.map { now < $0 } ?? false }

    func postponed(from now: Date, after error: any Error, showing reason: String?) -> Self {
        Self(
            from: now, wait: min(wait * 2, Self.longest), after: error, heldBy: holder, showing: reason,
            landsBy: landsBy)
    }

    private static func holder(in error: any Error) -> String? {
        switch error as? ClaudeLiveLoginError {
        case .anotherAccounts(let holder, _, _), .anothersLoginMoved(let holder, _): holder
        default: nil
        }
    }
}

/// What the store asks of this Mac besides the saved accounts.
struct ClaudeAuthMachine: Sendable {
    /// Who `~/.claude.json` names.
    var identity: @Sendable () -> ClaudeLoginIdentity
    /// When that file was last written.
    var configModified: @Sendable () -> Date?
    /// Whether `claude` has a login at all. Nil when that couldn't be told.
    var isLoggedIn: @Sendable () async -> Bool?
    /// Logs `claude` out.
    var logOut: @Sendable () async throws -> Void

    static let live = ClaudeAuthMachine(
        identity: { ClaudeLoginIdentity.current() },
        configModified: { ClaudeLoginIdentity.configModified() },
        isLoggedIn: { await loginState(askedOf: ClaudeAuthCLI.claudeBinary()) },
        logOut: { _ = try await ClaudeAuthCLI.claude(["auth", "logout"]) })

    /// `claude auth status --json` — the only cheap, read-only answer to "is
    /// there a login at all". `~/.claude.json` goes on naming the last account
    /// after a logout, so it cannot be asked this.
    ///
    /// The answer is what it prints, whatever its exit status: it exits 1 when it
    /// is logged out, and so does a `claude` that broke. Nil when there is no
    /// `claude`, it didn't finish, or it printed no answer.
    static func loginState(askedOf claude: String?, timeout: TimeInterval = 30) async -> Bool? {
        guard let claude,
              let output = try? await ClaudeAuthCLI.run(
                executable: claude, arguments: ["auth", "status", "--json"], timeout: timeout),
              let json = try? JSONSerialization.jsonObject(with: Data(output.stdout.utf8)) as? [String: Any]
        else { return nil }
        return json["loggedIn"] as? Bool
    }
}

/// What the menus need from `ClaudeAuthStore`, readable from anywhere.
///
/// `MenuSection.items(snapshot:)` is `nonisolated` and `Sendable`, so the
/// global menu builds its items outside the main actor and cannot ask a
/// `@MainActor` store anything. This is the small, immutable answer the store
/// publishes on every reload for it — no menu ever runs a CLI to draw itself.
public struct ClaudeAuthSnapshot: Sendable, Equatable {

    public var oauthAccountNames: [String] = []
    /// The account `~/.claude.json` names, for the checkmark in the menu.
    public var currentAccountName: String = ""
    public var isLoggedIn = false

    private static let box = Box()

    public static var current: ClaudeAuthSnapshot { box.value }

    public static func publish(_ snapshot: ClaudeAuthSnapshot) { box.value = snapshot }

    private final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var stored = ClaudeAuthSnapshot()
        var value: ClaudeAuthSnapshot {
            get { lock.lock(); defer { lock.unlock() }; return stored }
            set { lock.lock(); stored = newValue; lock.unlock() }
        }
    }
}

extension ClaudeAuthStore: Loggable {
    public static nonisolated let logger = makeLogger()
}
