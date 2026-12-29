# ESP32 firmware integration

The user's original sketch must be extended with STA-mode Wi-Fi credentials and the cloud API contract in `../cloudflare/API.md`.

Required design:
- Keep the pump schedule and all protection decisions on the ESP32. Cloud commands are requests, never safety overrides.
- Connect ESP32 as a Wi-Fi station to the router; keep a local HTTP server on the LAN for the app.
- Every 5–10 seconds, POST actual status to `/api/device/status?deviceId=pump-01` and GET `/api/device/poll?deviceId=pump-01` with `X-Device-Token`.
- Validate remote actions against local safety state; never execute `on` if emergency/fault/interlock is active.
- Use HTTPS certificate validation. Do not disable TLS verification in production.
- Use a hardware watchdog and fail-safe output state (contactor coil OFF) during boot, brownout, watchdog reset, Wi-Fi loss, or firmware fault.

The full original sketch was supplied in chat, but this package does not silently replace it with an untested mains-motor controller. The local API endpoints expected by the app are `/api/status` (GET) and `/api/command` (POST JSON `{ "action":"on|off|auto" }`); add them to the existing WebServer handlers and keep all control logic inside `controlSystem()`.
