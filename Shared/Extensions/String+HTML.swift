import Foundation

extension String {
  /// The lines of text in a value that may contain HTML, without tags, entities or blank lines.
  var plainTextLines: [String] {
    var text = self
    // Some sites escape their text twice.
    for _ in 0..<2 where text.contains("&") { text = text.decodingHTMLEntities() }
    return
      text
      .replacing(#/(?i)<(?:br|/p|/li|/div|/h\d)\b[^>]*>/#, with: "\n")
      .replacing(#/</?[a-zA-Z][^>]*>/#, with: "")
      .split(whereSeparator: \.isNewline)
      .map { line in
        line.split { $0.isWhitespace && $0 != "\u{A0}" && $0 != "\u{202F}" }.joined(separator: " ")
          .trimmingCharacters(in: .whitespacesAndNewlines)
      }
      .filter { !$0.isEmpty }
  }

  /// The same on a single line, or nil when nothing is left.
  var plainText: String? {
    let text = plainTextLines.joined(separator: " ")
    return text.isEmpty ? nil : text
  }

  private func decodingHTMLEntities() -> String {
    replacing(#/&(?:#(\d{1,7})|#[xX]([0-9a-fA-F]{1,6})|([a-zA-Z][a-zA-Z0-9]*));/#) { match in
      let (entity, decimal, hex, name) = match.output
      let code =
        decimal.flatMap { UInt32($0) } ?? hex.flatMap { UInt32($0, radix: 16) }
        ?? name.flatMap { Self.entities[String($0)] }
      return code.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? String(entity)
    }
  }

  private static let entities: [String: UInt32] = {
    var entities: [String: UInt32] = [
      "amp": 38, "lt": 60, "gt": 62, "quot": 34, "apos": 39, "OElig": 338, "oelig": 339,
      "ndash": 0x2013, "mdash": 0x2014, "lsquo": 0x2018, "rsquo": 0x2019, "sbquo": 0x201A,
      "ldquo": 0x201C, "rdquo": 0x201D, "bull": 0x2022, "hellip": 0x2026, "prime": 0x2032,
      "Prime": 0x2033, "frasl": 0x2044, "euro": 0x20AC, "trade": 0x2122, "thinsp": 0x2009,
      "ensp": 0x2002, "emsp": 0x2003, "frac13": 0x2153, "frac23": 0x2154, "frac18": 0x215B,
      "frac38": 0x215C, "frac58": 0x215D, "frac78": 0x215E,
    ]
    // Latin-1, in order from U+00A0.
    let latin1 = """
      nbsp iexcl cent pound curren yen brvbar sect uml copy ordf laquo not shy reg macr deg plusmn \
      sup2 sup3 acute micro para middot cedil sup1 ordm raquo frac14 frac12 frac34 iquest Agrave \
      Aacute Acirc Atilde Auml Aring AElig Ccedil Egrave Eacute Ecirc Euml Igrave Iacute Icirc \
      Iuml ETH Ntilde Ograve Oacute Ocirc Otilde Ouml times Oslash Ugrave Uacute Ucirc Uuml Yacute \
      THORN szlig agrave aacute acirc atilde auml aring aelig ccedil egrave eacute ecirc euml \
      igrave iacute icirc iuml eth ntilde ograve oacute ocirc otilde ouml divide oslash ugrave \
      uacute ucirc uuml yacute thorn yuml
      """
    for (index, name) in latin1.split(separator: " ").enumerated() {
      entities[String(name)] = 160 + UInt32(index)
    }
    return entities
  }()
}
