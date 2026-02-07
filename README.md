# Mac Potato 🥔

A sleek native macOS remote control for Apple TV, built with SwiftUI and powered by [pyatv](https://github.com/postlund/pyatv).

## Features

- **Full Remote Control**: Touchpad navigation, D-pad, volume controls, play/pause, and more
- **App Launcher**: Quick access to your favorite Apple TV apps
- **Keyboard Input**: Automatically detects text fields and provides a keyboard input bar
- **Multi-Device Support**: Discover, pair, and switch between multiple Apple TVs
- **Auto-Connect**: Remembers your last connected device

## Requirements

- macOS 13.0 or later
- Python 3.9+ (for the backend)
- An Apple TV on the same network

## Installation

### From Release (Recommended)
1. Download the latest release from the [Releases](../../releases) page
2. Move `Mac Potato.app` to your Applications folder
3. Launch the app
   
  a. Try to open it like normal

  b. Go to Settings>Privacy & Security

  c. Scroll to the bottom

  d. Press "Open Anyway"


### Building from Source

1. Clone the repository:
   ```bash
   git clone https://github.com/YOUR_USERNAME/mac-potato.git
   cd mac-potato
   ```

2. Open `ATVRemote/ATVRemote.xcodeproj` in Xcode

3. Build and run (⌘+R)

The app will automatically:
- Find Python on your system
- Create a virtual environment in `~/Library/Application Support/Mac Potato/`
- Install required Python dependencies (pyatv)

## Usage

1. Launch Mac Potato
2. The app will scan for Apple TVs on your network
3. Click on a device to pair (you'll enter a PIN shown on your TV)
4. Use the touchpad, buttons, or keyboard to control your Apple TV

## Architecture

- **Frontend**: Native macOS SwiftUI app
- **Backend**: Python server using [pyatv](https://github.com/postlund/pyatv) library
- Communication via local HTTP REST API

## Third-Party Licenses

This project uses the following open-source software:

### pyatv
- **License**: MIT License
- **Copyright**: Copyright (c) Pierre Ståhl
- **Repository**: https://github.com/postlund/pyatv

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## Acknowledgments

- [pyatv](https://github.com/postlund/pyatv) - Python library for controlling Apple TV
- Apple for making such a great streaming device
