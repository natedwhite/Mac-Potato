#!/usr/bin/env python3
"""
Apple TV Remote Backend Server

A lightweight HTTP server that wraps pyatv to provide REST endpoints
for controlling Apple TV devices.
"""

import asyncio
import json
import logging
import socket
from typing import Optional
from aiohttp import web
import pyatv
from pyatv.const import Protocol, DeviceModel
from pyatv.interface import AppleTV

# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

# Global state
devices: dict = {}
atv: Optional[AppleTV] = None
connected_device_name: Optional[str] = None
connected_device_address: Optional[str] = None  # IP address of connected device
pairing = None
stored_credentials: dict = {}

# File to persist credentials
CREDENTIALS_FILE = "atv_credentials.json"


def load_credentials():
    """Load saved credentials from file."""
    global stored_credentials
    try:
        with open(CREDENTIALS_FILE, "r") as f:
            stored_credentials = json.load(f)
            logger.info(f"Loaded credentials for {len(stored_credentials)} device(s)")
    except FileNotFoundError:
        stored_credentials = {}
    except json.JSONDecodeError:
        stored_credentials = {}


def save_credentials():
    """Save credentials to file."""
    with open(CREDENTIALS_FILE, "w") as f:
        json.dump(stored_credentials, f)
    logger.info("Credentials saved")


async def scan_devices(request: web.Request) -> web.Response:
    """Scan for Apple TV devices on the network."""
    global devices
    
    logger.info("Scanning for Apple TV devices...")
    found = await pyatv.scan(asyncio.get_event_loop(), timeout=5)
    
    devices = {}
    result = []
    for device in found:
        # Filter to only include actual Apple TVs
        # Check if device has a known Apple TV model (Macs show as Unknown)
        model = device.device_info.model if device.device_info else DeviceModel.Unknown
        is_apple_tv = model != DeviceModel.Unknown
        
        if not is_apple_tv:
            logger.info(f"Skipping non-Apple TV device: {device.name} (model: {model})")
            continue
            
        device_info = {
            "id": device.identifier,
            "name": device.name,
            "address": str(device.address),
            "has_credentials": device.identifier in stored_credentials
        }
        devices[device.identifier] = device
        result.append(device_info)
    
    logger.info(f"Found {len(result)} Apple TV device(s)")
    return web.json_response(result)


async def connect_device(request: web.Request) -> web.Response:
    """Connect to an Apple TV device."""
    global atv, connected_device_name, connected_device_address
    
    device_id = request.query.get("id")
    if not device_id:
        return web.json_response({"error": "Device ID required"}, status=400)
    
    if device_id not in devices:
        # Try to scan again
        await scan_devices(request)
        if device_id not in devices:
            return web.json_response({"error": "Device not found"}, status=404)
    
    config = devices[device_id]
    
    # Apply stored credentials if available
    if device_id in stored_credentials:
        for protocol, creds in stored_credentials[device_id].items():
            try:
                proto = Protocol[protocol]
                config.set_credentials(proto, creds)
                logger.info(f"Applied {protocol} credentials")
            except (KeyError, Exception) as e:
                logger.warning(f"Could not apply credentials for {protocol}: {e}")
    
    try:
        if atv:
            atv.close()
        
        atv = await pyatv.connect(config, asyncio.get_event_loop())
        logger.info(f"Connected to {config.name}")
        
        # Log supported features
        logger.info(f"Audio interface: {atv.audio}")
        logger.info(f"Power interface: {atv.power}")
        if atv.features:
            logger.info(f"Features: {atv.features.all_features()}")
            
        connected_device_name = config.name
        connected_device_address = str(config.address)  # Store IP for reachability check
        return web.json_response({"status": "connected", "name": config.name})
    except Exception as e:
        logger.error(f"Connection failed: {e}")
        return web.json_response({"error": str(e)}, status=500)


