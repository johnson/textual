import Foundation

// MARK: - Overview
//
// Math regions (`$…$` inline and `$$…$$` block) are extracted from the **raw**
// markdown source and swapped for placeholders before Foundation parses the
// text, then turned back into ``MathAttachment``s after parsing.
//
// Why the raw pass is needed: ``PatternProcessor`` tokenizes run text *after*
// markdown parsing, but by then CommonMark's backslash-escape handling has
// already consumed a backslash in front of every ASCII punctuation character.
// LaTeX spacing commands written as `\` + punctuation lose their backslash
// before the math extension ever sees them:
//
//   $-\,\mathbf{v}$   →  run text `$-,\mathbf{v}$`  →  renders "−,"
//   $x\;y\:z\!w$      →  run text `$x;y:z!w$`
//   \\ (matrix rows)  →  \  (single backslash — rows collapse)
//
// Capturing each region from the raw source keeps the LaTeX byte-for-byte
// intact. `\ ` (backslash space), `\quad`, `\thinspace`, `\left`, `\text` …
// survive escape handling (space/letters are not punctuation) and were never
// broken; this fix brings the punctuation forms up to the same standard.
//
// What is skipped:
// - Fenced code blocks (``` / ~~~, including ```math blocks). ```` ```math ````
//   content renders through `StructuredText.MathCodeBlock` from the code block
//   itself — code blocks are never escape-processed, so they were never
//   broken — and `$`/`$$` inside any code fence must not become a region.
// - Inline code spans (`` `…` ``), for the same reason: the parsed run is
//   preformatted and ``PatternProcessor`` already skips it.
//
// Known divergence (accepted): an *indented* code block (4-space indent) is
// not tracked here, so `$…$` inside one becomes a math region. Rare in
// practice (notes are math-heavy, indented code with dollars is not), and the
// pre-fix pipeline had its own divergences in the other direction (every
// `$…$` in the document was escape-mangled).

/// One `$…$` / `$$…$$` region found in the raw markdown source.
struct MathRegion {
  /// Range of the whole region in the raw input, delimiters included.
  let range: Range<String.Index>
  /// The LaTeX between the delimiters, exactly as written in the source.
  let latex: String
  /// `true` for `$$…$$` (block style), `false` for `$…$` (inline).
  let isBlock: Bool
}

/// Scans raw markdown for math regions and rewrites them into placeholders.
enum MathRegionScanner {
  /// Delimiters around a placeholder index. Unassigned code points, so they
  /// survive markdown parsing as plain text and cannot collide with document
  /// content.
  static let placeholderStart: Character = "\u{10FFFD}"
  static let placeholderEnd: Character = "\u{10FFFE}"

  /// The placeholder that stands in for `regions[index]`.
  static func placeholder(for index: Int) -> String {
    "\(placeholderStart)\(index)\(placeholderEnd)"
  }

  /// Replaces every region with its placeholder (right-to-left, so earlier
  /// ranges stay valid).
  static func protecting(_ input: String, regions: [MathRegion]) -> String {
    var result = input
    for index in regions.indices.reversed() {
      result.replaceSubrange(regions[index].range, with: placeholder(for: index))
    }
    return result
  }

  /// Finds all math regions in `input`, in order of appearance.
  ///
  /// Semantics mirror the post-parse patterns they replace:
  /// - `$$…$$` is non-greedy and may span lines.
  /// - `$…$` closes at the first unescaped `$` on the same line; `\$` inside
  ///   the content is kept (it does not close the region).
  /// - A region needs at least one character of content; a lone `$` or an
  ///   unclosed region stays literal text.
  static func regions(in input: String) -> [MathRegion] {
    var regions: [MathRegion] = []
    var idx = input.startIndex
    let end = input.endIndex
    var atLineStart = true

    while idx < end {
      let ch = input[idx]

      // Fenced code block at a line start (optionally behind blockquote
      // markers): skip the whole fence — its content is never a math region.
      if atLineStart, let afterFence = Self.skipFencedBlock(from: idx, in: input) {
        idx = afterFence
        atLineStart = true
        continue
      }

      switch ch {
      case "\\":
        // `\$` is a literal dollar: not a delimiter, does not close a region.
        let next = input.index(after: idx)
        if next < end, input[next] == "$" {
          idx = input.index(after: next)
          atLineStart = false
          continue
        }

      case "`":
        // Inline code span: skip to the matching closing run.
        if let afterSpan = Self.skipCodeSpan(from: idx, in: input) {
          idx = afterSpan
          atLineStart = false
          continue
        }

      case "$":
        let next = input.index(after: idx)
        if next < end, input[next] == "$" {
          let afterDollars = input.index(after: next)
          if let region = Self.blockRegion(
            at: idx, contentStart: afterDollars, in: input
          ) {
            regions.append(region)
            idx = region.range.upperBound
            atLineStart = false
            continue
          }
        }
        if let region = Self.inlineRegion(at: idx, contentStart: next, in: input) {
          regions.append(region)
          idx = region.range.upperBound
          atLineStart = false
          continue
        }
      // No closing delimiter: literal dollar, move on.

      default:
        break
      }

      atLineStart = ch == "\n"
      idx = input.index(after: idx)
    }

    return regions
  }

