import SwiftUI

extension StructuredText {
  struct MathBlock: View {
    @Environment(\.paragraphStyle) private var paragraphStyle
    @Environment(\.mathProperties) private var mathProperties

    private let content: AttributedSubstring

    init(_ content: AttributedSubstring) {
      self.content = content
    }

    var body: some View {
      let configuration = BlockStyleConfiguration(
        label: .init(label),
        indentationLevel: indentationLevel
      )
      let resolvedStyle = paragraphStyle.resolve(configuration: configuration)

      AnyView(resolvedStyle)
        .layoutValue(key: BlockAlignmentKey.self, value: mathProperties.textAlignment)
    }

    @ViewBuilder
    private var label: some View {
      // Display math is a single block-style attachment (see `isMathBlock`).
      // Render it as a live, horizontally scrollable view rather than a text
      // attachment so wide formulas can be panned on narrow screens.
      if let math = mathAttachment {
        ScrollableMathBlock(latex: math.latex, style: math.displayStyle)
      } else {
        WithInlineStyle(AttributedString(content)) {
          TextFragment($0)
        }
      }
    }

    private var mathAttachment: MathAttachment? {
      content.attachments().first?.base as? MathAttachment
    }

    private var indentationLevel: Int {
      content.presentationIntent?.indentationLevel ?? 0
    }
  }
}
