import Foundation
import RegexBuilder

// MARK: - Overview
//
// Turns the placeholders ``MathRegionScanner`` inserted into the raw markdown
// back into ``MathAttachment``s. Runs over the *parsed* AttributedString after
// ``PatternProcessor`` has done its work: every run is scanned for a
// placeholder, and each match is replaced by the object-replacement character
// carrying the attachment — the same shape ``SyntaxExtension.math`` produces
// for the post-parse `$…$` patterns.
//
// Because the placeholder replaces the whole `$…$` / `$$…$$` region in the
// raw source, the LaTeX inside it never passes through Foundation's
// backslash-escape handling, and the attachment carries the source bytes
// verbatim.

enum MathPlaceholderExpander {
  /// `placeholderStart` + decimal index + `placeholderEnd`.
  private nonisolated(unsafe) static let placeholderRegex = Regex {
    MathRegionScanner.placeholderStart
    Capture(OneOrMore(.digit))
    MathRegionScanner.placeholderEnd
  }

  static func expand(_ input: AttributedString, regions: [MathRegion]) -> AttributedString {
    var output = AttributedString()

    for run in input.runs {
      let runString = input[run.range]
      let text = String(runString.characters[...])

      // Fast path: no placeholder delimiters in this run at all.
      guard text.unicodeScalars.contains(where: { $0.value == 0x10FFFD || $0.value == 0x10FFFE })
      else {
        output.append(runString)
        continue
      }

      var cursor = text.startIndex
      for match in text.matches(of: placeholderRegex) {
        if cursor < match.range.lowerBound {
          let plain = String(text[cursor..<match.range.lowerBound])
          output.append(AttributedString(plain, attributes: run.attributes))
        }

        if let index = Int(match.output.1), regions.indices.contains(index) {
          let region = regions[index]
          let attachment = MathAttachment(
            latex: region.latex,
            style: region.isBlock ? .block : .inline
          )
          output.append(
            AttributedString("\u{FFFC}", attributes: run.attributes.attachment(.init(attachment)))
          )
        }
        // An out-of-range index can only come from foreign content; drop it.

        cursor = match.range.upperBound
      }

      if cursor < text.endIndex {
        let plain = String(text[cursor...])
        output.append(AttributedString(plain, attributes: run.attributes))
      }
    }

    return output
  }
}
