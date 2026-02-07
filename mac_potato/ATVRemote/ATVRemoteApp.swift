import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        print("App launched - starting backend...")
        BackendManager.shared.start()
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        print("App terminating - stopping backend...")
        BackendManager.shared.stop()
    }
}

@main
struct ATVRemoteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var backendService = BackendService()
    @StateObject private var backendManager = BackendManager.shared
    @StateObject private var appSettings = AppSettings()
    
    var body: some Scene {
        MenuBarExtra {
            ContentView()
                .environmentObject(backendService)
                .environmentObject(backendManager)
                .environmentObject(appSettings)
        } label: {
            Image(systemName: backendManager.isRunning ? "appletvremote.gen4.fill" : "appletvremote.gen4")
        }
        .menuBarExtraStyle(.window)
    }
}

