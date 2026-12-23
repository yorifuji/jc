package enum AppIdentity {
  #if DEBUG
    package static let dispatcherName = "Junction Debug"
    package static let dispatcherDisplayName = "Dispatcher Debug"
    package static let menuName = "Junction Menu Debug"
    package static let menuBundleID = "com.yorifuji.JunctionMenu.debug"
    package static let dispatcherBundleID = "com.yorifuji.Junction.debug"
  #else
    package static let dispatcherName = "Junction"
    package static let dispatcherDisplayName = "Dispatcher"
    package static let menuName = "Junction Menu"
    package static let menuBundleID = "com.yorifuji.JunctionMenu"
    package static let dispatcherBundleID = "com.yorifuji.Junction"
  #endif
}
