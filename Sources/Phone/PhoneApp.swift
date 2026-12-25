import GuyCore
import SwiftUI

@main struct PhoneApp: App {
    @StateObject private var guy: Guy
    @StateObject private var link: MacLink
    @Environment(\.scenePhase) private var phase
    init() {
        let s: Store
        do { s = try Store(path: Store.defaultPath()) } catch { fatalError("GUY can't open his memory: \(error)") }
        s.journal = true; let g = Guy(store: s); _guy = StateObject(wrappedValue: g); _link = StateObject(wrappedValue: MacLink(g))
    }
    var body: some Scene {
        WindowGroup {
            PhoneView(guy: guy, link: link).preferredColorScheme(.dark)
                .onOpenURL { link.pair($0.absoluteString) }
                .onAppear { guy.closePanel = { Sound.off() } }
        }.onChange(of: phase, initial: true) { _, p in
            switch p {
            case .active: guy.begin(); link.resume()
            case .background: guy.end(); link.pause(); Bells.set(guy)
            default: break
            }
        }
    }
}
