import SwiftUI

enum FieldAction: String, CaseIterable, Identifiable {
    case visit = "servis-ac"
    case camera = "fis-cek"
    case quote = "teklif-ac"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .visit: return "Servis"
        case .camera: return "Fiş Çek"
        case .quote: return "Teklif"
        }
    }
    var symbol: String {
        switch self {
        case .visit: return "wrench.fill"
        case .camera: return "camera.fill"
        case .quote: return "doc.text.fill"
        }
    }
    var tint: Color {
        switch self {
        case .visit: return Color(red: 0.06, green: 0.40, blue: 0.37)
        case .camera: return Color(red: 0.68, green: 0.34, blue: 0.07)
        case .quote: return Color(red: 0.14, green: 0.33, blue: 0.58)
        }
    }
    var web: URL { URL(string: "https://teklif.gudeteknoloji.com/\(rawValue).html")! }
    var route: URL { URL(string: "gudesaha://open/\(rawValue)")! }
}

struct ShortcutsRow: View {
    let isWidget: Bool
    var body: some View {
        HStack(spacing: 7) {
            ForEach(FieldAction.allCases) { action in
                Link(destination: isWidget ? action.route : action.web) {
                    VStack(spacing: 8) {
                        Image(systemName: action.symbol)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 42, height: 42)
                            .background(action.tint, in: RoundedRectangle(cornerRadius: 13))
                        Text(action.title).font(.subheadline.bold()).lineLimit(1)
                            .minimumScaleFactor(0.7).foregroundStyle(Color(red: 0.07, green: 0.22, blue: 0.27))
                    }
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.white, in: RoundedRectangle(cornerRadius: 14))
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(action.title))
            }
        }
    }
}
