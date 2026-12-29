# Cloudflare setup (Free plan)

1. Create a Cloudflare D1 database named `pump-smart-control`.
2. Run `schema.sql` in the D1 console.
3. Replace `REPLACE_WITH_D1_DATABASE_ID` in `wrangler.toml`.
4. Install Wrangler locally (`npm install -g wrangler`) and authenticate (`wrangler login`).
5. From this folder run `wrangler secret put APP_TOKEN` and enter a long random secret; then run `wrangler secret put DEVICE_TOKEN` and enter a different long random secret.
6. Deploy with `wrangler deploy`.
7. In the Android app, set the Worker URL and APP_TOKEN. In ESP32 firmware, set the Worker URL and DEVICE_TOKEN.

This implementation uses ordinary HTTPS polling (not a permanently open WebSocket), so the ESP32 initiates outbound TLS connections and no router port-forwarding is needed. Tune polling to a modest interval (e.g. 5–10 seconds) to conserve resources and stay within free quotas. Cloudflare Free currently documents 100,000 Worker requests/day and D1 free allowances of 5 million rows read/day and 100,000 rows written/day; limits can change and requests stop/fail when quotas are exceeded. Sources: Cloudflare Workers limits and D1 pricing docs.
