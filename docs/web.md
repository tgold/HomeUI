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

The Pi builds the Docker image from the precompiled WebAssembly files.
The native `build-gcc/homeui` executable is only for the touchscreen.
Copy `build-web/homeui-web.tar.gz` to the Pi's home directory. With Docker Compose installed
and a readable dashboard JSON file, run

~~~sh
mkdir -p ~/homeui-web
tar -xzf ~/homeui-web.tar.gz -C ~/homeui-web
cd ~/homeui-web
~~~

Create a private .env file in that directory. Use the actual Pi LAN address
for both address fields. The example uses a placeholder Pi address.
By default Compose mounts the native panel's `/etc/homeui/dashboard.json`.
For a web-only installation, run `realpath ~/HomeUI/config/dashboard.json`
on the Pi and add `HOMEUI_DASHBOARD_PATH=/absolute/path/to/dashboard.json`
to .env using the printed path. Verify that the path is a regular file
with `ls -ld`. Older deployments may have created a directory there.

~~~dotenv
HOMEUI_BIND_IP=192.168.0.123
HOMEUI_HOST=192.168.0.123:8088
HOMEUI_OPENHAB_URL=http://192.168.0.95:8080
HOMEUI_COMMANDS=off
~~~

Add HOMEUI_OPENHAB_TOKEN if required. Build and start the container on the Pi.

~~~sh
chmod 600 .env
docker compose config --quiet &&
docker compose up -d --build
docker compose ps
~~~

Open http://192.168.0.123:8088/ with the
configured address. Refresh the browser to reload the mounted configuration.
Repeat extraction and the Compose command to update. Use docker compose down
in the same directory to remove the web service.

Without settings the service binds to loopback, with no upstream or commands.
There is no login or TLS. Limit access to trusted clients. Anyone who can reach
the service can read item states and history, and with HOMEUI_COMMANDS=on
they can command any item accessible to the proxy. The server removes known
credential fields and remote URLs from dashboard JSON. Review custom fields
before sharing. Keep secrets out of labels, custom values and item states.

## Dashboard config error

Open `/dashboard.json` on the same host and port as the dashboard.
If you see JSON with a pages array, refresh the dashboard tab. On older
builds the Reload config button only rereads a browser-local file.
If the endpoint fails, check the mount from the Pi in ~/homeui-web.

~~~sh
docker compose exec dashboard ls -ld /config/dashboard.json
docker compose logs --tail 20 dashboard
~~~

If the mount is missing, a directory or unreadable, point HOMEUI_DASHBOARD_PATH
at a readable JSON file in .env and run `docker compose up -d --force-recreate`.
After replacing the package, include `--build` to update the server and browser files.
