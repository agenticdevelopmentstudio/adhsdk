import AgenticDeveloperHubSDK
import AgenticDeveloperHubSDKClaudeAccounts
import Foundation

/// The account command — saved Claude accounts from the terminal: quota,
/// which account this terminal bills, pinning a terminal to an account, and the
/// machine-wide switch. A host app runs it as a subcommand of its own CLI;
/// `claude-accounts` runs it on its own.
///
/// This file is the command surface only. Where the answers come from is the
/// caller's ``ClaudeAccountsTransport``: a host app's daemon (which relays
/// keychain work to its app), or ``ClaudeInProcessTransport``, the engine in
/// this process.
public enum ClaudeCommand {

    /// A token handed to a terminal must outlive the commands typed in it for a
    /// while: a login with minutes left would pin a terminal that stops working
    /// before the first reply.
    public static let terminalTokenLifetime: TimeInterval = 30 * 60

    /// How long `usage --loop` waits between passes when the caller doesn't say.
    /// A program with an app asks a daemon, which answers from its cache; one
    /// without sends real probes each pass, so it waits as long as the daemon
    /// does between its own.
    public static func defaultLoopInterval(for program: ClaudeCommandProgram) -> Duration {
        program.appName == nil ? .seconds(300) : .seconds(60)
    }

    /// The help `program` prints. The wording with an app is the host CLI's,
    /// unchanged; without one the lines about the app and its menu go.
    public static func helpText(for program: ClaudeCommandProgram) -> String {
        let list = program.appName.map { "saved accounts, as the \($0) app lists them" }
            ?? "saved accounts, and which keychain holds each"
        let switchLine = program.appName == nil
            ? "make <name> the machine-wide login"
            : "make <name> the machine-wide login, as the Auth menu does"
        let unattended = program.offersUnattended
        let which = unattended ? "which [--json]          " : "which                   "
        let switchTo = unattended ? "switch <name> [--any]   " : "switch <name>           "
        let anyLine = unattended
            ? "\n                          (--any reaches a login that is not marked)" : ""
        let markLines = unattended
            ? """

              mark <name>             let <name> run claude with no terminal
              unmark <name>           stop that
            """ : ""
        let legend = unattended ? "   ✓ marked for unattended use" : ""
        let doctor = program.appName == nil
            ? "check the saved accounts and this shell"
            : "check the daemon, the app and this shell"
        return """
            usage: \(program.name) [command]

              usage [name] [--json] [--loop] [--remeasure]
                                      quota and token state of every saved account (the default)
              list [--json]           \(list)
              \(which)the account this terminal bills
              use [name] [--login|--token]
                                      pin THIS terminal to an account (needs shell-init)
              clear                   unpin this terminal (needs shell-init)
              <name> [args…]          run claude once as <name>
              token [name] [--login|--token]
                                      print a saved account's token
              save <name>             save a `claude setup-token` token (stdin, or prompted)
              save-login              save the machine-wide login
              \(switchTo)\(switchLine)\(anyLine)\(markLines)
              forget <name> [--login|--token]
                                      drop a saved credential
              doctor                  \(doctor)
              shell-init              print the shell function `use`/`clear` need:
                                        eval "$(\(program.invocation("shell-init")))"

            👈 this terminal's account   🔑 the machine-wide login\(legend)

            """
    }
}

/// One invocation of the account command.
public struct ClaudeCommandRun: Sendable {
    let program: ClaudeCommandProgram
    let transport: any ClaudeAccountsTransport
    let terminal: any ClaudeTerminal
    let stdout: ClaudeOutput
    let stderr: ClaudeOutput
    let now: @Sendable () -> Date
    /// How long `usage --loop` waits between refreshes.
    let loopInterval: Duration
    /// Finds and checks the `claude` a start runs.
    let programCheck: ClaudeProgramCheck

