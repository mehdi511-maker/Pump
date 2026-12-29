# API contract for ESP32 firmware

Device requests must include `X-Device-Token: <DEVICE_TOKEN>` and use `?deviceId=pump-01`.

- `POST /api/device/status?deviceId=pump-01` JSON example:
  `{"pumpOn":true,"currentA":12.4,"mode":"auto","fault":"none","rtc":"2026-12-29T10:00:00"}`
- `GET /api/device/poll?deviceId=pump-01` returns `{"command":"on"}` or `{"command":null}`. A command is consumed once.

App requests must include `Authorization: Bearer <APP_TOKEN>`.
- `GET /api/status?deviceId=pump-01`
- `POST /api/command?deviceId=pump-01` JSON `{"action":"on"}`, `off`, or `auto`.

Do not accept a remote `on` command unless all local safety interlocks are healthy. The firmware must reject stale/replayed commands, enforce local overcurrent and sensor-fault protections, and report actual relay/contactor state rather than requested state.
