#!/usr/bin/env python3
"""
Apple TV Remote Backend Server

A lightweight HTTP server that wraps pyatv to provide REST endpoints
for controlling Apple TV devices.
"""

import asyncio
import json
import logging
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
    global atv, connected_device_name
    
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
        connected_device_name = config.name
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
    # Companion is what iOS Control Center uses
    protocols_to_try = [Protocol.Companion, Protocol.AirPlay, Protocol.RAOP]
    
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
    }
    
    if command not in command_map:
        return web.json_response({
            "error": f"Unknown command: {command}",
            "available": list(command_map.keys())
        }, status=400)
    
    try:
        await command_map[command]()
        logger.info(f"Sent command: {command}")
        return web.json_response({"status": "ok", "command": command})
    except Exception as e:
        logger.error(f"Command failed: {e}")
        return web.json_response({"error": str(e)}, status=500)


async def get_status(request: web.Request) -> web.Response:
    """Get current connection status and now playing info."""
    global atv
    
    if not atv:
        return web.json_response({
            "connected": False,
            "device": None
        })
    
    try:
        playing = await atv.metadata.playing()
        return web.json_response({
            "connected": True,
            "device": connected_device_name or "Apple TV",
            "now_playing": {
                "title": playing.title,
                "artist": playing.artist,
                "album": playing.album,
                "media_type": str(playing.media_type),
                "device_state": str(playing.device_state)
            }
        })
    except Exception as e:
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
    
    return app


def main():
    """Run the server."""
    load_credentials()
    app = create_app()
    logger.info("Starting Apple TV Remote Backend on http://localhost:8765")
    web.run_app(app, host="127.0.0.1", port=8765)


if __name__ == "__main__":
    main()
