import AppKit
import SwiftUI
import Testing

@testable import Tinycast

extension DesignSystemSuite {
    @MainActor
    @Suite("Form Input")
    struct FormInputTests {
        @Test func nonactivatingPanelsAllowNativeHelpWhileAnotherAppIsActive() {
            let frame = NSRect(x: 0, y: 0, width: 300, height: 100)
            let panels: [NSPanel] = [
                PalettePanel(rootView: Color.clear),
                NotesPanel(
                    content: NSView(frame: frame), size: frame.size, styleMask: .borderless, acceptsMain: true),
                DialogPanel(content: NSView(frame: frame), cornerRadius: Theme.Radius.dialog),
                CameraPanel(content: NSView(frame: frame))
            ]
            for panel in panels {
                defer { panel.close() }
                #expect(panel.styleMask.contains(.nonactivatingPanel))
                #expect(panel.allowsToolTipsWhenApplicationIsInactive)
            }
        }

        @Test func nonactivatingPanelsAllowNativeHelpWhileAnotherAppIsActive() {
            let frame = NSRect(x: 0, y: 0, width: 300, height: 100)
            let panels: [NSPanel] = [
                PalettePanel(rootView: Color.clear),
                NotesPanel(
                    content: NSView(frame: frame), size: frame.size, styleMask: .borderless, acceptsMain: true
                ),
                DialogPanel(content: NSView(frame: frame), cornerRadius: Theme.Radius.dialog),
                CameraPanel(content: NSView(frame: frame))
            ]
            for panel in panels {
                defer { panel.close() }
                #expect(panel.styleMask.contains(.nonactivatingPanel))
                #expect(panel.allowsToolTipsWhenApplicationIsInactive)
            }
        }

        private nonisolated static let appearances: [AppAppearance] = [.light, .dark]

        // MARK: Single-line input

        @Test(arguments: appearances)
        func singleLineInputIsANativeField(_ appearance: AppAppearance) throws {
            let field = try SingleLineField(appearance: appearance)
            #expect(field.input.clipsToBounds)
            #expect(field.input.usesSingleLineMode)
            #expect(field.input.placeholderAttributedString?.string == "Placeholder")
            #expect(field.input.accessibilityLabel() == "Test")
            let insets = field.input.alignmentRectInsets
            #expect([insets.top, insets.bottom, insets.left, insets.right] == [0, 0, 0, 0])
        }

        @Test(arguments: appearances)
        func singleLineTextKeepsItsHorizontalPadding(_ appearance: AppAppearance) throws {
            let field = try SingleLineField(appearance: appearance)
            #expect(field.contentRect.minX == InterfaceMetrics.standard.spacing.xl)
        }

        @Test(arguments: appearances)
        func focusingNeverMovesThePlaceholder(_ appearance: AppAppearance) throws {
            let field = try SingleLineField(appearance: appearance)
            let resting = field.inkBounds()
            #expect(!resting.isNull)
            let editor = try field.focus()
            #expect(field.inkBounds() == resting)
            #expect(field.draft.focused)
            #expect(editor.frame == field.contentRect)
        }

        @Test(arguments: appearances)
        func editingNeverMovesOrResizesTheField(_ appearance: AppAppearance) throws {
            let field = try SingleLineField(appearance: appearance)
            let frame = field.input.frame
            let rect = field.contentRect
            let editor = try field.focus()
            for _ in 0..<3 {
                editor.insertText("Test", replacementRange: NSRange(location: 0, length: 0))
                editor.setSelectedRange(NSRange(location: 0, length: 4))
                editor.deleteBackward(nil)
                field.render()
                #expect(field.draft.name.isEmpty)
                #expect(field.input.frame == frame)
                #expect(editor.frame == rect)
                #expect(field.contentRect == rect)
            }
        }