async def start_pairing(request: web.Request) -> web.Response:
    """Start the pairing process with an Apple TV."""
    global pairing
    
    device_id = request.query.get("id")
    if not device_id:
        return web.json_response({"error": "Device ID required"}, status=400)
    
    if device_id not in devices:
        return web.json_response({"error": "Device not found. Run /scan first."}, status=404)
    
    config = devices[device_id]
    
    # Log available services for debugging
    logger.info(f"Device {config.name} services: {[s.protocol.name for s in config.services]}")
    
    # Try protocols in order of preference for modern tvOS
    # MRP is best for modern features including HID injection
    protocols_to_try = [Protocol.MRP, Protocol.Companion, Protocol.AirPlay, Protocol.RAOP]
    
    for protocol in protocols_to_try:
        # Check if device supports this protocol
        if not any(s.protocol == protocol for s in config.services):
            logger.info(f"Device doesn't support {protocol.name}, skipping...")
            continue
            
        try:
            logger.info(f"Trying to pair with {protocol.name}...")
            pairing = await pyatv.pair(config, protocol, asyncio.get_event_loop())
            await pairing.begin()
            
            logger.info(f"Pairing started for {config.name} using {protocol.name}. Check Apple TV for PIN.")
            return web.json_response({
                "status": "awaiting_pin",
                "message": "Check your Apple TV for a 4-digit PIN",
                "device_id": device_id,
                "protocol": protocol.name
            })
        except Exception as e:
            logger.warning(f"Failed to start pairing with {protocol.name}: {e}")
            if pairing:
                try:
                    await pairing.close()
                except:
                    pass
                pairing = None
            continue
    
    return web.json_response({
        "error": "Could not start pairing with any supported protocol",
        "available_services": [s.protocol.name for s in config.services]
    }, status=500)



async def finish_pairing(request: web.Request) -> web.Response:
    """Complete pairing with the PIN from Apple TV."""
    global pairing, stored_credentials
    
    if not pairing:
        return web.json_response({"error": "No pairing in progress"}, status=400)
    
    pin = request.query.get("pin")
    if not pin:
        return web.json_response({"error": "PIN required"}, status=400)
    
    try:
        pairing.pin(pin)
        await pairing.finish()
        
        if pairing.has_paired:
            # Store credentials
            device_id = request.query.get("device_id") or list(devices.keys())[0]
            if device_id not in stored_credentials:
                stored_credentials[device_id] = {}
            
            creds = pairing.service.credentials
            protocol_name = pairing.service.protocol.name
            stored_credentials[device_id][protocol_name] = creds
            save_credentials()
            
            logger.info("Pairing successful!")
            await pairing.close()
            pairing = None
            return web.json_response({"status": "paired"})
        else:
            await pairing.close()
            pairing = None
            return web.json_response({"error": "Pairing failed"}, status=500)
    except Exception as e:
        logger.error(f"Pairing failed: {e}")
        if pairing:
            await pairing.close()
            pairing = None
        return web.json_response({"error": str(e)}, status=500)


async def send_command(request: web.Request) -> web.Response:
    """Send a remote control command to the Apple TV."""
    global atv
    
    if not atv:
        return web.json_response({"error": "Not connected to any device"}, status=400)
    
    command = request.match_info.get("command")
    
    # Map command names to pyatv remote control methods
    command_map = {
        "up": atv.remote_control.up,
        "down": atv.remote_control.down,
        "left": atv.remote_control.left,
        "right": atv.remote_control.right,
        "select": atv.remote_control.select,
        "menu": atv.remote_control.menu,
        "home": atv.remote_control.home,
        "play": atv.remote_control.play,
        "pause": atv.remote_control.pause,
        "play_pause": atv.remote_control.play_pause,
        "stop": atv.remote_control.stop,
        "next": atv.remote_control.next,
        "previous": atv.remote_control.previous,
        "volume_up": atv.remote_control.volume_up,
        "volume_down": atv.remote_control.volume_down,
        "top_menu": atv.remote_control.top_menu,
        # New commands
        "skip_forward": atv.remote_control.skip_forward,
        "skip_backward": atv.remote_control.skip_backward,
        "turn_off": atv.power.turn_off,
        "mute": mute_device,
    }
    
    if command not in command_map:
        return web.json_response({
            "error": f"Unknown command: {command}",
            "available": list(command_map.keys())
        }, status=400)
    
    try:
        cmd = command_map[command]
        if asyncio.iscoroutinefunction(cmd):
            await cmd()
        else:
            # Handle non-async commands (like our mute helper or checking properties)
            if callable(cmd):
                result = cmd()
                if asyncio.iscoroutine(result):
                    await result
            else:
                pass # variable access not supported yet
                
        logger.info(f"Sent command: {command}")
        return web.json_response({"status": "ok", "command": command})
    except Exception as e:
        logger.error(f"Command failed: {e}")
        return web.json_response({"error": str(e)}, status=500)


from pyatv.protocols.mrp import MrpRemoteControl, messages

# Smart mute state tracking
mute_state = {
    "is_muted": False,
    "steps_used": 30  # Default number of steps
}

