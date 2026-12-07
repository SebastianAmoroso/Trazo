import Foundation
import PencilKit

enum BrushPreset: String, CaseIterable, Identifiable {
    case micro, fine, ballpoint, softInk, bold, broadInk
    case drafting, hardGraphite, graphite, colorPencil, softGraphite, shading
    case fineMarker, felt, broadMarker, detailHighlighter, highlighter, softHighlighter
    case monoline, fountain, watercolor, crayon, reed

    enum Family: String, CaseIterable {
        case ink = "Tinta"
        case graphite = "Lápices"
        case marker = "Marcadores"
        case specialty = "Pinceles"
    }

    private typealias Settings = (name: String, family: Family, width: Double?, opacity: Double)

    private var settings: Settings {
        switch self {
        case .micro: ("Tinta micro", .ink, 1.0, 1)
        case .fine: ("Tinta fina", .ink, 1.5, 1)
        case .ballpoint: ("Bolígrafo", .ink, 2.2, 1)
        case .softInk: ("Tinta suave", .ink, 3.0, 0.72)
        case .bold: ("Tinta gruesa", .ink, 4.6, 1)
        case .broadInk: ("Tinta ancha", .ink, 7.5, 1)
        case .drafting: ("Portaminas", .graphite, 2.4, 1)
        case .hardGraphite: ("Grafito duro", .graphite, 3.2, 0.72)
        case .graphite: ("Grafito HB", .graphite, 4.8, 0.90)
        case .colorPencil: ("Lápiz de color", .graphite, 6.3, 0.84)
        case .softGraphite: ("Grafito blando", .graphite, 9.0, 0.76)
        case .shading: ("Sombreado", .graphite, 15.0, 0.50)
        case .fineMarker: ("Marcador fino", .marker, 8, 1)
        case .felt: ("Marcador medio", .marker, 15, 1)
        case .broadMarker: ("Marcador ancho", .marker, 25, 1)
        case .detailHighlighter: ("Resaltador fino", .marker, 12, 0.46)
        case .highlighter: ("Resaltador", .marker, 32, 0.40)
        case .softHighlighter: ("Resaltador suave", .marker, 48, 0.24)
        case .monoline: ("Línea uniforme", .specialty, nil, 1)
        case .fountain: ("Estilográfica", .specialty, nil, 1)
        case .watercolor: ("Acuarela", .specialty, nil, 0.72)
        case .crayon: ("Crayón", .specialty, nil, 1)
        case .reed: ("Pluma de caña", .specialty, nil, 1)
        }
    }

    var id: Self { self }
    var name: String { settings.name }
    var family: Family { settings.family }
    var opacity: Double { settings.opacity }

    var symbol: String {
        switch family {
        case .ink: "pencil.tip"
        case .graphite: "pencil"
        case .marker: "highlighter"
        case .specialty: "paintbrush.pointed"
        }
    }

    static var available: [Self] {
        if #available(iOS 26.0, macOS 26.0, *) { return allCases }
        if #available(iOS 17.0, macOS 14.0, *) { return allCases.filter { $0 != .reed } }
        return allCases.filter { $0.family != .specialty }
    }

    var ink: PKInk.InkType {
        if #available(iOS 26.0, macOS 26.0, *), self == .reed { return .reed }
        if #available(iOS 17.0, macOS 14.0, *) {
            switch self {
            case .monoline: return .monoline
            case .fountain: return .fountainPen
            case .watercolor: return .watercolor
            case .crayon: return .crayon
            default: break
            }
        }
        switch family {
        case .ink, .specialty: return .pen
        case .graphite: return .pencil
        case .marker: return .marker
        }
    }

    var widthRange: ClosedRange<Double> {
        let range = ink.validWidthRange
        return Double(range.lowerBound)...Double(range.upperBound)
    }

    var width: Double {
        let range = widthRange
        let preferredWidth = settings.width ?? Double(ink.defaultWidth)
        return min(range.upperBound, max(range.lowerBound, preferredWidth))
    }
}
