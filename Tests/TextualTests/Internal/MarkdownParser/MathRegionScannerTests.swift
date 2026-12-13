import Foundation
import Testing

@testable import Textual

extension AttributedStringMarkdownParser {
  @MainActor
  struct MathRegionScannerTests {
    // MARK: - Scanner

    @Test func inlineRegionKeepsRawLatex() {
      let input = "Velocity is $-\\,\\mathbf{v}$ here."
      let regions = MathRegionScanner.regions(in: input)

      #expect(regions.count == 1)
      let region = try! #require(regions.first)
      #expect(region.latex == "-\\,\\mathbf{v}")
      #expect(!region.isBlock)
      #expect(input[region.range] == "$-\\,\\mathbf{v}$")
    }

    @Test func blockRegionSpansLines() {
      let input = """
        Before.

        $$\\int_{0}^{1} x^2\\,dx = \\frac{1}{3}$$

        After.
        """
      let regions = MathRegionScanner.regions(in: input)

      #expect(regions.count == 1)
      let region = try! #require(regions.first)
      #expect(region.isBlock)
      #expect(region.latex == "\\int_{0}^{1} x^2\\,dx = \\frac{1}{3}")
    }

    @Test func escapedDollarDoesNotCloseInlineRegion() {
      let input = "$a\\$b$ tail"
      let regions = MathRegionScanner.regions(in: input)

      #expect(regions.count == 1)
      #expect(try! #require(regions.first).latex == "a\\$b")
    }

    @Test func inlineCodeSpanIsNotMath() {
      let input = "Inline `$x\\,y$` stays code, but $z\\,w$ is math."
      let regions = MathRegionScanner.regions(in: input)

      #expect(regions.count == 1)
      #expect(try! #require(regions.first).latex == "z\\,w")
    }

    @Test func fencedCodeBlockIsNotMath() {
      let input = """
        Text.

        ```
        $x\\,y$ and $$z\\,w$$
        ```

        Tail.
        """
      let regions = MathRegionScanner.regions(in: input)
      #expect(regions.isEmpty)
    }

    @Test func mathFenceAndTildeFenceAreSkipped() {
      let input = """
        ```math
        \\left( a \\right)^2
        ```

        ~~~
        $x\\,y$
        ~~~
        """
      let regions = MathRegionScanner.regions(in: input)
      #expect(regions.isEmpty)
    }

    @Test func unclosedRegionStaysLiteral() {
      let regions = MathRegionScanner.regions(in: "price $5\\, and more")
      #expect(regions.isEmpty)

      let blockRegions = MathRegionScanner.regions(in: "$$x\\,y unclosed")
      #expect(blockRegions.isEmpty)
    }

    @Test func adjacentInlineRegions() {
      let input = "$a\\,b$ and $c\\,d$"
      let regions = MathRegionScanner.regions(in: input)

      #expect(regions.count == 2)
      #expect(regions[0].latex == "a\\,b")
      #expect(regions[1].latex == "c\\,d")
    }

    // MARK: - Parser integration

    private func parseMath(_ input: String) throws -> AttributedString {
      try AttributedStringMarkdownParser.markdown(syntaxExtensions: [.math])
        .attributedString(for: input)
    }

    private func mathAttachments(in parsed: AttributedString) -> [MathAttachment] {
      parsed.attachments().compactMap { $0.base as? MathAttachment }
    }

    @Test func parserDeliversIntactLatexForPunctuationSpacing() throws {
      let parsed = try parseMath("Velocity is $-\\,\\mathbf{v}$ here.")
      let attachment = try #require(mathAttachments(in: parsed).first)

      #expect(attachment.latex == "-\\,\\mathbf{v}")
      #expect(attachment.displayStyle == .inline)
    }

    @Test func parserDeliversIntactLatexForBlockMath() throws {
      let parsed = try parseMath("$$\\begin{pmatrix} a \\\\ b \\\\ c \\end{pmatrix}$$")
      let attachment = try #require(mathAttachments(in: parsed).first)

      #expect(attachment.latex == "\\begin{pmatrix} a \\\\ b \\\\ c \\end{pmatrix}")
      #expect(attachment.displayStyle == .block)
    }

    @Test func parserKeepsEscapedDollarInsideMath() throws {
      let parsed = try parseMath("Cost is $a\\$b$ here.")
      let attachment = try #require(mathAttachments(in: parsed).first)
      #expect(attachment.latex == "a\\$b")
    }

    @Test func parserIgnoresMathInsideCode() throws {
      let parsed = try parseMath("Code `$x\\,y$` and math $z\\,w$.")
      let attachments = mathAttachments(in: parsed)

      #expect(attachments.count == 1)
      #expect(try! #require(attachments.first).latex == "z\\,w")
    }

    @Test func parserLeavesMathFenceAsCodeBlock() throws {
      let parsed = try parseMath(
        """
        ```math
        \\left( a + b \\right)^2
        ```
        """
      )
      // The fence renders through MathCodeBlock from the code block itself;
      // the scanner must not turn it into an attachment.
      #expect(mathAttachments(in: parsed).isEmpty)
    }

    @Test func parserWithoutMathExtensionIsUnchanged() throws {
      let parsed = try AttributedStringMarkdownParser.markdown().attributedString(for: "$x\\,y$")
      #expect(mathAttachments(in: parsed).isEmpty)
      // No placeholder leaks into the output; the `$…$` source survives the
      // markdown parse verbatim (only CommonMark escape handling applies,
      // exactly as before the scanner existed).
      #expect(!parsed.characters.contains(MathRegionScanner.placeholderStart))
      #expect(!parsed.characters.contains(MathRegionScanner.placeholderEnd))
    }

    @Test func emojiAndMathCoexist() throws {
      let doge = Emoji(shortcode: "doge", url: URL(string: "https://example.com/doge.png")!)
      let parsed = try AttributedStringMarkdownParser.markdown(
        syntaxExtensions: [.emoji([doge]), .math]
      ).attributedString(for: "Hello :doge: and $x\\,y$")

      let attachment = try #require(mathAttachments(in: parsed).first)
      #expect(attachment.latex == "x\\,y")
      #expect(parsed.containsValues(for: [\.textual.emojiURL]))
    }
  }
}
