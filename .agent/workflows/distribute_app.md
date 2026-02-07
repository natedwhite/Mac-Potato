---
description: How to bundle the app for distribution
---
# How to Distribute ATV Remote

To send this app to your wife (or run it on another Mac), follow these steps:

## 1. Prepare Project (One-Time Setup)
**CRITICAL:** The backend code must be bundled inside the app.

1.  Open Xcode.
2.  Right-click on the **"ATVRemote"** folder (the yellow one) in the project navigator.
3.  Select **"Add Files to 'ATVRemote'..."**.
4.  Navigate to and select the **`backend`** folder (located in `Documents/AI Apps/ATV_Remote/backend`).
5.  **IMPORTANT:** verify these settings in the dialog:
    *   **Copy items if needed**: Checked ✅
    *   **Create folder references**: Checked ✅ (This is crucial! The folder showing blue is good)
    *   **Add to targets**: Check "ATVRemote" ✅
6.  Click **Add**.

## 2. Prerequisites on the Target Mac
The app currently relies on a specific Python installation. The target Mac **MUST** have Python 3.10 installed from python.org.

1.  Download [Python 3.10 macOS Installer](https://www.python.org/ftp/python/3.10.11/python-3.10.11-macos11.pkg)
2.  Run the installer on the target Mac.
3.  This ensures the app can find python at `/Library/Frameworks/Python.framework/Versions/3.10/bin/python3`.

## 2. Archive the App
1.  In Xcode, select **Product** > **Archive** from the menu bar.
2.  Wait for the build to complete. The **Organizer** window will appear.
3.  Select the latest archive and click **Distribute App**.

## 3. Export the App
1.  Select **Custom** (or **Copy App** if available directly).
2.  Select **Copy App** as the method.
3.  Click **Next**.
4.  Choose a location to save the app (e.g., Desktop).
5.  You will get a folder containing `ATVRemote.app`.

## 4. Send the App
1.  Zip the `ATVRemote.app` (Right-click > Compress "ATVRemote").
2.  Send the `.zip` file to your wife.
3.  Tell her to unzip it and drag `ATVRemote` to her **Applications** folder.

## 5. First Run
1.  On her Mac, she might need to **Right-click** the app and select **Open** (since it's not notarized by Apple).
2.  Click **Open** in the warning dialog.
3.  The app will take a few seconds to start up the first time to install dependencies.
