# Garaj Hikâyesi Windows internet rooms

This Worker is separate from the web game. Use the Workers **Free** plan. It serves the health endpoint and private, random invite-code rooms; no player accounts, paid storage, domains or third-party game client are required. LAN remains direct ENet.

From this directory deploy with Wrangler using the arm's-length account authorization flow, then set `garaj/online/relay_url` to the resulting verified `wss://…workers.dev` hostname in the Windows export. Do not ship tokens or private Cloudflare account details in the game or repository. Do not deploy using a paid plan.

For local checks: `node --test worker.test.mjs`, then run `npx wrangler dev --local --port 19876` and use `godot --headless --path . -s tests/native_online_loopback.gd` from the project root. Unencrypted WebSocket URLs are permitted only in the editor and only for explicit localhost tests.

An active owner and shared invite code are required; session and player pose synchronization are transient. This first implementation does not synchronize vehicles, shared purchases, remote saves, or a public directory. Use a second independent internet connection for smoke tests against the public service before making it available to players.