  // MARK: - Region matching

  /// `$$…$$` starting at `open`. Non-greedy, may span lines, content must be
  /// non-empty (matching the `(.+?)` the post-parse pattern used).
  private static func blockRegion(
    at open: String.Index,
    contentStart: String.Index,
    in input: String
  ) -> MathRegion? {
    var idx = contentStart
    let end = input.endIndex
    while idx < end {
      if input[idx] == "$" {
        let after = input.index(after: idx)
        if after < end, input[after] == "$" {
          let latex = String(input[contentStart..<idx])
          guard !latex.isEmpty else { return nil }
          return MathRegion(
            range: open..<input.index(after: after), latex: latex, isBlock: true)
        }
      }
      idx = input.index(after: idx)
    }
    return nil
  }

  /// `$…$` starting at `open`. Closes at the first unescaped `$` on the same
  /// line; `\$` inside the content is allowed and kept.
  private static func inlineRegion(
    at open: String.Index,
    contentStart: String.Index,
    in input: String
  ) -> MathRegion? {
    var idx = contentStart
    let end = input.endIndex
    var hasContent = false
    while idx < end {
      let ch = input[idx]
      if ch == "\n" {
        return nil  // inline math never spans lines
      }
      if ch == "\\" {
        let next = input.index(after: idx)
        if next < end, input[next] == "$" {
          hasContent = true
          idx = input.index(after: next)
          continue
        }
      }
      if ch == "$" {
        guard hasContent else { return nil }  // `$…$` with empty content
        let latex = String(input[contentStart..<idx])
        return MathRegion(
          range: open..<input.index(after: idx), latex: latex, isBlock: false)
      }
      hasContent = true
      idx = input.index(after: idx)
    }
    return nil
  }

  // MARK: - Code skipping

  /// If a fenced code block starts at `idx` (a line start, optionally behind
  /// `>`/space/tab prefixes), returns the index just past the closing fence.
  /// An unclosed fence extends to the end of the input.
  private static func skipFencedBlock(from idx: String.Index, in input: String) -> String.Index? {
    var cursor = idx
    let end = input.endIndex

    // Walk over blockquote markers and indentation.
    while cursor < end {
      let ch = input[cursor]
      if ch == ">" || ch == " " || ch == "\t" {
        cursor = input.index(after: cursor)
      } else {
        break
      }
    }
    guard cursor < end, input[cursor] == "`" || input[cursor] == "~" else { return nil }

    let fenceChar = input[cursor]
    var fenceLength = 0
    while cursor < end, input[cursor] == fenceChar {
      fenceLength += 1
      cursor = input.index(after: cursor)
    }
    guard fenceLength >= 3 else { return nil }

    // Walk lines looking for the closing fence: a line whose meaningful
    // content is only fenceChar × (≥ fenceLength), possibly behind `>`/spaces.
    var lineStart = cursor
    while lineStart < end {
      // Move to the start of the next line.
      while lineStart < end, input[lineStart] != "\n" {
        lineStart = input.index(after: lineStart)
      }
      guard lineStart < end else { return end }  // unclosed fence
      var probe = input.index(after: lineStart)  // past the '\n'
      while probe < end {
        let ch = input[probe]
        if ch == ">" || ch == " " || ch == "\t" {
          probe = input.index(after: probe)
        } else {
          break
        }
      }
      var runLength = 0
      var afterRun = probe
      while afterRun < end, input[afterRun] == fenceChar {
        runLength += 1
        afterRun = input.index(after: afterRun)
      }
      if runLength >= fenceLength {
        // Closing fence: only trailing whitespace may follow on the line.
        var tail = afterRun
        var onlyWhitespace = true
        while tail < end, input[tail] != "\n" {
          if input[tail] != " " && input[tail] != "\t" {
            onlyWhitespace = false
            break
          }
          tail = input.index(after: tail)
        }
        if onlyWhitespace {
          return tail < end ? input.index(after: tail) : end
        }
      }
      lineStart = afterRun
    }
    return end
  }

  /// If an inline code span starts at `idx`, returns the index just past the
  /// matching closing run of the same length. A longer run does not close a
  /// shorter opener (CommonMark: closing run must be exactly the opener's
  /// length).
  private static func skipCodeSpan(from idx: String.Index, in input: String) -> String.Index? {
    let end = input.endIndex
    var cursor = idx
    var runLength = 0
    while cursor < end, input[cursor] == "`" {
      runLength += 1
      cursor = input.index(after: cursor)
    }

    var probe = cursor
    while probe < end {
      if input[probe] == "`" {
        var runEnd = probe
        var currentRun = 0
        while runEnd < end, input[runEnd] == "`" {
          currentRun += 1
          runEnd = input.index(after: runEnd)
        }
        if currentRun == runLength {
          return runEnd
        }
        probe = runEnd
      } else {
        probe = input.index(after: probe)
      }
    }
    return nil
  }
}
