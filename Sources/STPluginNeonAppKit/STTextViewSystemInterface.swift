import Cocoa
import STTextView
import Neon

class STTextViewSystemInterface: TextSystemInterface {

    typealias AttributeProvider = (Neon.Token) -> [NSAttributedString.Key: Any]?

    private let textView: STTextView
    private let attributeProvider: AttributeProvider

    init(textView: STTextView, attributeProvider: @escaping AttributeProvider) {
        self.textView = textView
        self.attributeProvider = attributeProvider
    }

    /// Is this text view still part of a view hierarchy?
    ///
    /// Tokens are produced on a background queue and applied later on the main
    /// thread, so a host that swaps text views — replacing an `NSScrollView`'s
    /// `documentView` to show a different document — leaves the outgoing view
    /// receiving the tail of a parse it can no longer use. Painting rendering
    /// attributes into a layout manager whose view has left the hierarchy trips
    /// an internal inconsistency in TextKit 2 and raises `NSInvalidArgumentException`
    /// from `_NSTextAttributeStorage`, which is an Objective-C exception on a
    /// Swift frame and so aborts the process.
    ///
    /// A detached view has nothing to draw, so there is nothing lost in skipping
    /// it. Deliberately not a `window` check: a view is legitimately window-less
    /// between construction and its first layout, and that is exactly when the
    /// initial parse of a freshly opened document lands.
    private var isAttached: Bool {
        textView.superview != nil
    }

    func clearStyle(in range: NSRange) {
        guard isAttached else { return }
        guard let textRange = NSTextRange(range, in: textView.textContentManager) else {
            assertionFailure()
            return
        }

        textView.textLayoutManager.removeRenderingAttribute(.foregroundColor, for: textRange)
        textView.addAttributes([.font: textView.font], range: range)
    }

    func applyStyle(to token: Neon.Token) {
        guard isAttached else { return }
        // `NSTextRange(_:in:)` resolves offsets against the *current* content, so
        // a token parsed from a longer document can still produce a range, and
        // then be rejected downstream. Check the length that was measured for
        // this document rather than trusting the conversion.
        guard token.range.location >= 0, NSMaxRange(token.range) <= length else {
            return
        }
        guard let attrs = attributeProvider(token),
              let textRange = NSTextRange(token.range, in: textView.textContentManager)
        else {
            return
        }

        for attr in attrs {
            if attr.key == .foregroundColor {
                textView.textLayoutManager.addRenderingAttribute(.foregroundColor, value: attr.value, for: textRange)
            } else {
                textView.addAttributes([attr.key: attr.value], range: token.range)
            }
        }
    }

    var length: Int {
        textView.textContentManager.length
    }

    var visibleRange: NSRange {
        guard let viewportRange = textView.textLayoutManager.textViewportLayoutController.viewportRange else {
            return .zero
        }

        return NSRange(viewportRange, provider: textView.textContentManager)
    }
}
