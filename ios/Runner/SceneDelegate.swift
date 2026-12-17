import CoreSpotlight
import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {

  /// Ronde 73: a Spotlight tap arrives as a user activity whose
  /// identifier is the item's `hutatsu://open?…` deep link. Park
  /// it in the same pending slot the App Intents use; Dart takes
  /// it on resume and re-gates it (Kids/incognito/profile) before
  /// opening anything. Everything else keeps Flutter's handling.
  override func scene(
    _ scene: UIScene,
    continue userActivity: NSUserActivity
  ) {
    if userActivity.activityType == CSSearchableItemActionType,
      let identifier = userActivity.userInfo?[
        CSSearchableItemActivityIdentifier] as? String,
      identifier.hasPrefix("hutatsu://open?")
    {
      UserDefaults.standard.set(
        identifier, forKey: "hutatsu.pendingIntentURL")
      UserDefaults.standard.set(
        Date().timeIntervalSince1970,
        forKey: "hutatsu.pendingIntentDate")
      return
    }
    super.scene(scene, continue: userActivity)
  }
}
