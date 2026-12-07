# Garaj multiplayer service

This service identifies guests by a random, revocable bearer token, **not** by their display name. The name need not be unique. The browser stores the token for up to 90 days; clearing storage or using another device means a new identity. Guest-owned save slots persist in SQLite, but there is no account/email/password recovery or sync across independent devices. Room passwords are separate from guest identities and are stored as salted scrypt hashes in memory. Rooms, live player state and shared room inventory are ephemeral and disappear when the owner leaves (including after 45 seconds offline) or the server restarts. Save slots are separate from and cannot modify live room economies.

## Local run

```sh
cd server
python -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt
./run.sh
```

Use a second terminal to run `python -m unittest -v test_integration` (point `GARAGE_TEST_URL` to your server if different). The test creates disposable guests and an isolated live room; run against a development instance.

## Deployment

Set `GARAGE_HOST=0.0.0.0` for hosting, `PORT` to the platform port, `GARAGE_DB` to a file on a persistent volume, and optionally `GARAGE_ORIGINS` to the exact production game URL origin and permitted local development origins (comma-separated). Keep one worker/replica until live room state moves to a shared store. Require HTTPS/WSS in production. The websocket upgrade and HTTP routes must reach the same instance. For a same-origin deployment, set `GARAGE_STATIC_DIR` to the exported web game folder containing `index.html`. Static mount comes last; it does not shadow the APIs. For separately hosted GitHub Pages/static exports, put the HTTPS backend URL in the game and add the exact Pages origin to `GARAGE_ORIGINS`. GitHub Pages cannot run the Python server.

Example (executed within `server/`):

```sh
docker build -t garaj-backend .
docker volume create garaj-data
docker run --rm -p 8000:8000 -v garaj-data:/data -e GARAGE_ORIGINS=https://your-game.example garaj-backend
```

The default local startup binds only to loopback. Keep reverse proxy access logs free of sensitive Authorization headers and websocket query strings (which contain one-use 20-second socket tickets). Server access logging is disabled by default. Disable log scraping or protect reverse proxy logs accordingly. Apply upstream request body and rate limits for public deployment.

## API summary

JSON HTTP mutations use `Authorization: Bearer <token>`. Health, catalog and room directory are public.

- POST `/api/auth/guest`: `{"username":"Guest"}` → `{token,user}`; GET `/api/auth/me` → `{user}`; POST `/api/auth/logout` revokes the session.
- GET/POST `/api/saves`; PUT/DELETE `/api/saves/{id}`. Save payload keys: `name,state,play_seconds,car_count,garage_value,money`; maximum 30 slots.
- GET/POST `/api/rooms`: creation uses `name,mode,map,limit,password`. Modes free/economy/competitive, map showroom, 2–8 players. Directory omits IPs, room password and member list.
- GET `/api/rooms/{id}`; POST to `/api/rooms/{id}/join` (password), `leave`, `kick` (user_id), `limit` (limit), `start`, `close`, or `ticket`.
- Websocket `/ws/{id}?ticket=...`: one-use ticket obtained via POST. Reconnect using a new ticket within 45 seconds; an existing in-room membership is retained. Rejoining a started room is only possible if already a member. A room's owner can kick, change limit, start or close it; they do not run the authoritative server on their browser.
- Send `pose` (x,y,z,yaw,avatar,animation), `buy/sell/inspect` (car_id), `vehicle_enter/vehicle_exit/vehicle_pose` (car_id; pose uses the same coordinates), or `ping` (nonce). Economy mutations apply actual catalog prices and are atomic on the event loop. Vehicle pose messages only modify jointly owned cars and only come from the current authorized driver; general movement sanity bounds and update rate limiting are applied. This is not server-side physics simulation or anti-cheat.
