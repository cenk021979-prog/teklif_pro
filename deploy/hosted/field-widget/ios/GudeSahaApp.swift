import SwiftUI

@main
struct GudeSahaApp: App {
    @Environment(\.openURL) private var openURL
    var body: some Scene {
        WindowGroup {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Güde Saha").font(.largeTitle.bold())
                    ShortcutsRow(isWidget: false)
                        .frame(height: 110).padding(8)
                        .background(FieldAction.visit.tint, in: RoundedRectangle(cornerRadius: 21))
                    Text("Ana ekranınıza ekleyin").font(.title2.bold())
                    Text("Ana ekranda boş bir alana basılı tutun. Düzenle menüsünden araç takımı eklemeyi seçin. Güde Saha’yı bulup orta boy kartı ekleyin.")
                    Text("Fiş çekmek için ilk kullanımda tarayıcıya kamera izni verin. Fotoğrafı kontrol edip gönderin.").foregroundStyle(.secondary)
                }.padding()
            }
            .onOpenURL { url in
                guard url.scheme == "gudesaha", url.host == "open",
                      let action = FieldAction(rawValue: url.lastPathComponent) else { return }
                openURL(action.web)
            }
        }
    }
}
