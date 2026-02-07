import SwiftUI

/// Represents an app installed on the Apple TV
struct TVApp: Codable, Identifiable, Equatable, Hashable {
    let name: String
    let identifier: String
    
    var id: String { identifier }
    
    // Icon mapping for known apps
    var systemIcon: String {
        switch identifier {
        case let id where id.contains("spotify"): return "music.note"
        case let id where id.contains("youtube"): return "play.rectangle"
        case let id where id.contains("netflix"): return "film"
        case let id where id.contains("hulu"): return "play.tv"
        case let id where id.contains("amazon"): return "play.square"
        case let id where id.contains("espn"): return "sportscourt"
        case let id where id.contains("disney"): return "wand.and.stars"
        case let id where id.contains("apple.TV"): return "appletv"
        case let id where id.contains("Music"): return "music.note"
        case let id where id.contains("Photos"): return "photo"
        case let id where id.contains("Fitness"): return "figure.run"
        case let id where id.contains("Arcade"): return "gamecontroller"
        case let id where id.contains("Settings"): return "gear"
        default: return "app.fill"
        }
    }
    
    // Color mapping for known apps
    var appColor: Color {
        switch identifier {
        case let id where id.contains("spotify"): return Color(red: 0.1, green: 0.7, blue: 0.3)
        case let id where id.contains("youtubeunplugged"): return Color.red
        case let id where id.contains("youtube"): return Color.red
        case let id where id.contains("netflix"): return Color(red: 0.9, green: 0.1, blue: 0.1)
        case let id where id.contains("hulu"): return Color(red: 0.2, green: 0.8, blue: 0.4)
        case let id where id.contains("amazon"): return Color(red: 0.0, green: 0.6, blue: 0.8)
        case let id where id.contains("espn"): return Color(red: 0.8, green: 0.1, blue: 0.1)
        case let id where id.contains("disney"): return Color(red: 0.1, green: 0.2, blue: 0.5)
        case let id where id.contains("byutv"): return Color(red: 0.0, green: 0.2, blue: 0.6)
        case let id where id.contains("febbox"): return Color(red: 0.2, green: 0.6, blue: 0.9)
        default: return Color.gray
        }
    }
}

/// Manages app launcher settings with persistence per Apple TV
@MainActor
class AppSettings: ObservableObject {
    private let baseURL = "http://127.0.0.1:8765"
    private let selectedAppsKeyPrefix = "selectedLauncherApps_"
    
    @Published var availableApps: [TVApp] = []
    @Published var selectedApps: [TVApp] = []
    @Published var isLoading = false
    @Published var error: String?
    @Published private(set) var currentDeviceId: String?
    
    init() {
        // Don't load apps until device is set
    }
    
    /// Set the current device and load its saved apps
    func setDevice(_ deviceId: String?) {
        guard deviceId != currentDeviceId else { return }
        currentDeviceId = deviceId
        loadSelectedApps()
    }
    
    /// Storage key for current device
    private var selectedAppsKey: String {
        guard let deviceId = currentDeviceId else {
            return "selectedLauncherApps_default"
        }
        return "\(selectedAppsKeyPrefix)\(deviceId)"
    }
    
    /// Fetch available apps from the connected Apple TV
    func fetchAvailableApps() async {
        guard let url = URL(string: "\(baseURL)/apps") else { return }
        
        isLoading = true
        error = nil
        
        defer { isLoading = false }
        
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let apps = try JSONDecoder().decode([TVApp].self, from: data)
            self.availableApps = apps
        } catch {
            self.error = "Failed to fetch apps: \(error.localizedDescription)"
            print("Fetch apps error: \(error)")
        }
    }
    
    /// Toggle an app's selection status
    func toggleApp(_ app: TVApp) {
        if let index = selectedApps.firstIndex(of: app) {
            selectedApps.remove(at: index)
        } else {
            selectedApps.append(app)
        }
        saveSelectedApps()
    }
    
    /// Check if an app is selected
    func isSelected(_ app: TVApp) -> Bool {
        selectedApps.contains(app)
    }
    
    /// Save selected apps to UserDefaults (per-device)
    private func saveSelectedApps() {
        if let encoded = try? JSONEncoder().encode(selectedApps) {
            UserDefaults.standard.set(encoded, forKey: selectedAppsKey)
        }
    }
    
    /// Load selected apps from UserDefaults (per-device)
    private func loadSelectedApps() {
        if let data = UserDefaults.standard.data(forKey: selectedAppsKey),
           let apps = try? JSONDecoder().decode([TVApp].self, from: data) {
            selectedApps = apps
        } else {
            selectedApps = []
        }
    }
}