    /// Runs `arguments` (everything after the program's own name) and returns
    /// the exit code. Never calls `exit`: the caller owns the process.
    public static func run(
        arguments: [String], program: ClaudeCommandProgram, transport: any ClaudeAccountsTransport,
        terminal: any ClaudeTerminal, stdout: ClaudeOutput, stderr: ClaudeOutput,
        now: @escaping @Sendable () -> Date = { Date() }, loopInterval: Duration? = nil,
        programCheck: ClaudeProgramCheck = ClaudeProgramCheck()
    ) async -> Int32 {
        await ClaudeCommandRun(
            program: program, transport: transport, terminal: terminal, stdout: stdout, stderr: stderr,
            now: now, loopInterval: loopInterval ?? ClaudeCommand.defaultLoopInterval(for: program),
            programCheck: programCheck
        ).run(arguments)
    }

    func run(_ args: [String]) async -> Int32 {
        guard let sub = args.first else { return await usage([]) }
        let rest = Array(args.dropFirst())
        switch sub {
        case "usage": return await usage(rest)
        case "list": return await list(rest)
        case "which": return wantsJSON(rest) ? await whichJSON() : await which()
        case "use": return await use(rest)
        case "clear": return clear()
        case "token": return await token(rest)
        case "save": return await save(rest)
        case "save-login": return await write(ClaudeAccountsWire.ClaudeAccountRequestDTO(operation: .saveLogin))
        case "switch": return await switchLogin(rest)
        case "mark" where program.offersUnattended: return await setUnattended(true, rest)
        case "unmark" where program.offersUnattended: return await setUnattended(false, rest)
        case "forget": return await forget(rest)
        case "doctor": return await doctor()
        case "shell-init":
            stdout.write(ClaudeShellInit.script(for: program))
            return 0
        case "help", "--help", "-h":
            stdout.write(ClaudeCommand.helpText(for: program))
            return 0
        default:
            if sub.hasPrefix("-") { return usageError("unknown option \(sub)") }
            return await launch(sub, arguments: rest)
        }
    }

    // MARK: - Reads

    private func usage(_ args: [String]) async -> Int32 {
        let loop = args.contains("--loop")
        var remeasure = args.contains("--remeasure")
        let name = positional(args)
        repeat {
            var account: String?
            var fetched: ClaudeAccountsWire.ClaudeAccountsDTO?
            if let name {
                // Resolved before anything is measured, so a mistyped name
                // costs no account a probe.
                if let states = await fetchAccountStates() {
                    let refs = ClaudeAccountsPresentation.refs(from: states)
                    switch ClaudeAccountsPresentation.resolve(name, among: refs) {
                    case .success(let hit): account = hit.account
                    case .failure(let failure): return fail(failure)
                    }
                    fetched = await fetchUsage(account: account, remeasure: remeasure)
                }
            } else {
                fetched = await fetchUsage(account: nil, remeasure: remeasure)
            }
            guard let accounts = fetched else {
                // A loop outlives a daemon restart: the reason is printed, and
                // the next tick asks again.
                guard loop else { return 1 }
                try? await Task.sleep(for: loopInterval)
                continue
            }
            remeasure = false
            var shown = accounts
            if let account {
                // A daemon may answer with every account it holds.
                shown = ClaudeAccountsWire.ClaudeAccountsDTO(
                    tokens: accounts.tokens.filter { $0.account == account },
                    quotas: accounts.quotas.filter { $0.account == account },
                    measuredAt: accounts.measuredAt)
            }
            if wantsJSON(args) {
                printJSONData(shown, to: stdout)
            } else {
                if loop { stdout.write("\u{1B}[H\u{1B}[2J") }
                stdout.write(ClaudeAccountsPresentation.usageTable(
                    shown, terminalAccount: await terminalAccount(), machineLogin: await markedLogin(in: shown),
                    now: now(), program: program))
            }
            if loop { try? await Task.sleep(for: loopInterval) }
        } while loop && !Task.isCancelled
        return 0
    }

