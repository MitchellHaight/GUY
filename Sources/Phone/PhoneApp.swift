import GuyCore
import SwiftUI

@main struct PhoneApp: App {
    @StateObject private var guy: Guy
    @StateObject private var link: MacLink
    @Environment(\.scenePhase) private var phase
    init() {
        #if targetEnvironment(simulator)
        Ears.fake = true   // the simulator has no speech recognition; typed words stand in
        #endif
        let s: Store
        do { s = try Store(path: Store.defaultPath()) } catch { fatalError("GUY can't open his memory: \(error)") }
        s.journal = true; let g = Guy(store: s); _guy = StateObject(wrappedValue: g); _link = StateObject(wrappedValue: MacLink(g))
    }
    var body: some Scene {
        WindowGroup {
            PhoneView(guy: guy, link: link).preferredColorScheme(.dark)
                .onOpenURL { if !link.pair($0.absoluteString) { guy.problem = "That pairing code didn't work. On your Mac, open GUY's settings, choose iPhone and scan the code again." } }
                .onAppear { guy.closePanel = { Sound.off() } }
        }.onChange(of: phase, initial: true) { _, p in
            switch p {
            case .active: guy.begin(); link.resume(); Task { await SleepLink.read(guy) }
            case .background: guy.end(); link.pause(); Bells.set(guy)
            default: break
            }
        }
    }
}
