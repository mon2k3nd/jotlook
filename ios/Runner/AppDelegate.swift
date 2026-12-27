import AudioToolbox
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private static weak var sharedLaunchChannel: FlutterMethodChannel?
  private static var pendingLaunchUri: String?
  static var sharedSecureScreenEnabled: Bool = false

  static func dispatchIncomingLink(_ link: String) {
    if let ch = sharedLaunchChannel {
      DispatchQueue.main.async {
        ch.invokeMethod("onDeepLink", arguments: link)
      }
    } else {
      pendingLaunchUri = link
    }
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let url = launchOptions?[.url] as? URL {
      if url.scheme == "jotlook" {
        AppDelegate.pendingLaunchUri = url.absoluteString
      } else if url.isFileURL && url.pathExtension.lowercased() == "jotlook" {
        AppDelegate.pendingLaunchUri = url.path
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if url.scheme == "jotlook" {
      AppDelegate.dispatchIncomingLink(url.absoluteString)
      return true
    }
    if url.isFileURL && url.pathExtension.lowercased() == "jotlook" {
      AppDelegate.dispatchIncomingLink(url.path)
      return true
    }
    return super.application(app, open: url, options: options)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()

    // Deep-link & .jotlook Capsule channel
    let launchCh = FlutterMethodChannel(name: "com.phd.jotlook/launch", binaryMessenger: messenger)
    launchCh.setMethodCallHandler { call, result in
      if call.method == "getInitialDeepLink" {
        let uri = AppDelegate.pendingLaunchUri
        AppDelegate.pendingLaunchUri = nil
        result(uri)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    AppDelegate.sharedLaunchChannel = launchCh

    // App-switcher privacy shield channel (enforced by SceneDelegate)
    let secCh = FlutterMethodChannel(name: "com.phd.jotlook/security", binaryMessenger: messenger)
    secCh.setMethodCallHandler { call, result in
      if call.method == "setSecureScreen",
         let args = call.arguments as? [String: Any],
         let enabled = args["enabled"] as? Bool {
        AppDelegate.sharedSecureScreenEnabled = enabled
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    // Tactile SFX channel (respects hardware mute switch via SystemSoundID)
    let sfxCh = FlutterMethodChannel(name: "com.phd.jotlook/sfx", binaryMessenger: messenger)
    sfxCh.setMethodCallHandler { call, result in
      if call.method == "play" {
        let args = call.arguments as? [String: Any]
        let kind = args?["kind"] as? String ?? ""
        switch kind {
        case "shutter":
          AudioServicesPlaySystemSound(1108)
        case "paperTap":
          AudioServicesPlaySystemSound(1104)
        default:
          AudioServicesPlaySystemSound(1105)
        }
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    // Ambient audio bite bridge (44.1kHz AAC .m4a, max 5.5s, proper audio session deactivation)
    let audioCh = FlutterMethodChannel(name: "com.phd.jotlook/audio", binaryMessenger: messenger)
    audioCh.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "startRecording":
        let outPath = args?["outputPath"] as? String ?? ""
        result(JotlookAudioBridge.shared.startRecording(outputPath: outPath))
      case "stopRecording":
        result(JotlookAudioBridge.shared.stopRecording())
      case "getAmplitude":
        result(JotlookAudioBridge.shared.getAmplitudeNormalized())
      case "playFile":
        let filePath = args?["filePath"] as? String ?? ""
        let ok = JotlookAudioBridge.shared.playFile(filePath: filePath) {
          DispatchQueue.main.async {
            audioCh.invokeMethod("onPlaybackCompleted", arguments: nil)
          }
        }
        result(ok)
      case "stopPlayback":
        JotlookAudioBridge.shared.stopPlayback()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