        @Test(arguments: appearances)
        func tabMovesThroughTheFormsFocusOrder(_ appearance: AppAppearance) throws {
            let field = try SingleLineField(appearance: appearance)
            let editor = try field.focus()
            let delegate = try #require(field.input.delegate)
            let tab = #selector(NSResponder.insertTab(_:))
            #expect(delegate.control?(field.input, textView: editor, doCommandBy: tab) == true)
            #expect(field.movedBackwards == false)
            _ = delegate.control?(
                field.input, textView: editor, doCommandBy: #selector(NSResponder.insertBacktab(_:)))
            #expect(field.movedBackwards == true)
        }

        @Test(arguments: appearances)
        func leavingTheFieldClearsFocusAndKeepsThePlaceholder(_ appearance: AppAppearance) throws {
            let field = try SingleLineField(appearance: appearance)
            let resting = field.inkBounds()
            _ = try field.focus()
            field.window.makeFirstResponder(nil)
            field.render()
            #expect(field.inkBounds() == resting)
            #expect(!field.draft.focused)
        }

        @Test(arguments: appearances)
        func textAndPlaceholderShareABaseline(_ appearance: AppAppearance) throws {
            let field = try SingleLineField(appearance: appearance)
            let placeholder = field.inkBounds()
            field.draft.name = "Placeholder"
            field.render()
            let text = field.inkBounds()
            #expect(field.input.stringValue == "Placeholder")
            #expect(!placeholder.isNull)
            #expect(!text.isNull)
            #expect(abs(text.minY - placeholder.minY) <= 1)
        }

        // MARK: Cap-height alignment

        @Test(arguments: appearances, [1, 1.1, 1.2] as [CGFloat])
        func capitalsAreVerticallyCentered(_ appearance: AppAppearance, scale: CGFloat) throws {
            let field = try SingleLineField(appearance: appearance, text: "H", metrics: InterfaceMetrics(scale: scale))
            let pixelsPerPoint = try field.pixelsPerPoint()
            #expect(abs(field.inkBounds().midY / pixelsPerPoint - field.height / 2) <= 0.5)
        }

        @Test(arguments: appearances, [1, 1.1, 1.2] as [CGFloat])
        func editingKeepsTheCapHeightAlignment(_ appearance: AppAppearance, scale: CGFloat) throws {
            let field = try SingleLineField(appearance: appearance, text: "H", metrics: InterfaceMetrics(scale: scale))
            let resting = field.inkBounds()
            #expect(!resting.isNull)
            let editor = try field.focus()
            editor.setSelectedRange(NSRange(location: 1, length: 0))
            #expect(field.inkBounds() == resting)
        }

        @Test(arguments: appearances, [1, 1.1, 1.2] as [CGFloat])
        func nativeInputsAlignWithSwiftUIPickerText(_ appearance: AppAppearance, scale: CGFloat) throws {
            let metrics = InterfaceMetrics(scale: scale)
            let field = try SingleLineField(appearance: appearance, text: "H", metrics: metrics)
            let text = MountedView(
                Text("H").font(metrics.typography.rowTitle).foregroundStyle(Theme.Colors.textPrimary)
                    .frame(width: 300, height: field.height),
                height: field.height, appearance: try #require(appearance.nsAppearance))
            #expect(abs(text.inkBounds().midY - field.inkBounds().midY) <= 1)
        }

        // MARK: Text area

        @Test(arguments: appearances)
        func textAreaIsANativeTextKit2View(_ appearance: AppAppearance) throws {
            let area = try TextArea(appearance: appearance)
            #expect(area.input.clipsToBounds)
            #expect(area.input.isVerticallyResizable)
            #expect(area.input.textContainerInset.height == InterfaceMetrics.standard.spacing.md)
            #expect(area.input.textLayoutManager != nil)
            #expect(area.input.enclosingScrollView == nil)
            #expect(area.input.accessibilityLabel() == "Template")
        }

        @Test(arguments: appearances)
        func loadingADraftCreatesNoUndoStep(_ appearance: AppAppearance) throws {
            let area = try TextArea(appearance: appearance)
            #expect(area.input.undoManager?.canUndo == false)
        }

        @Test(arguments: appearances)
        func longContentGrowsTheSameNativeView(_ appearance: AppAppearance) throws {
            let area = try TextArea(appearance: appearance)
            area.draft.text = TextArea.longText
            area.render()
            #expect(area.find() === area.input)
            #expect(area.hosting.fittingSize.height > TextArea.minimumHeight)
        }

        @Test(arguments: appearances)
        func programmaticInsertionIsUndoableWithCommandZ(_ appearance: AppAppearance) throws {
            let original = "Undo check"
            let area = try TextArea(appearance: appearance, text: original)
            try #require(area.window.makeFirstResponder(area.input))
            area.draft.text = TextArea.longText
            area.render()
            #expect(area.input.undoManager?.canUndo == true)
            #expect(area.input.performKeyEquivalent(with: try area.command("z")))
            area.render()
            #expect(area.input.string == original)
            #expect(area.draft.text == original)
        }

        @Test(arguments: appearances)
        func commandShiftZRedoesIntoTheBinding(_ appearance: AppAppearance) throws {
            let area = try TextArea(appearance: appearance, text: "Undo check")
            try #require(area.window.makeFirstResponder(area.input))
            area.draft.text = TextArea.longText
            area.render()
            let undo = try area.command("z")
            try #require(area.input.performKeyEquivalent(with: undo))
            area.render()
            #expect(area.input.performKeyEquivalent(with: try area.command("Z", shift: true)))
            area.render()
            #expect(area.input.string == TextArea.longText)
            #expect(area.draft.text == TextArea.longText)
        }

        @Test(arguments: appearances)
        func placeholderInsertionRemainsUndoableAfterTheTextAreaLosesFocus(_ appearance: AppAppearance) throws {
            let original = "Undo check"
            let area = try TextArea(appearance: appearance, text: original)
            try #require(area.window.makeFirstResponder(area.input))
            try #require(area.window.makeFirstResponder(nil))
            area.draft.text += "{date}"
            area.render()
            #expect(area.input.string == original + "{date}")

            let undo = try #require(area.input.undoManager)
            undo.undo()
            area.render()
            #expect(area.input.string == original)
            #expect(area.draft.text == original)
        }

        @Test(arguments: appearances)
        func programmaticSelectionRestoresTheUnicodeCaret(_ appearance: AppAppearance) throws {
            let area = try TextArea(appearance: appearance)
            let value = "Avant 👋{date} après"
            let caret = value.index(value.startIndex, offsetBy: 13)
            area.draft.text = value
            area.draft.selection = TextSelection(range: caret..<caret)
            area.render()
            #expect(area.input.selectedRange() == NSRange(caret..<caret, in: value))
        }

        @Test(arguments: appearances)
        func shorterContentShrinksTheTextAreaToItsMinimum(_ appearance: AppAppearance) throws {
            let area = try TextArea(appearance: appearance)
            area.draft.text = TextArea.longText
            area.render()
            area.draft.text = "Avant 👋{date} après"
            area.render()
            #expect(area.hosting.fittingSize.height <= TextArea.minimumHeight)
        }

        @Test(arguments: appearances)
        func nativeRedoStaysSynchronizedWithTheBinding(_ appearance: AppAppearance) throws {
            let area = try TextArea(appearance: appearance)
            area.type("Undo check")
            area.draft.text = "Avant 👋{date} après"
            area.render()
            area.input.undoManager?.undo()
            area.render()
            area.input.undoManager?.redo()
            area.render()
            #expect(area.draft.text == area.input.string)
        }

        /// A scroll view lays out once, so a text view that shrank would stay at the bottom.
        @Test(arguments: appearances)
        func shortTextInAScrollViewKeepsTheMinimumHeight(_ appearance: AppAppearance) throws {
            let draft = Draft()
            draft.text = "One line"
            let mounted = MountedView(
                ScrollView { TextAreaFixture(draft: draft) }.frame(height: TextArea.minimumHeight),
                height: TextArea.minimumHeight, appearance: try #require(appearance.nsAppearance))
            let input = try #require(mounted.views(ofType: FormTextArea.InputView.self).first)
            mounted.window.makeFirstResponder(input)
            input.sizeToFit()
            #expect(input.frame.height >= TextArea.minimumHeight)
        }

        @Test(arguments: appearances)
        func codeTextAreaUsesTheMonospacedBodyFont(_ appearance: AppAppearance) throws {
            let area = try TextArea(appearance: appearance, isCode: true)
            let size = InterfaceMetrics.standard.typography.textNSFont(.body).pointSize
            #expect(area.input.font == NSFont.monospacedSystemFont(ofSize: size, weight: .regular))
        }

        @Test(arguments: appearances)
        func codeTextAreaNeverRewritesShellSyntax(_ appearance: AppAppearance) throws {
            let area = try TextArea(appearance: appearance, isCode: true)
            #expect(!area.input.isAutomaticQuoteSubstitutionEnabled)
            #expect(!area.input.isAutomaticDashSubstitutionEnabled)
            #expect(!area.input.isAutomaticTextReplacementEnabled)
            #expect(!area.input.isAutomaticSpellingCorrectionEnabled)
        }
    }
}

// MARK: - Fixtures

@MainActor
private final class SingleLineField {
    let draft = Draft()
    let height: CGFloat
    let input: FormTextInput.InputView
    private let cell: FormTextInput.InputCell
    private let mounted: MountedView
    private let moves = Moves()

    var window: NSWindow { mounted.window }
    var movedBackwards: Bool? { moves.backwards }
    var contentRect: CGRect { cell.contentRect(forBounds: input.bounds) }

    init(appearance: AppAppearance, text: String = "", metrics: InterfaceMetrics = .standard) throws {
        draft.name = text
        height = metrics.size.dialogButtonHeight
        let moves = moves
        mounted = MountedView(
            SingleLineFixture(draft: draft, moveFocus: { moves.backwards = $0 })
                .environment(\.metrics, metrics).frame(width: 300, height: height),
            height: height, appearance: try #require(appearance.nsAppearance))
        input = try #require(mounted.views(ofType: FormTextInput.InputView.self).first)
        cell = try #require(input.cell as? FormTextInput.InputCell)
    }

    func render() { mounted.render() }
    func inkBounds() -> CGRect { mounted.inkBounds() }

    func pixelsPerPoint() throws -> CGFloat {
        let image = try #require(mounted.hosting.bitmapImageRepForCachingDisplay(in: mounted.hosting.bounds))
        return CGFloat(image.pixelsHigh) / height
    }

    func focus() throws -> NSTextView {
        window.makeFirstResponder(input)
        render()
        return try #require(input.currentEditor() as? NSTextView)
    }

    private final class Moves {
        var backwards: Bool?
    }
}

@MainActor
private final class TextArea {
    static let minimumHeight: CGFloat = 120
    static let longText = String(repeating: "A long line to wrap in the editor.\n", count: 40)

    let draft = Draft()
    let input: FormTextArea.InputView
    private let mounted: MountedView

    var window: NSWindow { mounted.window }
    var hosting: NSView { mounted.hosting }

    init(appearance: AppAppearance, text: String = "", isCode: Bool = false) throws {
        draft.text = text
        mounted = MountedView(
            TextAreaFixture(draft: draft, isCode: isCode), height: Self.minimumHeight,
            appearance: try #require(appearance.nsAppearance))
        input = try #require(mounted.views(ofType: FormTextArea.InputView.self).first)
    }

    func render() { mounted.render() }
    func find() -> FormTextArea.InputView? { mounted.views(ofType: FormTextArea.InputView.self).first }

    func type(_ text: String) {
        window.makeFirstResponder(input)
        input.insertText(text, replacementRange: NSRange(location: 0, length: 0))
    }

    func command(_ key: String, shift: Bool = false) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: shift ? [.command, .shift] : .command,
                timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key,
                charactersIgnoringModifiers: key, isARepeat: false, keyCode: 6))
    }
}

@Observable
private final class Draft {
    var text = ""
    var selection: TextSelection?
    var name = ""
    var focused = false
}

private struct SingleLineFixture: View {
    @Bindable var draft: Draft
    var moveFocus: (Bool) -> Void

    var body: some View {
        FormTextInput(
            text: $draft.name, focused: $draft.focused,
            placeholder: "Placeholder", label: "Test", moveFocus: moveFocus)
    }
}

private struct TextAreaFixture: View {
    @Bindable var draft: Draft
    var isCode = false

    var body: some View {
        FormTextArea(
            text: $draft.text, selection: $draft.selection, focused: .constant(false),
            minimumHeight: TextArea.minimumHeight, label: "Template", isCode: isCode, moveFocus: { _ in }
        ).frame(width: 300)
    }
}
