import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    makeWindowKey(scene)
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    makeWindowKey(scene)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    var routes = Set<UIOpenURLContext>()
    for context in URLContexts {
      if Self.isFirebaseAuthCallback(context.url) {
        forwardAuthCallback(context)
      } else {
        routes.insert(context)
      }
    }
    if !routes.isEmpty {
      super.scene(scene, openURLContexts: routes)
    }
  }

  private static func isFirebaseAuthCallback(_ url: URL) -> Bool {
    if url.host == "link" || url.path == "/link" { return true }
    return URLComponents(url: url, resolvingAgainstBaseURL: false)?
      .queryItems?
      .contains { $0.name == "deep_link_id" } ?? false
  }

  private func forwardAuthCallback(_ context: UIOpenURLContext) {
    let options: [UIApplication.OpenURLOptionsKey: Any] = [
      .sourceApplication: context.options.sourceApplication as Any,
      .annotation: context.options.annotation as Any,
    ]
    _ = (UIApplication.shared.delegate as? FlutterAppDelegate)?.application(
      UIApplication.shared,
      open: context.url,
      options: options
    )
  }

  private func makeWindowKey(_ scene: UIScene) {
    let windowScene = scene as? UIWindowScene
    let target = window ?? windowScene?.windows.first
    target?.makeKeyAndVisible()
  }
}