async def mute_device():
    """Smart mute toggle: fades to 0, restores on second press."""
    global atv, mute_state
    if not atv:
        raise Exception("Not connected")
        
    logger.info(f"Function mute_device called. Current state: {mute_state}")
    
    if mute_state["is_muted"]:
        # UNMUTE: Restore volume by sending volume_up commands
        steps = mute_state["steps_used"]
        logger.info(f"Unmuting with {steps} volume_up commands")
        
        for i in range(steps):
            await atv.remote_control.volume_up()
            await asyncio.sleep(0.06)
        
        mute_state["is_muted"] = False
        logger.info("Unmute complete")
    else:
        # MUTE: Fade to 0 with fixed number of steps
        # Use 30 steps to ensure we reach 0 from any starting volume
        steps = 30
        mute_state["steps_used"] = steps
        
        logger.info(f"Muting with {steps} volume_down commands")
        
        for i in range(steps):
            await atv.remote_control.volume_down()
            await asyncio.sleep(0.06)
        
        mute_state["is_muted"] = True
        logger.info("Mute complete")


async def launch_app(request: web.Request) -> web.Response:
    """Launch an app on the Apple TV by bundle ID."""
    global atv
    
    app_id = request.match_info.get('app_id', '')
    if not app_id:
        return web.json_response({"error": "Missing app_id"}, status=400)
    
    if not atv:
        return web.json_response({"error": "Not connected to Apple TV"}, status=400)
    
    try:
        logger.info(f"Launching app: {app_id}")
        await atv.apps.launch_app(app_id)
        return web.json_response({"status": "ok", "launched": app_id})
    except Exception as e:
        logger.error(f"Failed to launch app {app_id}: {e}")
        return web.json_response({"error": str(e)}, status=500)


async def get_apps(request: web.Request) -> web.Response:
    """Get list of installed apps from the Apple TV."""
    global atv
    
    if not atv:
        return web.json_response({"error": "Not connected to Apple TV"}, status=400)
    
    try:
        apps = await atv.apps.app_list()
        app_list = [{"name": app.name, "identifier": app.identifier} for app in apps]
        # Sort alphabetically by name
        app_list.sort(key=lambda x: x["name"].lower())
        logger.info(f"Retrieved {len(app_list)} apps")
        return web.json_response(app_list)
    except Exception as e:
        logger.error(f"Failed to get app list: {e}")
        return web.json_response({"error": str(e)}, status=500)


async def set_keyboard_text(request: web.Request) -> web.Response:
    """Set text in the current text field on Apple TV."""
    global atv
    
    if not atv:
        return web.json_response({"error": "Not connected to Apple TV"}, status=400)
    
    try:
        data = await request.json()
        text = data.get("text", "")
        
        await atv.keyboard.text_set(text)
        logger.info(f"Set keyboard text: {text[:20]}...")
        return web.json_response({"status": "ok", "text": text})
    except Exception as e:
        logger.error(f"Failed to set keyboard text: {e}")
        return web.json_response({"error": str(e)}, status=500)


async def get_keyboard_text(request: web.Request) -> web.Response:
    """Get current text from the active text field on Apple TV."""
    global atv
    
    if not atv:
        return web.json_response({"error": "Not connected to Apple TV"}, status=400)
    
    try:
        text = await atv.keyboard.text_get()
        return web.json_response({"text": text or ""})
    except Exception as e:
        logger.error(f"Failed to get keyboard text: {e}")
        return web.json_response({"error": str(e)}, status=500)


async def get_keyboard_focus(request: web.Request) -> web.Response:
    """Check if a text field is currently focused on Apple TV."""
    global atv
    
    if not atv:
        return web.json_response({"error": "Not connected to Apple TV"}, status=400)
    
    try:
        # Touch the keyboard interface first to ensure it's active
        # This seems to help pyatv detect focus state more reliably
        try:
            _ = await atv.keyboard.text_get()
        except Exception:
            pass  # Ignore errors from text_get
        
        focus_state = atv.keyboard.text_focus_state
        # focus_state is a KeyboardFocusState enum (Focused, Unfocused, Unknown)
        state_str = str(focus_state) if focus_state else "None"
        is_focused = focus_state is not None and "Unfocused" not in state_str
        return web.json_response({"focused": is_focused, "state": state_str})
    except Exception as e:
        logger.error(f"Failed to get keyboard focus state: {e}")
        return web.json_response({"error": str(e)}, status=500)


