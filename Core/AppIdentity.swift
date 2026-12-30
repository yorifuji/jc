package enum AppIdentity {
  #if DEBUG
    private static let nameSuffix = " Debug"
    private static let bundleSuffix = ".debug"
  #else
    private static let nameSuffix = ""
    private static let bundleSuffix = ""
  #endif

  package static let dispatcherName = "Junction" + nameSuffix
  package static let dispatcherDisplayName = "Dispatcher" + nameSuffix
  package static let menuName = "Junction Menu" + nameSuffix

  private static let baseBundleID = "dev.yorifuji.junction"
  package static let dispatcherBundleID = baseBundleID + bundleSuffix
  package static let menuBundleID = baseBundleID + ".menu" + bundleSuffix
}
