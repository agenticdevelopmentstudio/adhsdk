import AgenticDeveloperHubSDKClaudeAccounts

/// The shell function behind `use` and `clear`.
///
/// A child process cannot change its parent shell's environment, so pinning a
/// terminal to an account has to happen in the shell itself: the function asks
/// the real binary for the token (on stdout, which only it captures — the
/// picker and every message go to stderr) and exports it. Everything else goes
/// straight through to the binary. Loaded with
/// `eval "$(<program> shell-init)"`; runs in zsh and bash.
///
/// - The program's `shellInitVariable=1` rides on each call the function makes,
///   never exported: a script or a nested shell that inherits this shell's
///   environment but not its functions must not tell `doctor` the function is
///   there.
/// - `use` unsets what Claude Code prefers to `CLAUDE_CODE_OAUTH_TOKEN`, or
///   what turns that token off
///   (``ClaudeCredentialPrecedence/outranking``): with one of them left, the
///   terminal would be pinned in name only.
/// - `clear` exports the program's `clearedVariable` as this shell's pid, and
///   the binary stops looking for an inherited token there: this shell and its
///   ancestors were started with the token that was just cleared, and still
///   show it.
public enum ClaudeShellInit {

    /// The function for `program`, named for its binary.
    public static func script(for program: ClaudeCommandProgram) -> String {
        let binary = program.shellFunction
        let marker = program.shellInitVariable
        let cleared = program.clearedVariable
        let local = "__" + binary.replacingOccurrences(of: "-", with: "_") + "_token"
        let outranking = ClaudeCredentialPrecedence.outranking.joined(separator: " ")
        let words = program.commandWords.joined(separator: " ")
        let command = words.isEmpty ? binary : "\(binary) \(words)"
        func test(_ subcommand: String) -> String {
            (program.commandWords + [subcommand]).enumerated()
                .map { "[ \"$\($0.offset + 1)\" = \($0.element) ]" }
                .joined(separator: " && ")
        }
        return """
            \(binary)() {
              if \(test("use")); then
                shift \(program.commandWords.count + 1)
                local \(local)
                \(local)="$(\(marker)=1 command \(command) use "$@")" || return $?
                [ -n "$\(local)" ] || return 1
                export CLAUDE_CODE_OAUTH_TOKEN="$\(local)"
                unset \(local) \(cleared) \(outranking)
                \(marker)=1 command \(command) which
              elif \(test("clear")); then
                unset CLAUDE_CODE_OAUTH_TOKEN
                export \(cleared)=$$
                \(marker)=1 command \(command) which
              else
                \(marker)=1 command \(binary) "$@"
              fi
            }

            """
    }
}
