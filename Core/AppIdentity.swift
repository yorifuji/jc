package enum AppIdentity {
  #if DEBUG
    package static let dispatcherName = "Junction Debug"
    package static let dispatcherDisplayName = "Dispatcher Debug"
    package static let menuName = "Junction Menu Debug"
    package static let menuBundleID = "dev.yorifuji.junction.menu.debug"
    package static let dispatcherBundleID = "dev.yorifuji.junction.debug"
  #else
    package static let dispatcherName = "Junction"
    package static let dispatcherDisplayName = "Dispatcher"
    package static let menuName = "Junction Menu"
    package static let menuBundleID = "dev.yorifuji.junction.menu"
    package static let dispatcherBundleID = "dev.yorifuji.junction"
  #endif
}
