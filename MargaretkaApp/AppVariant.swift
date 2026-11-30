import Foundation

enum AppVariant {
    case heptaDaisy, verseFlow, notaFlow
    static var current: AppVariant {
        #if VERSE_FLOW
        return .verseFlow
        #elseif NOTA_FLOW
        return .notaFlow
        #else
        return .heptaDaisy
        #endif
    }
    static var isVerseFlow: Bool { current == .verseFlow }
    static var title: String {
        switch current {
        case .heptaDaisy: return "Heptadaisy"
        case .verseFlow: return "VerseFlow"
        case .notaFlow: return "NotaFlow"
        }
    }
}