    private func list(_ args: [String]) async -> Int32 {
        guard let reply = await fetchSavedReply() else { return 1 }
        let saved = reply.saved ?? []
        if wantsJSON(args) {
            printJSONData(saved, to: stdout)
        } else {
            stdout.write(ClaudeAccountsPresentation.savedTable(
                saved, terminalAccount: await terminalAccount(), machineLogin: markedLogin(in: saved), now: now(),
                showsUnattended: program.offersUnattended))
        }
        // The accounts are all there; which one is the current login is not known.
        if let reason = reply.message { stderr.write("\(program.name): \(reason)\n") }
        return 0
    }

    /// The name 🔑 goes to in `list`. A login that names no email can be saved
    /// under any name, so the row that is the current login says which it is.
    private func markedLogin(in saved: [ClaudeAccountsWire.ClaudeSavedAccountSummaryDTO]) -> String {
        guard namesNoEmail else { return terminal.machineLogin }
        return saved.first { $0.isCurrentLogin }?.name ?? ""
    }

    /// The same for `usage`, whose rows don't say which is the current login:
    /// the one named by the login's uuid, or else the one the saved accounts name.
    /// Behind a daemon only the first: the app answers for the saved accounts, and
    /// a marker is no reason to launch it.
    private func markedLogin(in accounts: ClaudeAccountsWire.ClaudeAccountsDTO) async -> String {
        guard namesNoEmail else { return terminal.machineLogin }
        let name = (try? await transport.machineLoginIdentity())?.displayName ?? ""
        let isShown = accounts.tokens.contains {
            $0.account == name && $0.credentialKind == ClaudeCredentialKind.oauth.rawValue
        }
        if isShown || program.appName != nil { return name }
        // Only a marker hangs on this, so a failure is not the command's.
        let reply = await transport.send(ClaudeAccountsWire.ClaudeAccountRequestDTO(operation: .saved))
        guard case .success(let response) = reply else { return "" }
        return markedLogin(in: response.saved ?? [])
    }

    /// An unpinned terminal on a Mac whose login names a uuid and no email.
    private var namesNoEmail: Bool {
        terminal.pinnedToken == nil && terminal.machineLogin.isEmpty && terminal.hasMachineLogin
    }

    private func which() async -> Int32 {
        if let owner = await pinnedOwner() {
            switch owner {
            case .account(let name): stdout.write("👈 this terminal: \(name)\n")
            case .unrecognized: stdout.write("👈 this terminal: a token no saved account recognizes\n")
            case .unknown: stdout.write("👈 this terminal: a token whose account is unknown\n")
            }
            return 0
        }
        var login = terminal.machineLogin
        if login.isEmpty {
            guard let identity = await machineLoginIdentity() else { return 1 }
            login = identity.displayName
        }
        stdout.write(login.isEmpty
            ? "Not logged in — no terminal token and no machine-wide login.\n"
            : "🔑 the machine-wide login: \(login)\n")
        return 0
    }

    /// `which` for a program to read. A name nobody could find is left out: the
    /// machine-wide login's is somebody else's.
    private func whichJSON() async -> Int32 {
        if let owner = await pinnedOwner() {
            var name: String?
            if case .account(let account) = owner { name = account }
            printJSONData(WhichAnswer(source: .terminal, name: name), to: stdout)
            return 0
        }
        var email = terminal.machineLogin
        if !terminal.hasMachineLogin {
            guard let identity = await machineLoginIdentity() else { return 1 }
            guard !identity.isEmpty else {
                printJSONData(WhichAnswer(source: .none), to: stdout)
                return 0
            }
            email = identity.email
        }
        guard let reply = await fetchSavedReply() else { return 1 }
        let record = reply.saved?.first { $0.isCurrentLogin }
        if record == nil, let reason = reply.message {
            // Nobody could check whether it is saved, so it isn't said that it is not.
            stderr.write("\(program.name): \(reason)\n")
            return 1
        }
        printJSONData(
            WhichAnswer(source: .machineLogin, name: email.isEmpty ? record?.name : email, saved: record != nil),
            to: stdout)
        return 0
    }

