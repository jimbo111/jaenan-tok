import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // Find-me siren: when it stops, hand the audio session back so music or
    // a podcast it interrupted can resume. The audio plugin has already
    // deactivated the session without notifying, so activate it once more
    // and deactivate with the notification.
    let audioSession = FlutterMethodChannel(
      name: "jaenan_tok/audio_session",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    audioSession.setMethodCallHandler { call, result in
      guard call.method == "release" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let session = AVAudioSession.sharedInstance()
      try? session.setActive(true)
      try? session.setActive(false, options: .notifyOthersOnDeactivation)
      result(nil)
    }
  }
}
