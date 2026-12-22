import FacetCore
import SwiftUI

@main
struct FacetStudioApp: App {
  // `-storeScene <name>` (App Store screenshots) arrives through the launch arguments.
  @State private var app = AppModel(scene: StoreScene.named(UserDefaults.standard.string(forKey: "storeScene")))

  var body: some Scene {
    WindowGroup {
      RootView()
        .environment(app)
        .tint(Theme.accentText)
        .task { app.start() }
    }
  }
}
