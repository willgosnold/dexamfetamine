import ServiceManagement
import SwiftUI

@main
enum Entry {
    static func main() {
        let args = CommandLine.arguments
        if args.count == 3, args[1] == "--login" { exit(login(args[2])) }
        DexamfetamineApp.main()
    }

    // Used by the command line tool: only the app itself can change this.
    static func login(_ action: String) -> Int32 {
        let service = SMAppService.mainApp
        do {
            if action == "on" { try service.register() }
            if action == "off" { try service.unregister() }
        } catch {
            FileHandle.standardError.write(Data("error: \(error.localizedDescription)\n".utf8))
            return 1
        }
        print(service.status == .enabled ? "on" : "off")
        return 0
    }
}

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