    /// Who is logged in on this Mac, asked before saying that nobody is: the
    /// terminal's answer is one quick look at a file claude rewrites whole. Nil
    /// after saying why it could not be read.
    private func machineLoginIdentity() async -> ClaudeLoginIdentity? {
        do {
            return try await transport.machineLoginIdentity()
        } catch {
            stderr.write("\(program.name): \(error.localizedDescription)\n")
            return nil
        }
    }

    // MARK: - Per-terminal accounts

    /// Prints the token for the shell wrapper to export. Without the wrapper
    /// there is nobody to export it, so it says how to load one instead of
    /// writing a secret to the screen.
    private func use(_ args: [String]) async -> Int32 {
        guard !terminal.stdoutIsTTY else {
            let loading = program.appName.map {
                "\($0)\nadds it to ~/.zshrc when it installs \(program.shellFunction), "
                    + "so a new terminal has it; to load it here, run"
            } ?? "To load it\nhere, run"
            stderr.write("""
                `\(program.invocation("use"))` sets this terminal's account through a shell function. \(loading)
                  eval "$(\(program.invocation("shell-init")))"
                then run `\(program.invocation("use"))` again.

                """)
            return 2
        }
        return await printToken(args, confirming: false)
    }

    private func clear() -> Int32 {
        stderr.write("""
            `\(program.invocation("clear"))` unpins this terminal through a shell function. Load it with
              eval "$(\(program.invocation("shell-init")))"
            or run: unset CLAUDE_CODE_OAUTH_TOKEN

            """)
        return 2
    }

    /// Asks first: `use` is a pin the user typed, but `token` puts a secret
    /// wherever stdout goes.
    private func token(_ args: [String]) async -> Int32 {
        await printToken(args, confirming: true)
    }

    /// Starts `claude` as a saved account. In order: is this allowed here, who
    /// is meant, may they be used with nobody watching, is the program
    /// Anthropic's, and only then the token.
    ///
    /// Without a terminal the name is still looked up among every account, and
    /// the mark is asked about the record that lookup chose: it never decides
    /// who is meant.
    private func launch(_ name: String, arguments: [String]) async -> Int32 {
        let unattended = program.offersUnattended && !terminal.hasControllingTerminal
        guard unattended || requireTerminal("run claude as a saved account") else { return 1 }
        var saved: [ClaudeAccountsWire.ClaudeSavedAccountSummaryDTO] = []
        let refs: [ClaudeCredentialRef]
        if unattended {
            guard let fetched = await fetchSaved() else { return 1 }
            saved = fetched
            refs = ClaudeAccountsPresentation.refs(from: saved)
        } else {
            guard let accounts = await fetchAccountStates() else { return 1 }
            refs = ClaudeAccountsPresentation.refs(from: accounts)
        }
        let ref: ClaudeCredentialRef
        switch ClaudeAccountsPresentation.resolve(name, among: refs) {
        case .success(let hit): ref = hit
        case .failure(let failure):
            // A name that matches some account is a name, badly aimed — say
            // which; one that matches none is most likely a mistyped command.
            guard refs.contains(where: { $0.account.localizedCaseInsensitiveContains(name) }) else {
                return usageError("unknown command or account \"\(name)\"")
            }
            return fail(failure)
        }
        if unattended, let refusal = unattendedRefusal(ref, in: saved) {
            stderr.write(refusal + "\n")
            return 1
        }
        guard let path = checkedProgram(), let token = await fetchToken(ref, requiresMark: unattended)
        else { return 1 }
        stderr.write("Running claude as \(ref.account) (\(ref.kindTitle)).\n")
        stderr.write(terminal.execClaude(path: path, token: token, account: ref.account, arguments: arguments) + "\n")
        return 1
    }

