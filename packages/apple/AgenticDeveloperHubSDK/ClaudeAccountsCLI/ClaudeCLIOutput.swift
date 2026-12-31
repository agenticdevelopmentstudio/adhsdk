import Foundation

/// `text` cut to `width` (an ellipsis marks a cut) and padded with spaces.
func padRight(_ text: String, _ width: Int) -> String {
    let truncated = text.count > width ? String(text.prefix(width - 1)) + "…" : text
    return truncated.padding(toLength: width, withPad: " ", startingAt: 0)
}

/// `value` without its fraction. One outside `Int`'s range gives the largest or
/// smallest `Int`, and one that is not a number gives 0.
///
/// What the command draws comes from response headers, a daemon's reply and
/// saved records, and `Int(_:)` stops the process on a value it can't hold: one
/// absurd reading would cost every other account its row.
func wholeNumber(_ value: Double) -> Int {
    Int(exactly: value.rounded(.towardZero)) ?? (value > 0 ? .max : value < 0 ? .min : 0)
}

/// `45s`, `12m 3s`, `2h 10m`.
func formatDuration(_ seconds: Double) -> String {
    let total = wholeNumber(seconds)
    if total < 60 { return "\(total)s" }
    if total < 3600 { return "\(total/60)m \(total%60)s" }
    return "\(total/3600)h \((total%3600)/60)m"
}

/// Whether `--json` was asked for, anywhere among the arguments.
func wantsJSON(_ args: [String]) -> Bool {
    args.contains("--json")
}

/// `value` as pretty, sorted, snake_case JSON, or `{}` when it won't encode.
func printJSONData<T: Encodable>(_ value: T, to output: ClaudeOutput) {
    let encoder = JSONEncoder()
    // Paths are much of what a CLI prints; `\/` is legal JSON but unreadable.
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    encoder.dateEncodingStrategy = .iso8601
    encoder.keyEncodingStrategy = .convertToSnakeCase
    guard let data = try? encoder.encode(value),
          let text = String(data: data, encoding: .utf8) else {
        output.write("{}\n")
        return
    }
    output.write("\(text)\n")
}
