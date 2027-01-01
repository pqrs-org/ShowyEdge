import Foundation
import Sparkle

@MainActor
final class Updater: ObservableObject {
  static let shared = Updater()

  private let updaterController: SPUStandardUpdaterController
  private let delegate = SparkleDelegate()

  @Published var canCheckForUpdates = false

  init() {
    updaterController = SPUStandardUpdaterController(
      startingUpdater: true,
      updaterDelegate: delegate,
      userDriverDelegate: nil
    )

    updaterController.updater.clearFeedURLFromUserDefaults()

    updaterController.updater.publisher(for: \.canCheckForUpdates)
      .assign(to: &$canCheckForUpdates)
  }

  func checkForUpdatesInBackground() {
    delegate.includingBetaVersions = false
    updaterController.updater.checkForUpdatesInBackground()
  }

  func checkForUpdatesStableOnly() {
    delegate.includingBetaVersions = false
    updaterController.checkForUpdates(nil)
  }

  func checkForUpdatesWithBetaVersion() {
    delegate.includingBetaVersions = true
    updaterController.checkForUpdates(nil)
  }

  private class SparkleDelegate: NSObject, SPUUpdaterDelegate,
    SPUStandardUserDriverDelegate
  {
    var includingBetaVersions = false

    func feedURLString(for updater: SPUUpdater) -> String? {
      var url = "https://appcast.pqrs.org/showyedge-appcast.xml"
      if includingBetaVersions {
        url = "https://appcast.pqrs.org/showyedge-appcast-devel.xml"
      }

      print("feedURLString \(url)")

      return url
    }
  }
}
