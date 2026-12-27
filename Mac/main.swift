import AppKit

let app = NSApplication.shared
let studio = Studio()
#if TEST_UI
    // Exercise the real views without ordering a window or activating the app.
    app.setActivationPolicy(.prohibited)
    studio.demo = true
    studio.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
#else
    app.setActivationPolicy(.regular)
    app.delegate = studio
    app.run()
#endif
