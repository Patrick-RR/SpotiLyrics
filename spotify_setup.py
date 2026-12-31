"""One-time Spotify login for the SpotiLyrics mod. Run it again every 6 months."""
import json
import secrets
import time
import webbrowser
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlencode, urlparse

import requests

HOST = "127.0.0.1"
PORT = 8080
REDIRECT_URI = f"http://{HOST}:{PORT}"
SCOPES = "user-read-currently-playing user-read-playback-state"


class CallbackHandler(BaseHTTPRequestHandler):
    result = None
    state = ""

    def log_message(self, format, *args):
        return

    def do_GET(self):
        params = parse_qs(urlparse(self.path).query)
        ok = params.get("state", [""])[0] == CallbackHandler.state and ("code" in params or "error" in params)
        if ok:
            CallbackHandler.result = params

        self.send_response(200 if ok else 404)
        self.send_header("Content-type", "text/plain; charset=utf-8")
        self.end_headers()
        self.wfile.write(b"Done, go back to the setup window." if ok else b"Not found")


def get_authorization_code(client_id):
    CallbackHandler.state = secrets.token_urlsafe(16)
    url = "https://accounts.spotify.com/authorize?" + urlencode({
        "client_id": client_id,
        "response_type": "code",
        "redirect_uri": REDIRECT_URI,
        "scope": SCOPES,
        "state": CallbackHandler.state,
        "show_dialog": "true",
    })

    with HTTPServer((HOST, PORT), CallbackHandler) as server:
        print("\nOpening your browser. If nothing opens, paste this link into it:\n" + url)
        webbrowser.open(url)
        while CallbackHandler.result is None:
            server.handle_request()

    if "error" in CallbackHandler.result:
        raise SystemExit("Spotify said: " + CallbackHandler.result["error"][0])
    return CallbackHandler.result["code"][0]


def get_tokens(client_id, client_secret, code):
    response = requests.post(
        "https://accounts.spotify.com/api/token",
        data={"grant_type": "authorization_code", "code": code, "redirect_uri": REDIRECT_URI},
        auth=(client_id, client_secret),
        timeout=30,
    )
    if response.status_code != 200:
        raise SystemExit(f"Failed to get the access token ({response.status_code}): {response.text}")
    return response.json()


def find_save_folder():
    """Northstar reads save files from save_data/<name of the mod's folder>."""
    mod_folder = Path(__file__).resolve().parent
    mods_folder = mod_folder.parent
    profile = mods_folder.parent

    if mods_folder.name.lower() == "mods" and ((profile / "save_data").is_dir() or (profile / "Northstar.dll").is_file()):
        return profile / "save_data" / mod_folder.name

    print("\nPaste the full path to your save_data folder")
    print("(usually ...\\Titanfall2\\R2Northstar\\save_data)")
    while True:
        save_data = Path(input("> ").strip().strip('"'))
        if save_data.name == "save_data" and save_data.parent.is_dir():
            return save_data / mod_folder.name
        print("That isn't a save_data folder, try again.")


def main():
    print("In your app on https://developer.spotify.com/dashboard, this Redirect URI must be added:")
    print(f"    {REDIRECT_URI}\n")
    client_id = input("Client ID: ").strip()
    client_secret = input("Client secret: ").strip()

    tokens = get_tokens(client_id, client_secret, get_authorization_code(client_id))

    folder = find_save_folder()
    folder.mkdir(parents=True, exist_ok=True)
    credentials = {
        "SPOTIRUI_CLIENT_ID": client_id,
        "SPOTIRUI_CLIENT_SECRET": client_secret,
        "SPOTIRUI_ACCESS_TOKEN": "Bearer " + tokens["access_token"],
        "SPOTIRUI_REFRESH_TOKEN": tokens["refresh_token"],
        "AUTHORIZED_AT": int(time.time()),
    }
    (folder / "credentials.json").write_text(json.dumps(credentials), encoding="utf-8")

    print(f"\nSaved your login to {folder}")
    print("You can launch the game now.")


if __name__ == "__main__":
    main()