    /// Why `claude` may not start as `ref` with no terminal, or nil when it may.
    private func unattendedRefusal(
        _ ref: ClaudeCredentialRef, in saved: [ClaudeAccountsWire.ClaudeSavedAccountSummaryDTO]
    ) -> String? {
        let record = saved.first { $0.itemKey == ref.itemKey }
        if record?.isCurrentLogin == true { return program.machineLoginReason(ref.itemKey) }
        guard record?.unattended != true else { return nil }
        return "\(ref.account) is not marked for unattended use, so \(program.name) will not start claude as it "
            + "without a terminal. Run `\(program.invocation("mark \(ref.account)"))` in a terminal to allow it."
    }

    /// The `claude` to start, or nil after saying why there is none.
    private func checkedProgram() -> String? {
        switch programCheck.run() {
        case .passed(let path): return path
        case .refused(let path):
            stderr.write("\(program.name) will not start \(path): it is not a claude signed by Anthropic.\n")
        case .notFound:
            stderr.write("Couldn't start claude: there is no claude on PATH.\n")
        }
        return nil
    }

    /// `use` and `token`: a saved account's token on stdout. Only for a person
    /// at a terminal — the daemon trusts every caller, so without this any
    /// process running as the user could collect every saved account's token.
    private func printToken(_ args: [String], confirming: Bool) async -> Int32 {
        guard requireTerminal("hand out a saved account's token") else { return 1 }
        guard let filter = kindFlag(args) else { return 2 }
        guard let ref = await pick(positional(args), kind: filter.kind) else { return 1 }
        if confirming,
           !terminal.confirm(prompt: "Print the \(ref.kindTitle.lowercased()) token for \(ref.account)?") {
            stderr.write("Not printed.\n")
            return 1
        }
        guard let token = await fetchToken(ref) else { return 1 }
        stdout.write(token + "\n")
        return 0
    }

    private func requireTerminal(_ what: String) -> Bool {
        guard terminal.hasControllingTerminal else {
            stderr.write("\(program.name) will only \(what) for someone at a terminal, and this has none.\n")
            return false
        }
        return true
    }

    // MARK: - Writes

    private func save(_ args: [String]) async -> Int32 {
        guard let name = positional(args) else { return usageError("usage: \(program.invocation("save <name>"))") }
        let token = terminal.stdinIsTTY
            ? terminal.readSecret(prompt: "Paste the `claude setup-token` token for \(name): ")
            : terminal.readStdin()
        guard let token, !token.isEmpty else {
            stderr.write("No token given.\n")
            return 1
        }
        return await write(
            ClaudeAccountsWire.ClaudeAccountRequestDTO(operation: .saveToken, account: name, token: token))
    }

    /// Marks an account for unattended use, or unmarks it. Nothing is read
    /// until a terminal is seen, so a refused call takes no lock and moves no
    /// keychain item.
    private func setUnattended(_ marked: Bool, _ args: [String]) async -> Int32 {
        guard args.count == 1, let typed = args.first, !typed.hasPrefix("-") else {
            return usageError("usage: \(program.invocation(marked ? "mark <name>" : "unmark <name>"))")
        }
        guard requireTerminal("change which accounts run unattended") else { return 1 }
        guard let saved = await fetchSaved() else { return 1 }
        switch ClaudeAccountsPresentation.resolve(typed, among: ClaudeAccountsPresentation.refs(from: saved)) {
        case .success(let ref): return report(await transport.setUnattended(marked, account: ref.account))
        case .failure(let failure): return fail(failure)
        }
    }

