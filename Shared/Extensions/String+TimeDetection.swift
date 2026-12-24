//
//  String+TimeDetection.swift
//  Recipes
//
//  Created by Eliott on 20-12-2025.
//

import Foundation

struct DetectedTime {
  let range: Range<String.Index>
  let totalSeconds: Int
  /// The end of a range such as "5-7 minutes", otherwise the same as `totalSeconds`.
  let longestSeconds: Int

  var hours: Int { totalSeconds / 3600 }
  var minutes: Int { totalSeconds % 3600 / 60 }
  var seconds: Int { totalSeconds % 60 }
}

extension String {
  /// Finds durations to offer as timers, in English and French: "5 minutes", "1 h 30",
  /// "one hour and 10 minutes". For a range such as "5-7 minutes", it is the shortest one.
  func detectTimes() -> [DetectedTime] {
    TimePattern.duration.matches(in: self, range: NSRange(startIndex..., in: self))
      .compactMap { match in
        func text(_ group: String) -> String? {
          Range(match.range(withName: group), in: self).map { String(self[$0]) }
        }
        func value(_ group: String) -> Double? { text(group).flatMap(TimePattern.value) }

        let seconds: Double
        var longest: Double?
        if let hours = value("hours") {
          seconds =
            (hours + (text("andHalf") == nil ? 0 : 0.5)) * 3600 + (value("extraMinutes") ?? value("bareMinutes") ?? 0) * 60
          longest = value("hoursEnd").map { $0 * 3600 }
        } else if let minutes = value("minutes") {
          seconds =
            (minutes + (text("andHalfMinute") == nil ? 0 : 0.5)) * 60 + (value("extraSeconds") ?? 0)
          longest = value("minutesEnd").map { $0 * 60 }
        } else if let onlySeconds = value("seconds") {
          seconds = onlySeconds
          longest = value("secondsEnd")
        } else {
          seconds = 30 * 60  // "half an hour"
        }

        // The timer picker stops just before 24 hours.
        guard let range = Range(match.range, in: self), seconds >= 1, seconds < 24 * 3600 else {
          return nil
        }
        return DetectedTime(
          range: range, totalSeconds: Int(seconds.rounded()),
          longestSeconds: Int(Swift.max(seconds, longest ?? 0).rounded()))
      }
  }
}

private enum TimePattern {
  private static let ones: [String: Double] = [
    "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8,
    "nine": 9,
    "an": 1, "une": 1, "deux": 2, "trois": 3, "quatre": 4, "cinq": 5, "sept": 7, "huit": 8,
    "neuf": 9,
  ]
  private static let teens: [String: Double] = [
    "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15,
    "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19,
    "dix": 10, "onze": 11, "douze": 12, "treize": 13, "quatorze": 14, "quinze": 15, "seize": 16,
  ]
  private static let tens: [String: Double] = [
    "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70,
    "eighty": 80, "ninety": 90,
    "vingt": 20, "trente": 30, "quarante": 40, "cinquante": 50, "soixante": 60,
  ]

  static func value(_ text: String) -> Double? {
    if let number = Quantity.value(of: text) { return number }
    let words = text.lowercased().split { $0 == "-" || $0.isWhitespace }.map(String.init)
    let values = words.compactMap { ones[$0] ?? teens[$0] ?? tens[$0] }
    return values.count == words.count && !values.isEmpty ? values.reduce(0, +) : nil
  }

  static let duration: NSRegularExpression = {
    func anyOf(_ words: [String: Double]) -> String {
      "(?:" + words.keys.sorted { $0.count > $1.count }.joined(separator: "|") + ")"
    }
    let number =
      #"(?:\#(Quantity.pattern)|(?:\#(anyOf(tens))(?:[-\s]\#(anyOf(ones)))?"#
      + #"|\#(anyOf(teens))|\#(anyOf(ones)))(?!\p{L}))"#
    func rest(_ end: String? = nil) -> String {
      let last = end.map { "(?<\($0)>\(number))" } ?? number
      return #"(?:\s*(?:[-–—]|\b(?:to|or|à|ou)\b)\s*\#(last))?[\s-]*(?:(?:more|additional|extra|autres)\s+)?"#
    }
    let and = #"\s*(?:,|\band\b|\bet\b)?\s*"#
    let hourUnit = #"(?:hours?|heures?|hrs?|h)(?!\p{L})"#
    let minuteUnit = #"(?:minutes?|mins?|mn)(?!\p{L})"#
    let secondUnit = #"(?:seconds?|secondes?|secs?)(?!\p{L})"#

    // "1 h 30" has no minutes unit.
    let bareMinutes = #"(?<=h)\s?(?<bareMinutes>[0-5]\d)(?!\d|\s?(?:g|kg|ml|cl|°|%))"#
    let hours =
      #"(?<hours>\#(number))\#(rest("hoursEnd"))\#(hourUnit)"#
      + #"(?:(?<andHalf>\s+(?:and\s+a\s+half|et\s+demie?)\b)"#
      + #"|\#(and)(?<extraMinutes>\#(number))\#(rest())\#(minuteUnit)|\#(bareMinutes))?"#
    let minutes =
      #"(?<minutes>\#(number))\#(rest("minutesEnd"))\#(minuteUnit)"#
      + #"(?:(?<andHalfMinute>\s+(?:and\s+a\s+half|et\s+demie?)\b)"#
      + #"|\#(and)(?<extraSeconds>\#(number))\#(rest())\#(secondUnit))?"#
    let seconds = #"(?<seconds>\#(number))\#(rest("secondsEnd"))\#(secondUnit)"#
    let half = #"(?:half\s+an\s+hour|(?:une\s+)?demi[-\s]heure)\b"#

    return try! NSRegularExpression(
      pattern: #"(?<![\p{L}\p{N}]|\d[.,/])(?:\#(half)|\#(hours)|\#(minutes)|\#(seconds))"#,
      options: .caseInsensitive)
  }()
}
