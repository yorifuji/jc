import Foundation

enum ConfigurationExport {
  static func filename(for date: Date = .now, timeZone: TimeZone = .current) -> String {
    let format = Date.VerbatimFormatStyle(
      format: "\(year: .defaultDigits)\(month: .twoDigits)\(day: .twoDigits)",
      locale: Locale(identifier: "en_US_POSIX"), timeZone: timeZone,
      calendar: Calendar(identifier: .gregorian))
    return "junction-config-\(date.formatted(format)).json"
  }
}