    /// Where the program offers unattended use, an unmarked login takes
    /// `--any`. That is a default and not a barrier: anyone may pass it.
    private func switchLogin(_ args: [String]) async -> Int32 {
        guard let name = positional(args) else {
            let flag = program.offersUnattended ? " [--any]" : ""
            return usageError("usage: \(program.invocation("switch <name>\(flag)"))")
        }
        let requiresMark = program.offersUnattended && !args.contains("--any")
        guard let saved = await fetchSaved() else { return 1 }
        // Only logins can be switched to, so only logins are candidates: a
        // setup-token account sharing the typed fragment isn't an ambiguity.
        let logins = ClaudeAccountsPresentation.refs(from: saved)
            .filter { $0.credentialKind == ClaudeCredentialKind.oauth.rawValue }
        switch ClaudeAccountsPresentation.resolve(name, among: logins, kind: .oauth) {
        case .success(let ref):
            let record = saved.first { $0.itemKey == ref.itemKey }
            // Switching to the login already in use changes nothing, so it
            // needs no mark.
            if requiresMark, record?.unattended != true, record?.isCurrentLogin != true {
                stderr.write("""
                    \(ref.account) is not marked for unattended use. Pass --any to switch to it anyway, \
                    or run `\(program.invocation("mark \(ref.account)"))` in a terminal to mark it.

                    """)
                return 1
            }
            return await write(ClaudeAccountsWire.ClaudeAccountRequestDTO(
                operation: .switchLogin, account: ref.account, requiresMark: requiresMark ? true : nil))
        case .failure(let failure): return fail(failure)
        }
    }

    private func forget(_ args: [String]) async -> Int32 {
        guard let name = positional(args) else {
            return usageError("usage: \(program.invocation("forget <name> [--login|--token]"))")
        }
        guard let filter = kindFlag(args) else { return 2 }
        guard let saved = await fetchSaved() else { return 1 }
        switch ClaudeAccountsPresentation.resolve(name, among: ClaudeAccountsPresentation.refs(from: saved)) {
        case .success(let ref):
            // Forgetting deletes the keychain item, so a name found by a
            // fragment is shown and confirmed rather than taken on trust.
            if ref.account != name,
               !terminal.confirm(prompt: "Forget \(ref.account)? It can't be undone.") {
                stderr.write("Nothing forgotten — give the full name to forget without asking.\n")
                return 1
            }
            // The app refuses an ambiguous forget; the kind is passed only when
            // the user named one, so "which one?" is its question, not a guess.
            return await write(ClaudeAccountsWire.ClaudeAccountRequestDTO(
                operation: .forget, account: ref.account, credentialKind: filter.kind?.rawValue))
        case .failure(let failure):
            return fail(failure)
        }
    }

    private func write(_ request: ClaudeAccountsWire.ClaudeAccountRequestDTO) async -> Int32 {
        report(await transport.send(request))
    }

    private func report(
        _ reply: Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError>
    ) -> Int32 {
        switch reply {
        case .success(let response):
            stdout.write((response.message ?? "Done.") + "\n")
            return 0
        case .failure(let failure):
            return fail(failure)
        }
    }

    // MARK: - doctor