async def get_status(request: web.Request) -> web.Response:
    """Get current connection status and now playing info."""
    global atv, connected_device_address
    
    if not atv:
        return web.json_response({
            "connected": False,
            "device": None
        })
    
    # First, do an active reachability check
    if connected_device_address:
        try:
            # Try to open a socket to Apple TV's AirPlay port (7000) with timeout
            loop = asyncio.get_event_loop()
            sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            sock.setblocking(False)
            try:
                await asyncio.wait_for(
                    loop.sock_connect(sock, (connected_device_address, 7000)),
                    timeout=2.0
                )
                sock.close()
            except (asyncio.TimeoutError, OSError, ConnectionRefusedError) as e:
                sock.close()
                logger.warning(f"Apple TV unreachable at {connected_device_address}: {type(e).__name__}")
                try:
                    atv.close()
                except Exception:
                    pass
                atv = None
                connected_device_address = None
                return web.json_response({
                    "connected": False,
                    "device": None,
                    "error": "Apple TV unreachable"
                })
        except Exception as e:
            logger.warning(f"Reachability check failed: {e}")
    
    try:
        # Use timeout to detect network issues faster
        playing = await asyncio.wait_for(atv.metadata.playing(), timeout=5.0)
        return web.json_response({
            "connected": True,
            "device": connected_device_name or "Apple TV",
            "now_playing": {
                "title": playing.title,
                "artist": playing.artist,
                "album": playing.album,
                "media_type": playing.media_type.name if playing.media_type else None,
                "device_state": playing.device_state.name if playing.device_state else None
            }
        })
    except (ConnectionResetError, ConnectionRefusedError, ConnectionAbortedError, 
            BrokenPipeError, OSError, asyncio.TimeoutError) as e:
        # Connection lost - Apple TV unreachable
        logger.warning(f"Connection lost to Apple TV: {type(e).__name__}: {e}")
        try:
            atv.close()
        except Exception:
            pass
        atv = None
        connected_device_address = None
        return web.json_response({
            "connected": False,
            "device": None,
            "error": "Connection lost"
        })
    except Exception as e:
        # Check if it's a connection-related error by examining the message
        error_str = str(e).lower()
        if any(keyword in error_str for keyword in ['connection', 'timeout', 'unreachable', 'closed', 'reset']):
            logger.warning(f"Connection error detected: {type(e).__name__}: {e}")
            try:
                atv.close()
            except Exception:
                pass
            atv = None
            connected_device_address = None
            return web.json_response({
                "connected": False,
                "device": None,
                "error": "Connection lost"
            })
        # Other errors - might still be connected
        logger.warning(f"Status check error: {type(e).__name__}: {e}")
        return web.json_response({
            "connected": True,
            "device": connected_device_name or "Apple TV",
            "now_playing": None,
            "error": str(e)
        })


async def disconnect(request: web.Request) -> web.Response:
    """Disconnect from the Apple TV."""
    global atv
    
    if atv:
        atv.close()
        atv = None
        logger.info("Disconnected from Apple TV")
    
    return web.json_response({"status": "disconnected"})


def create_app() -> web.Application:
    """Create and configure the web application."""
    app = web.Application()
    
    # Add CORS headers for local development
    async def cors_middleware(app, handler):
        async def middleware_handler(request):
            if request.method == "OPTIONS":
                response = web.Response()
            else:
                response = await handler(request)
            response.headers["Access-Control-Allow-Origin"] = "*"
            response.headers["Access-Control-Allow-Methods"] = "GET, POST, OPTIONS"
            response.headers["Access-Control-Allow-Headers"] = "Content-Type"
            return response
        return middleware_handler
    
    app.middlewares.append(cors_middleware)
    
    # Routes
    app.router.add_get("/scan", scan_devices)
    app.router.add_post("/connect", connect_device)
    app.router.add_post("/pair", start_pairing)
    app.router.add_post("/pair/finish", finish_pairing)
    app.router.add_post("/command/{command}", send_command)
    app.router.add_get("/status", get_status)
    app.router.add_post("/disconnect", disconnect)
    app.router.add_post("/launch/{app_id}", launch_app)
    app.router.add_get("/apps", get_apps)
    app.router.add_post("/keyboard/text", set_keyboard_text)
    app.router.add_get("/keyboard/text", get_keyboard_text)
    app.router.add_get("/keyboard/focus", get_keyboard_focus)
    
    return app


def main():
    """Run the server."""
    load_credentials()
    app = create_app()
    logger.info("Starting Apple TV Remote Backend on http://localhost:8765")
    web.run_app(app, host="127.0.0.1", port=8765)


if __name__ == "__main__":
    main()
