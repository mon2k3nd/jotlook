import Flutter
import UIKit

/// UIScene-lifecycle delegate handling:
/// 1. `jotlook://` deep links & `.jotlook` file launches (cold & warm)
/// 2. iOS App Switcher privacy blur overlay when PIN Lock is enabled
class SceneDelegate: FlutterSceneDelegate {
  private var privacyBlurView: UIVisualEffectView?

  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    for ctx in connectionOptions.urlContexts {
      handleIncomingURL(ctx.url)
    }
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: URLContexts)
    for ctx in URLContexts {
      handleIncomingURL(ctx.url)
    }
  }

  override func sceneWillResignActive(_ scene: UIScene) {
    super.sceneWillResignActive(scene)
    guard AppDelegate.sharedSecureScreenEnabled else { return }
    guard let windowScene = scene as? UIWindowScene,
          let win = windowScene.windows.first(where: { $0.isKeyWindow }) ?? windowScene.windows.first
    else { return }
    if privacyBlurView == nil {
      let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterialDark))
      blur.frame = win.bounds
      blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      win.addSubview(blur)
      privacyBlurView = blur
    }
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    privacyBlurView?.removeFromSuperview()
    privacyBlurView = nil
  }

  private func handleIncomingURL(_ url: URL) {
    if url.scheme == "jotlook" {
      AppDelegate.dispatchIncomingLink(url.absoluteString)
      return
    }
    if url.isFileURL && url.pathExtension.lowercased() == "jotlook" {
      let scoped = url.startAccessingSecurityScopedResource()
      defer {
        if scoped { url.stopAccessingSecurityScopedResource() }
      }
      let safeName = url.lastPathComponent.replacingOccurrences(
        of: "[^A-Za-z0-9._-]",
        with: "_",
        options: .regularExpression
      )
      let dest = FileManager.default.temporaryDirectory.appendingPathComponent(
        "jotlook_capsule_\(Int(Date().timeIntervalSince1970))_\(safeName)"
      )
      do {
        if FileManager.default.fileExists(atPath: dest.path) {
          try FileManager.default.removeItem(at: dest)
        }
        try FileManager.default.copyItem(at: url, to: dest)
        AppDelegate.dispatchIncomingLink(dest.path)
      } catch {
        AppDelegate.dispatchIncomingLink(url.path)
      }
    }
  }
}
