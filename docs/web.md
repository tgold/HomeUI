# HomeUI in the browser

The web build runs Main.qml in each browser. The Pi serves files and proxies
openHAB through Node.js. The native panel keeps running independently.
The browser polls item names and states every two seconds after each response.
The LIVE indicator refers to event streaming and stays amber. History uses the
openHAB persistence endpoint. MQTT, direct InfluxDB, Sonos, camera feeds,
Grafana and power controls are unsupported. Some tiles still show placeholders
or configured example values.

## Build on Windows

Install CMake, Ninja, Qt 6.12.0 for the host and wasm_singlethread, and activate
Emscripten 5.0.5. Run from the repository root in PowerShell.

~~~powershell
./scripts/build-web.ps1 -QtHost D:/dev/Qt/6.12.0/msvc2022_64 -QtWasm build-web/qt -Emsdk build-web/emsdk
node --test tests/web.test.mjs
~~~

The tests use Node 24 or 22.18+ and a mock openHAB endpoint.
Use -PackageOnly to reuse a compiled build. The archive excludes the dashboard
and credentials. To preview locally without Docker, run the following and visit
http://localhost:8088/ in a WebGL-enabled browser. Stop with Ctrl+C.

~~~powershell
$env:HOMEUI_CONFIG = "config/dashboard.json"
$env:WEB_ROOT = "build-web/package/public"
node web/server.mjs
~~~

## Install on the Pi

Copy build-web/homeui-web.tar.gz to the Pi. With Docker Compose installed
and a readable /etc/homeui/dashboard.json from the native installation, run

~~~sh
mkdir -p ~/homeui-web
tar -xzf homeui-web.tar.gz -C ~/homeui-web
cd ~/homeui-web
~~~

Create a private .env file in that directory. Use the actual Pi LAN address
for both address fields. The example uses a placeholder Pi address.

~~~dotenv
HOMEUI_BIND_IP=192.168.0.123
HOMEUI_HOST=192.168.0.123:8088
HOMEUI_OPENHAB_URL=http://192.168.0.95:8080
HOMEUI_COMMANDS=off
~~~

Add HOMEUI_OPENHAB_TOKEN if required. Run chmod 600 .env and then
docker compose up -d --build. Open http://192.168.0.123:8088/ with the
configured address. Refresh the browser to reload the mounted configuration.
Repeat extraction and the Compose command to update. Use docker compose down
in the same directory to remove the web service.

Without settings the service binds to loopback, with no upstream or commands.
There is no login or TLS. Limit access to trusted clients. Anyone who can reach
the service can read item states and history, and with HOMEUI_COMMANDS=on
they can command any item accessible to the proxy. The server removes known
credential fields and remote URLs from dashboard JSON. Review custom fields
before sharing. Keep secrets out of labels, custom values and item states.
