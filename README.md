# SpotiLyrics

A Titanfall 2 (Northstar) mod that shows what you're playing on Spotify, with synced lyrics, on your HUD. Play any song and the lyrics are found automatically.

- Song title, artists, time, volume and progress bar
- Time-synced lyrics that follow pausing, skipping and seeking
- Position, colours and font sizes adjustable in Mod Settings

## What you need

- Titanfall 2 with [Northstar](https://northstar.tf/)
- [drachenfruchl's `tools` mod](https://github.com/drachenfruchl/tools), version **1.0.2**
- Spotify **Premium**
- [Python 3](https://www.python.org/downloads/) (tick **Add python.exe to PATH** when installing)

## Install

### 1. Install the `tools` mod

[Download version 1.0.2](https://github.com/drachenfruchl/tools/archive/refs/tags/v1.0.2.zip), unzip it, and put the folder that contains `mod.json` into:

```
Titanfall2\R2Northstar\mods
```

### 2. Install SpotiLyrics

1. On this GitHub page, click **Code > Download ZIP** and unzip it.
2. Rename the folder to exactly `SpotiLyrics` (GitHub adds something like `-main` to the end).
3. Move it into `R2Northstar\mods`.

You should end up with:

```
R2Northstar\mods\SpotiLyrics\
├── mod.json
├── mod\scripts\vscripts\
├── RUNME.bat
├── spotify_setup.py
└── requirements.txt
```

If you have the original **SpotiRUI** or **lrcchain** mods installed, remove them, or everything shows twice.

### 3. Create a Spotify app

1. Go to the [Spotify developer dashboard](https://developer.spotify.com/dashboard) and log in with your Premium account.
2. Click **Create app** and give it any name and description.
3. Under **Redirect URIs**, add this exactly and click **Add**:
   ```
   http://127.0.0.1:8080
   ```
4. Tick **Web API**, accept the terms and save.
5. Open the app's settings and copy the **Client ID** and **Client secret**.

### 4. Log in

1. Double-click `RUNME.bat` in the `SpotiLyrics` folder.
2. Paste your Client ID, press Enter, then paste your Client secret and press Enter.
3. Your browser opens. Click **Agree**.
4. If it asks for your `save_data` folder, paste the full path, usually `...\Titanfall2\R2Northstar\save_data`.
5. Wait for **"You can launch the game now."**

### 5. Play

Start Titanfall 2 through Northstar, join a multiplayer match and play a song on Spotify.

## Settings

In game, open **Mod Settings > SpotiLyrics**.

| Setting | What it does |
|---|---|
| Seconds between Spotify checks | How often the song is checked |
| Max song title / artist list characters | Where long names get cut off |
| Lyrics offset | Positive shows lyrics earlier, negative later |
| x / y position | Where the lyrics appear |
| Lyric / instrumental color | `R G B` from 0 to 255, e.g. `255 128 0`. Use `-1 -1 -1` for random |
| Instrumental filler | Text shown during instrumental parts |
| Lyrics / instrumental font size | Text size |
| Line sync buffer | How long before the next line the typing animation finishes |

## Troubleshooting

**`RUNME.bat` says it can't find Python**
Open the `SpotiLyrics` folder in VS Code (or any terminal) and run:

```
python -m pip install -r requirements.txt
python spotify_setup.py
```

**Other problems**

| What you see | What to do |
|---|---|
| "No Spotify login found" | Run `RUNME.bat` again. The mod folder must not be renamed after logging in |
| "Spotify refused (403)" | Check the account has Premium and is the one that owns the Spotify app |
| "Spotify login expired" | Logins last 6 months. Run `RUNME.bat` again |
| "No synced lyrics for this song" | [LRCLIB](https://lrclib.net/) has no timed lyrics for that version |
| "The game can't draw these lyrics" | Non-Latin scripts (Japanese, Cyrillic and so on) aren't supported |
| Script compile error | Check which mod the error names. If it isn't SpotiLyrics, disable that mod. If it is, open an issue and paste the error |

Accented letters are shown as plain ones (é becomes e).

## Keep your login private

`R2Northstar\save_data\SpotiLyrics\credentials.json` contains your Client secret and Spotify login. Never share it or upload it anywhere.

## Credits

SpotiLyrics combines and builds on two existing mods:

- **SpotiRUI** and **lrcchain** by [@drachenfruchl](https://github.com/drachenfruchl)

It also requires [tools](https://github.com/drachenfruchl/tools) by @drachenfruchl, installed separately.
Lyrics are provided by [LRCLIB](https://lrclib.net/).
