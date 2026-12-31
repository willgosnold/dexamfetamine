import SwiftUI

@main
struct DexamfetamineApp: App {
    @ObservedObject private var model: Model

    init() {
        let model = Model()
        self.model = model
        // Open at login by default, but respect it being switched off later.
        if !UserDefaults.standard.bool(forKey: "launchedBefore") {
            UserDefaults.standard.set(true, forKey: "launchedBefore")
            model.setOpensAtLogin(true)
        }
    }

    var body: some Scene {
        MenuBarExtra {
            Panel(model: model)
        } label: {
            Image(systemName: model.icon).accessibilityLabel("Dexamfetamine: \(model.summary)")
        }
        .menuBarExtraStyle(.window)
    }
}
