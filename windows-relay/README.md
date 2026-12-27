# Save Garage Windows Upload Relay

A tiny background helper for your Windows PC. It lets the Save Garage iPhone app upload edited GTA VI saves to Xbox Cloud.

Downloading and editing saves stay on the iPhone. Xbox Cloud only accepts uploads that are signed in through the Windows Xbox app, so **Send to Xbox** sends those writes through this relay on your home network.

Nothing is installed: it is plain Windows PowerShell 5.1, which comes with Windows 10 and 11. It does not need Administrator rights.

## Setup

1. Copy this `windows-relay` folder to the PC. Keep these four files together:
   - `Start-SaveGarage-Relay.bat`
   - `SaveGarageRelay.ps1`
   - `launch_xbox_app_broker.ps1`
   - `native_storage_broker.ps1`
2. Make sure the **Xbox app** is installed and signed in to the **same Xbox account** you use in the iPhone app. Then double-click `Start-SaveGarage-Relay.bat`. If Windows Firewall asks, allow access on **Private networks**.
3. The window shows an address such as `192.168.1.42` and a 6-digit **PIN**. In the iPhone app, open the **Xbox Cloud** tab, and in **Windows Upload Relay** enter that IP, port `8787`, and the PIN. Turn on **Use relay for Send to Xbox**, then tap **Test & Save**.

Leave the relay window open while you send saves. The PIN is kept in `%LOCALAPPDATA%\SaveGarageRelay\pin.txt`, so it stays the same after a reboot.

## Options

```
powershell -NoProfile -ExecutionPolicy Bypass -File SaveGarageRelay.ps1 -Port 8788 -Pin 123456
```

## What it does

- `GET /health` reports that the relay is running. It needs no PIN. If the request includes `X-Relay-Pin`, the reply also says whether that PIN is correct.
- `POST /v1/broker/start`, `POST /v1/broker/exchange` and `POST /v1/broker/close` need the `X-Relay-Pin` header. They start the same Xbox app broker that Save Garage uses on Windows and pass it the same commands. The broker itself only signs and sends requests for this account's GTA VI Title Hub entry and GTA VI Connected Storage.

The relay listens on your local network only. Do not forward port 8787 on your router.