    private func doctor() async -> Int32 {
        var healthy = true
        func line(_ passed: Bool, _ text: String) {
            stdout.write("\(passed ? "✓" : "✗") \(text)\n")
            if !passed { healthy = false }
        }
        switch await transport.accountStates() {
        case .success(let response):
            let count = response.accounts?.tokens.count ?? 0
            let credentials = "\(count) saved credential\(count == 1 ? "" : "s")"
            if let app = program.appName {
                line(true, "daemon answers")
                let trust = response.callerTrust ?? "unknown"
                line(trust != "rejected", "the daemon trusts this \(program.shellFunction) (\(trust))")
                line(response.custodianConnected == true,
                     response.custodianConnected == true
                        ? "the \(app) app is connected to switch, save and forget"
                        : "the \(app) app isn't connected — switch, save and forget will launch it")
                line(count > 0, "\(credentials) held by the daemon")
            } else {
                // In-process: no daemon to trust this caller and no app to
                // connect, so the only question is whether the accounts read.
                line(true, "the saved accounts answer")
                line(count > 0, credentials)
            }
        case .failure(let failure):
            line(false, failure.message)
        }
        line(terminal.hasShellWrapper,
             terminal.hasShellWrapper
                ? "shell-init is loaded — `use` and `clear` work here"
                : "shell-init isn't loaded — open a new terminal, or run "
                    + "eval \"$(\(program.invocation("shell-init")))\"")
        let pinnedTo = switch await pinnedOwner() {
        case nil: "not pinned"
        case .account(let name): name
        case .unrecognized: "an unrecognized token"
        case .unknown: "a token whose account is unknown"
        }
        stdout.write("  this terminal: \(pinnedTo)\n")
        stdout.write("  machine-wide login: \(await machineLoginText())\n")
        return healthy ? 0 : 1
    }

    /// The machine-wide login for `doctor`, looked at again before it says there
    /// is none, as `which` does.
    private func machineLoginText() async -> String {
        guard terminal.machineLogin.isEmpty else { return terminal.machineLogin }
        do {
            let name = try await transport.machineLoginIdentity().displayName
            return name.isEmpty ? "none" : name
        } catch {
            return "unknown. \(error.localizedDescription)"
        }
    }

    // MARK: - Fetching

    /// The saved accounts with their quota measured. Only `usage` asks for this:
    /// the in-process transport sends a real probe for each.
    private func fetchUsage(account: String?, remeasure: Bool) async -> ClaudeAccountsWire.ClaudeAccountsDTO? {
        accounts(in: await transport.send(ClaudeAccountsWire.ClaudeAccountRequestDTO(
            operation: .usage, account: account, remeasure: remeasure ? true : nil)))
    }

    /// The saved accounts and their token states, measuring nothing.
    private func fetchAccountStates() async -> ClaudeAccountsWire.ClaudeAccountsDTO? {
        accounts(in: await transport.accountStates())
    }

    /// The accounts a reply carries, or nil after saying why there are none.
    private func accounts(
        in reply: Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError>
    ) -> ClaudeAccountsWire.ClaudeAccountsDTO? {
        switch reply {
        case .success(let response):
            guard let accounts = response.accounts else {
                stderr.write("\(program.answerer) sent no accounts.\n")
                return nil
            }
            return accounts
        case .failure(let failure):
            _ = fail(failure)
            return nil
        }
    }

    private func fetchSaved() async -> [ClaudeAccountsWire.ClaudeSavedAccountSummaryDTO]? {
        await fetchSavedReply().map { $0.saved ?? [] }
    }

    /// The saved accounts, with the `message` that says why the current login
    /// among them could not be read.
    private func fetchSavedReply() async -> ClaudeAccountsWire.ClaudeAccountResponseDTO? {
        switch await transport.send(ClaudeAccountsWire.ClaudeAccountRequestDTO(operation: .saved)) {
        case .success(let response): return response
        case .failure(let failure):
            _ = fail(failure)
            return nil
        }
    }

    /// `requiresMark` has the answerer look at the mark again, in the read the
    /// token comes from, so an unmark since the command looked still counts.
    private func fetchToken(_ ref: ClaudeCredentialRef, requiresMark: Bool = false) async -> String? {
        let request = ClaudeAccountsWire.ClaudeAccountRequestDTO(
            operation: .token, account: ref.account, credentialKind: ref.credentialKind, itemKey: ref.itemKey,
            minimumLifetime: ClaudeCommand.terminalTokenLifetime, requiresMark: requiresMark ? true : nil)
        switch await transport.send(request) {
        case .success(let response):
            guard let token = response.token, !token.isEmpty else {
                stderr.write("\(program.answerer) sent no token for \(ref.account).\n")
                return nil
            }
            // What the user has to know about the login behind it. The token is good.
            if let notice = response.message, !notice.isEmpty { stderr.write(notice + "\n") }
            return token
        case .failure(let failure):
            _ = fail(failure)
            return nil
        }
    }

