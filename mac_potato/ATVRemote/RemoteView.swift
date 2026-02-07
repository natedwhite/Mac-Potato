import SwiftUI

struct RemoteView: View {
    @EnvironmentObject var backendService: BackendService
    var hideControls: Bool = false
    
    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                // Touchpad area with D-pad
                TouchpadView(hideControls: hideControls)
                    .environmentObject(backendService)
                
                // Fixed spacing to separate touchpad from controls
                Spacer()
                    .frame(height: 8)
                
                // Bottom control bar
                BottomControlBar()
                    .environmentObject(backendService)
                    .opacity(hideControls ? 0 : 1)
            }
            
            // Keyboard Input Overlay (floats over volume buttons when focused)
            if backendService.isKeyboardFocused || backendService.isKeyboardManuallyShown {
                KeyboardInputView()
                    .environmentObject(backendService)
                    .padding(.bottom, 97) // Align with top of volume buttons
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .background(Color.black)
        .animation(.easeInOut(duration: 0.2), value: hideControls)
        .animation(.easeInOut(duration: 0.2), value: backendService.isKeyboardFocused)
        .animation(.easeInOut(duration: 0.2), value: backendService.isKeyboardManuallyShown)
    }
}

struct TouchpadView: View {
    @EnvironmentObject var backendService: BackendService
    var hideControls: Bool = false
    
    var body: some View {
        ZStack {
            // Touchpad background
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(white: 0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Color(white: 0.2), lineWidth: 1)
                )
            
            // D-pad controls
            VStack(spacing: 55) {
                // Up chevron
                Button {
                    Task { await backendService.sendCommand("up") }
                } label: {
                    ChevronShape(direction: .up)
                        .stroke(Color(white: 0.55), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                        .frame(width: 38, height: 13)
                        .padding(20) // Increase hit area
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                
                // Left, Select, Right
                HStack(spacing: 55) {
                    Button {
                        Task { await backendService.sendCommand("left") }
                    } label: {
                        ChevronShape(direction: .left)
                            .stroke(Color(white: 0.55), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                            .frame(width: 13, height: 38)
                            .padding(20) // Increase hit area
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    
                    // Center select button (circle outline)
                    Button {
                        Task { await backendService.sendCommand("select") }
                    } label: {
                        Circle()
                            .fill(Color.clear)
                            .frame(width: 55, height: 55)
                            .overlay(
                                Circle()
                                    .stroke(Color(white: 0.55), lineWidth: 3.5)
                            )
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    
                    Button {
                        Task { await backendService.sendCommand("right") }
                    } label: {
                        ChevronShape(direction: .right)
                            .stroke(Color(white: 0.55), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                            .frame(width: 13, height: 38)
                            .padding(20) // Increase hit area
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                
                // Down chevron
                Button {
                    Task { await backendService.sendCommand("down") }
                } label: {
                    ChevronShape(direction: .down)
                        .stroke(Color(white: 0.55), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                        .frame(width: 38, height: 13)
                        .padding(20) // Increase hit area
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .opacity(hideControls ? 0 : 1)
            .animation(.easeInOut(duration: 0.2), value: hideControls)
            // Skip controls (Show when connected - pyatv doesn't reliably detect playback for all apps)
            if let state = backendService.nowPlaying?.deviceState, 
               ["Playing", "Paused", "Buffering", "Loading", "Seeking", "Idle"].contains(state) {
                
                // Skip Backward (Bottom Left)
                VStack {
                    Spacer()
                    HStack {
                        Button {
                            Task { await backendService.sendCommand("skip_backward") }
                        } label: {
                            Image(systemName: "gobackward.10")
                                .font(.system(size: 18))
                                .foregroundColor(Color(white: 0.6))
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(Color(white: 0.18).opacity(0.8)))
                        }
                        .buttonStyle(.plain)
                        .padding(.leading, 12)
                        .padding(.bottom, 12)
                        
                        Spacer()
                    }
                }
                .transition(.opacity)
                
                // Skip Forward (Bottom Right)
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button {
                            Task { await backendService.sendCommand("skip_forward") }
                        } label: {
                            Image(systemName: "goforward.10")
                                .font(.system(size: 18))
                                .foregroundColor(Color(white: 0.6))
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(Color(white: 0.18).opacity(0.8)))
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 12)
                        .padding(.bottom, 12)
                    }
                }
                .transition(.opacity)
            }
        }
        .frame(height: 320)
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }
}

// Custom chevron shape with rounded ends
struct ChevronShape: Shape {
    enum Direction {
        case up, down, left, right
    }
    
    let direction: Direction
    
    func path(in rect: CGRect) -> Path {
        var path = Path()
        
        switch direction {
        case .up:
            path.move(to: CGPoint(x: 0, y: rect.height))
            path.addLine(to: CGPoint(x: rect.width / 2, y: 0))
            path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        case .down:
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: rect.width / 2, y: rect.height))
            path.addLine(to: CGPoint(x: rect.width, y: 0))
        case .left:
            path.move(to: CGPoint(x: rect.width, y: 0))
            path.addLine(to: CGPoint(x: 0, y: rect.height / 2))
            path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        case .right:
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: rect.width, y: rect.height / 2))
            path.addLine(to: CGPoint(x: 0, y: rect.height))
        }
        
        return path
    }
}

struct BottomControlBar: View {
    @EnvironmentObject var backendService: BackendService
    
    var body: some View {
        VStack(spacing: 2) {
            // Volume controls row
            HStack(spacing: 60) {
                Button {
                    Task { await backendService.sendCommand("volume_down") }
                } label: {
                    Image(systemName: "speaker.fill")
                        .font(.system(size: 16))
                        .foregroundColor(Color(white: 0.5))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color(white: 0.15)))
                }
                .buttonStyle(.plain)
                
                Button {
                    Task { await backendService.sendCommand("volume_up") }
                } label: {
                    Image(systemName: "speaker.wave.3.fill")
                        .font(.system(size: 16))
                        .foregroundColor(Color(white: 0.5))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color(white: 0.15)))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 0)
            
            // Main control buttons row
            HStack(spacing: 0) {
                // Play/Pause button
                Button {
                    Task { await backendService.sendCommand("play_pause") }
                } label: {
                    ZStack {
                        Circle()
                            .fill(Color(white: 0.18))
                            .frame(width: 60, height: 60)
                        Image(systemName: "playpause.fill")
                            .font(.system(size: 18))
                            .foregroundColor(.white)
                    }
                }
                .buttonStyle(.plain)
                
                Spacer()
                
                // Back/Menu button (larger, centered)
                Button {
                    Task { await backendService.sendCommand("menu") }
                } label: {
                    ZStack {
                        Circle()
                            .fill(Color(white: 0.18))
                            .frame(width: 95, height: 95)
                        Image(systemName: "chevron.left")
                            .font(.system(size: 36, weight: .medium))
                            .foregroundColor(.white)
                    }
                }
                .buttonStyle(.plain)
                
                Spacer()
                
                // TV/Home button
                Button {
                    Task { await backendService.sendCommand("home") }
                } label: {
                    ZStack {
                        Circle()
                            .fill(Color(white: 0.18))
                            .frame(width: 60, height: 60)
                        Image(systemName: "tv")
                            .font(.system(size: 20))
                            .foregroundColor(.white)
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 24)
            

        }
        .padding(.bottom, 0)
        .animation(.easeInOut, value: backendService.nowPlaying?.deviceState)
    }
}

#Preview {
    RemoteView()
        .environmentObject(BackendService())
        .frame(width: 280, height: 420)
}
