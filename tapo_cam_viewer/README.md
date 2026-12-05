# Tapo Cam Viewer (Windows PC + Android TV)

Cross-platform Flutter app for live monitoring and ONVIF PTZ control of **TP-Link Tapo C210** and **Tapo C212** IP cameras over your local Wi-Fi / LAN.

## Features
- **Live Monitoring:** Single camera 2K HD (`stream1`) + Side-by-side 2-camera grid (`stream2` SD smooth or `stream1` HD).
- **Low-Latency RTSP over TCP:** Powered by `media_kit` (`libmpv`) with automatic reconnect if Wi-Fi drops.
- **ONVIF PTZ Control (Port `2020`):**
  - Pan Left / Right & Tilt Up / Down (hold-to-move on PC, step-nudge on Android TV remote)
  - Motor speed selector (Slow / Medium / Fast)
  - Saved Presets: fetch presets from Tapo, jump to preset with 1 click, or save new presets
  - Built-in WS-Security SHA-1 `PasswordDigest` + automatic camera clock offset sync
- **LAN Auto-Discovery:** Scans local Wi-Fi via ONVIF WS-Discovery (`239.255.255.250:3702`).
- **PC & Android TV Native Navigation:**
  - **Windows PC:** Mouse + Keyboard shortcuts (`W/A/S/D` to move PTZ, `M` mute, `H` HD/SD toggle, `F` fullscreen, `Esc` back).
  - **Android TV:** Leanback home screen banner (`LEANBACK_LAUNCHER`), glowing cyan D-Pad focus highlights, and TV remote OK/Select support.

---

## Step 1: Enable RTSP & ONVIF on Tapo C210 / C212
1. Open the **TP-Link Tapo** mobile app.
2. Select your **Tapo C210** or **Tapo C212** → **Settings (gear icon)** → **Advanced Settings** → **Camera Account**.
3. Create a local **Username** and **Password** (note: this is separate from your TP-Link cloud login).
4. Note each camera's local IP address under **Device Info** (recommended: set a static DHCP reservation in your router so the IP never changes).

---

## Step 2: Auto-Build Windows `.exe` & Android TV `.apk` via GitHub Actions (No Local SDK Needed!)
1. Create a new repository on [GitHub](https://github.com/new) (private or public).
2. Upload/push all files from this folder to the `main` branch.
3. Open the **Actions** tab in your GitHub repository — the workflow **Build Windows PC & Android TV Apps** starts automatically (or click **Run workflow** manually).
4. Once finished (~5–8 minutes), scroll down to **Artifacts** on the workflow run page and download:
   - **`TapoCamViewer-Windows-x64`** → Unzip on your Windows PC and double-click `tapo_cam_viewer.exe`.
   - **`TapoCamViewer-AndroidTV-APK`** → Transfer `TapoCamViewer-AndroidTV.apk` to your Android TV (via USB drive or the *Send Files to TV* app) and install it!

---

## Optional: Building Locally (If Flutter is Installed)
```powershell
.\setup_platforms.ps1
flutter run -d windows
flutter build apk --release
```
