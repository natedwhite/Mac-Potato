import Foundation

/// Manages the Python backend server lifecycle
class BackendManager: ObservableObject {
    static let shared = BackendManager()
    
    @Published var isRunning = false
    @Published var lastError: String?
    @Published var setupStatus: String = ""
    
    private var process: Process?
    private var outputPipe: Pipe?
    private let backendPort = 8765
    
    // MARK: - Paths
    
    /// Path to backend source files (server.py, requirements.txt)
    private var backendSourcePath: String {
        // 1. Check bundled resources (Production)
        if let resourcePath = Bundle.main.resourcePath {
            let bundledBackend = resourcePath + "/backend"
            if FileManager.default.fileExists(atPath: bundledBackend) {
                print("Using bundled backend at: \(bundledBackend)")
                return bundledBackend
            }
        }
        
        // 2. Fallback (Should not happen if build script runs)
        print("CRITICAL ERROR: Backend not found in app bundle.")
        print("Ensure the 'Bundle Backend' build phase script is running correctly.")
        return ""
    }
    
    private var appSupportDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Mac Potato")
    }
    
    private var venvPath: URL {
        appSupportDir.appendingPathComponent("venv")
    }
    
    private var venvPythonPath: String {
        venvPath.appendingPathComponent("bin").appendingPathComponent("python3").path
    }
    
    private init() {
        // Create app support dir if needed
        try? FileManager.default.createDirectory(at: appSupportDir, withIntermediateDirectories: true)
    }
    
    /// Find any installed python3 on the system
    private func findSystemPython() -> String? {
        let commonPaths = [
            "/usr/bin/python3",
            "/usr/local/bin/python3",
            "/opt/homebrew/bin/python3",
            "/Library/Frameworks/Python.framework/Versions/3.10/bin/python3",
            "/Library/Frameworks/Python.framework/Versions/3.11/bin/python3",
            "/Library/Frameworks/Python.framework/Versions/3.12/bin/python3"
        ]
        
        for path in commonPaths {
            if FileManager.default.fileExists(atPath: path) {
                print("Found system Python at: \(path)")
                return path
            }
        }
        
        // Try `which python3` as fallback
        let whichProcess = Process()
        let pipe = Pipe()
        whichProcess.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        whichProcess.arguments = ["python3"]
        whichProcess.standardOutput = pipe
        try? whichProcess.run()
        whichProcess.waitUntilExit()
        
        if whichProcess.terminationStatus == 0,
           let data = try? pipe.fileHandleForReading.readToEnd(),
           let path = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !path.isEmpty {
            print("Found python3 via which: \(path)")
            return path
        }
        
        return nil
    }
    
    /// Start the backend server
    func start() {
        guard !isRunning else { return }
        
        killExistingProcess()
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.bootstrapEnvironment()
        }
    }
    
    private func bootstrapEnvironment() {
        DispatchQueue.main.async { self.setupStatus = "Checking environment..." }
        
        // 1. Check if venv exists and works
        if FileManager.default.fileExists(atPath: venvPythonPath) {
            print("Virtual environment exists.")
            launchBackend()
            return
        }
        
        // 2. Need to create venv
        DispatchQueue.main.async { self.setupStatus = "Setting up Python environment..." }
        
        guard let systemPython = findSystemPython() else {
            DispatchQueue.main.async {
                self.lastError = "Python 3 not found. Please install Python from python.org."
                self.setupStatus = "Failed: Python not found"
            }
            return
        }
        
        // 3. Create venv
        print("Creating venv at \(venvPath.path)")
        let createVenv = Process()
        createVenv.executableURL = URL(fileURLWithPath: systemPython)
        createVenv.arguments = ["-m", "venv", venvPath.path]
        
        do {
            try createVenv.run()
            createVenv.waitUntilExit()
            
            if createVenv.terminationStatus != 0 {
                throw NSError(domain: "Backend", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to create venv"])
            }
            
            // 4. Install dependencies
            DispatchQueue.main.async { self.setupStatus = "Installing dependencies..." }
            try installDependencies()
            
            launchBackend()
            
        } catch {
            print("Setup error: \(error)")
            DispatchQueue.main.async {
                self.lastError = "Setup failed: \(error.localizedDescription)"
                self.setupStatus = "Setup failed"
            }
        }
    }
    
    private func installDependencies() throws {
        let pip = venvPath.appendingPathComponent("bin").appendingPathComponent("pip").path
        let requirements = "\(backendSourcePath)/requirements.txt"
        
        print("Installing from \(requirements)")
        
        let install = Process()
        install.executableURL = URL(fileURLWithPath: pip)
        install.arguments = ["install", "-r", requirements]
        
        try install.run()
        install.waitUntilExit()
        
        if install.terminationStatus != 0 {
            throw NSError(domain: "Backend", code: 2, userInfo: [NSLocalizedDescriptionKey: "Pip install failed"])
        }
        print("Dependencies installed.")
    }
    
    private func killExistingProcess() {
        let killTask = Process()
        killTask.executableURL = URL(fileURLWithPath: "/bin/bash")
        killTask.arguments = ["-c", "lsof -ti:\(backendPort) | xargs kill -9 2>/dev/null || true"]
        try? killTask.run()
        killTask.waitUntilExit()
    }
    
    private func launchBackend() {
        DispatchQueue.main.async { self.setupStatus = "Starting server..." }
        
        let process = Process()
        let pipe = Pipe()
        
        process.executableURL = URL(fileURLWithPath: venvPythonPath)
        process.arguments = ["\(backendSourcePath)/server.py"]
        // Run in Application Support so credentials are saved there, not in read-only bundle
        process.currentDirectoryURL = appSupportDir
        process.standardOutput = pipe
        process.standardError = pipe
        
        process.terminationHandler = { [weak self] proc in
            DispatchQueue.main.async {
                self?.isRunning = false
                if proc.terminationStatus != 0 && proc.terminationStatus != 15 { // 15 is SIGTERM
                    self?.lastError = "Server exited (code \(proc.terminationStatus))"
                }
                self?.setupStatus = ""
            }
        }
        
        // Read output
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if let output = String(data: data, encoding: .utf8), !output.isEmpty {
                print("[Backend] \(output.trimmingCharacters(in: .whitespacesAndNewlines))")
            }
        }
        
        do {
            try process.run()
            self.process = process
            self.outputPipe = pipe
            
            DispatchQueue.main.async {
                self.isRunning = true
                self.lastError = nil
                self.setupStatus = ""
            }
            print("Backend started (PID: \(process.processIdentifier))")
        } catch {
            DispatchQueue.main.async {
                self.lastError = "Failed to launch: \(error.localizedDescription)"
                self.setupStatus = "Launch failed"
            }
        }
    }
    
    func stop() {
        print("Stopping backend...")
        process?.terminate()
        killExistingProcess()
        isRunning = false
        process = nil
        outputPipe = nil
    }
}
