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

  private func makeWindowKey(_ scene: UIScene) {
    let windowScene = scene as? UIWindowScene
    let target = window ?? windowScene?.windows.first
    target?.makeKeyAndVisible()
  }
}
