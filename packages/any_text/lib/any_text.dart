/// Adaptive Flutter text for selectable widgets and canvas painting.
library;

export 'src/text.dart' show Text;
export 'src/layout.dart' show TextLayout;
export 'src/content.dart' show TextContent, TextSource;
export 'src/ellipsis.dart' show TextEllipsis;
export 'src/modifiers.dart'
    show
        TextModifier,
        ModifierPriority,
        ModifierText,
        TextRun,
        ProtectedTextSpan,
        WhitespaceModifier,
        PadModifier,
        UppercaseModifier,
        LowercaseModifier;
