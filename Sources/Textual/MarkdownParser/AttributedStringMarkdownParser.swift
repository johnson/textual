import Foundation

/// A ``MarkupParser`` implementation backed by Foundation’s Markdown support.
///
/// This parser leverages Foundation’s Markdown support and preserves structure via
/// presentation intents.
///
/// This parser can process its output to expand custom emoji and math expressions into
/// inline attachments.
public struct AttributedStringMarkdownParser: MarkupParser {
  private let baseURL: URL?
  private let options: AttributedString.MarkdownParsingOptions
  private let processor: PatternProcessor

  public init(
    baseURL: URL?,
    options: AttributedString.MarkdownParsingOptions = .init(),
    syntaxExtensions: [SyntaxExtension] = []
  ) {
    self.baseURL = baseURL
    self.options = options
    self.processor = PatternProcessor(syntaxExtensions: syntaxExtensions)
  }

  public func attributedString(for input: String) throws -> AttributedString {
    // Math regions are captured from the raw source before Foundation parses
    // it: the post-parse tokenizer would see run text that already went
    // through CommonMark backslash-escape handling, which eats the backslash
    // of `\,` `\;` `\:` `\!` and halves the `\\` matrix row separator. See
    // MathRegionScanner for the details.
    let regions = processor.hasMathExtension ? MathRegionScanner.regions(in: input) : []
    let parsedInput =
      regions.isEmpty ? input : MathRegionScanner.protecting(input, regions: regions)

    let parsed = try processor.expand(
      AttributedString(
        markdown: parsedInput,
        including: \.textual,
        options: options,
        baseURL: baseURL
      )
    )

    guard !regions.isEmpty else { return parsed }
    return MathPlaceholderExpander.expand(parsed, regions: regions)
  }
}

extension MarkupParser where Self == AttributedStringMarkdownParser {
  /// Creates a Markdown parser configured for inline-only syntax.
  public static func inlineMarkdown(
    baseURL: URL? = nil,
    syntaxExtensions: [AttributedStringMarkdownParser.SyntaxExtension] = []
  ) -> Self {
    .init(
      baseURL: baseURL,
      options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace),
      syntaxExtensions: syntaxExtensions
    )
  }

  /// Creates a Markdown parser configured for full-document syntax.
  public static func markdown(
    baseURL: URL? = nil,
    syntaxExtensions: [AttributedStringMarkdownParser.SyntaxExtension] = []
  ) -> Self {
    .init(
      baseURL: baseURL,
      syntaxExtensions: syntaxExtensions
    )
  }
}
