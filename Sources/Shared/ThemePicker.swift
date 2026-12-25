import SwiftUI

/// The looks, the blue ones first. Click one and he changes straight away.
struct ThemePicker: View {
    @ObservedObject var guy: Guy
    @State private var faces: [Theme: CGImage] = [:]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(84), spacing: 9), count: 5), spacing: 12) {
                ForEach(Theme.allCases) { t in
                    Button { guy.theme = t } label: {
                        VStack(spacing: 6) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12).fill(LinearGradient(colors: [Color(0x1A222C), Color(0x06090E)], startPoint: .top, endPoint: .bottom))
                                if let f = faces[t] { Image(decorative: f, scale: 2).resizable().scaledToFit().padding(6) }
                            }.frame(width: 84, height: 84).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(guy.theme == t ? Color.accentColor : .primary.opacity(0.15), lineWidth: guy.theme == t ? 3 : 1))
                            Text(t.title).font(.system(size: 12, weight: guy.theme == t ? .semibold : .regular))
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(t.title).accessibilityAddTraits(guy.theme == t ? .isSelected : [])
                }
            }
            Text(guy.theme.blurb).font(.caption).foregroundStyle(.secondary)
        }.onAppear { for t in Theme.allCases where faces[t] == nil { faces[t] = Look.with(t) { OrbRenderer.still(.idle, px: 420, time: 4.2, level: 0, gaze: [0.25, 0.1]) } } }
    }
}