    /// The named credential, or — with no name — one picked from a numbered
    /// list typed at the terminal.
    private func pick(_ typed: String?, kind: ClaudeCredentialKind?) async -> ClaudeCredentialRef? {
        guard let accounts = await fetchAccountStates() else { return nil }
        let refs = ClaudeAccountsPresentation.refs(from: accounts)
        if let typed {
            switch ClaudeAccountsPresentation.resolve(typed, among: refs, kind: kind) {
            case .success(let ref): return ref
            case .failure(let failure):
                _ = fail(failure)
                return nil
            }
        }
        let choices = refs.filter { kind == nil || $0.credentialKind == kind?.rawValue }
        guard !choices.isEmpty else {
            stderr.write("No saved accounts to choose from.\n")
            return nil
        }
        for (index, ref) in choices.enumerated() {
            stderr.write("  \(index + 1)) \(ref.account) (\(ref.kindTitle))\n")
        }
        guard let answer = terminal.readLine(prompt: "Account [1-\(choices.count)]: "),
              let number = Int(answer), choices.indices.contains(number - 1) else {
            stderr.write("No account chosen.\n")
            return nil
        }
        return choices[number - 1]
    }

    // MARK: - Helpers

    /// Whose account this terminal's pinned token is; nil when it is not
    /// pinned. The terminal's fingerprints file answers first, then the store
    /// the transport reaches, then what a start left in the environment. A
    /// miss is `.unrecognized` only when the file or the store actually
    /// looked: with no file and a transport that cannot see the saved tokens,
    /// nobody checked, and the account is `.unknown`.
    private func pinnedOwner() async -> ClaudeTokenOwner? {
        guard let token = terminal.pinnedToken else { return nil }
        let named = terminal.accountName(forToken: token)
        if !named.isEmpty { return .account(named) }
        let fromStore = await transport.owner(ofToken: token)
        if case .account = fromStore { return fromStore }
        if let started = terminal.startedAs?.accountName(forToken: token) { return .account(started) }
        if fromStore == .unknown, program.accountFingerprintsPath != nil { return .unrecognized }
        return fromStore
    }

    /// The pinned token's account name, or "" when it is not pinned or not named.
    private func terminalAccount() async -> String {
        if case .account(let name) = await pinnedOwner() { return name }
        return ""
    }

    /// The first argument that isn't a flag.
    private func positional(_ args: [String]) -> String? {
        args.first { !$0.hasPrefix("-") }
    }

    /// The kind `--login`/`--token` named, `kind: nil` when neither; nil (after
    /// saying why) when both.
    private struct KindFilter { let kind: ClaudeCredentialKind? }

    private func kindFlag(_ args: [String]) -> KindFilter? {
        switch (args.contains("--login"), args.contains("--token")) {
        case (true, true):
            stderr.write("Pick one of --login and --token.\n")
            return nil
        case (true, false): return KindFilter(kind: .oauth)
        case (false, true): return KindFilter(kind: .longLived)
        case (false, false): return KindFilter(kind: nil)
        }
    }

    private func fail(_ failure: ClaudeAccountsTransportError) -> Int32 {
        stderr.write(failure.message + "\n")
        return 1
    }

    private func usageError(_ text: String) -> Int32 {
        stderr.write(text + "\n\n" + ClaudeCommand.helpText(for: program))
        return 2
    }
}

/// What `which --json` prints. A key with no value is left out.
private struct WhichAnswer: Encodable {
    enum Source: String, Encodable {
        case terminal
        case machineLogin = "machine-login"
        case none
    }

    let source: Source
    var name: String?
    /// Only for the machine-wide login: whether it has a saved record.
    var saved: Bool?
}
