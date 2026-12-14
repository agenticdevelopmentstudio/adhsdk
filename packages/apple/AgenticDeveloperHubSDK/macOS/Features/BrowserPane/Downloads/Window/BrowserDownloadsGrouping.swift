//
//  BrowserDownloadsGrouping.swift
//  AgenticDeveloperHubSDK
//

import Foundation
import AgenticDeveloperHubSDKDatabase

/// One date heading of the Downloads window and the entries under it.
public struct BrowserDownloadsSection: Equatable, Sendable {
    /// `Today`, `Yesterday`, or the full date (`December 7, 2026`).
    public let title: String
    /// The day the heading names, at its start in the calendar used.
    public let day: Date
    /// Newest first.
    public let entries: [BrowserDownloadEntry]
}

/// How the Downloads window groups its entries: under one heading per local
/// calendar day they started on, newest day first and newest entry first
/// within a day, the day titled `Today`, `Yesterday` or its full date.
///
/// A pure function of the entries, the clock and the calendar, so the rule is
/// a unit test (`separation-of-concerns`); the window only draws the result.
public enum BrowserDownloadsGrouping {

    /// The sections for `entries`, in display order. A day with no entries
    /// has no heading; no entries means no sections.
    public static func sections(
        for entries: [BrowserDownloadEntry],
        now: Date = Date(),
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> [BrowserDownloadsSection] {
        let byDay = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.startedAt) }
        return byDay.keys.sorted(by: >).map { day in
            let sorted = byDay[day, default: []].sorted { lhs, rhs in
                lhs.startedAt != rhs.startedAt ? lhs.startedAt > rhs.startedAt : lhs.id.uuidString > rhs.id.uuidString
            }
            return BrowserDownloadsSection(
                title: title(for: day, now: now, calendar: calendar, locale: locale), day: day, entries: sorted)
        }
    }

    /// `Today`, `Yesterday`, or the day's full date in `locale`'s long style
    /// (`December 7, 2026` in English).
    public static func title(for day: Date, now: Date, calendar: Calendar, locale: Locale) -> String {
        let today = calendar.startOfDay(for: now)
        let start = calendar.startOfDay(for: day)
        if start == today { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), start == yesterday {
            return "Yesterday"
        }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = locale
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        return formatter.string(from: start)
    }
}
