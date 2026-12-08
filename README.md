# Aziez

Aziez is a Roblox Studio plugin for storing your textures in a library you own.

Your folders and texture IDs are kept in a small server that runs on **your own machine**, so they never depend on a
Roblox place, a team-create session or an account. Open the plugin, pick a texture, and use it.

It is free to use and the source is public. If you find a bug, fix it and open a pull request here, it is very welcome.
See [Terms of use](#terms-of-use) for what you may and may not do with it.

## Features

- **Folders and textures**: organize textures in nested folders, with custom folder colors.
- **Search**: filter the whole library by name as you type.
- **Click to copy**: clicking a texture copies its asset id to your clipboard.
- **Apply to selection** (optional): apply the clicked texture straight to the selected objects.
  Works on `MeshPart`, `BasePart` (all faces), `Decal`, `Texture`, `ImageLabel`, `ImageButton` and `SurfaceAppearance`.
- **Flipbooks**: save sprite sheets (`COLSxROWS` grid and sheet resolution) and see them animate in the library.
- **Meshes tab**: select a model or `MeshPart` in the Explorer and press **Store Selection**. It is serialized,
  compressed (Zstd), encrypted and sent to your local server. Click a stored model to preview it in a rotating 3D
  viewport (drag to rotate, scroll to zoom) and insert it back into the Workspace in front of the camera.
- **Resizable window**: drag it, resize it, maximize it (double-click the title bar) or collapse it. The interface
  scales with the window, so everything stays readable when it is small or big.
- **Themeable**: change the accent, panel, button, text and background colors, and the animation speed, in Settings.
- **Background image**: set any image asset id as the window background, choose its transparency, and optionally
  play it as a flipbook (grid, sheet size and speed).
- **Moving background effects**: a soft drifting light and a few floating dots (can be turned off in Settings).
- **Settings that stick**: all settings are saved in `~/Aziez/settings.json` on your own PC, next to your library.

## Repository layout

| Path | What it is |
| --- | --- |
| `Client/Aziez.rbxmx` | The plugin, ready to install. |
| `Client/src/` | The same plugin as readable `.lua` files (the interface itself only exists in the `.rbxmx`). |
| `Client/Icons/` | The tab icons, written in HTML/CSS and exported to PNG. |
| `Server/server.py` | The local library server (FastAPI). |

## Install

### 1. The server

You need Python 3.9 or newer.

```
pip install fastapi uvicorn
python Server/server.py
```

The server listens on `http://127.0.0.1:5749` (only your own computer can reach it) and keeps your library in
`~/Aziez/library.json` (on Windows: `C:\Users\<you>\Aziez\library.json`). Set the `AZIEZ_DATA` environment variable to
store it somewhere else. Stored models (encrypted) live next to it in `meshes.json`, and your plugin settings in
`settings.json`. Back these files up and you have backed up everything.

Keep the server running while you use the plugin.

### 2. The plugin

Copy `Client/Aziez.rbxmx` into your Roblox plugins folder, then restart Studio:

- Windows: `%LOCALAPPDATA%\Roblox\Plugins`
- macOS: `~/Documents/Roblox/Plugins`

Or in Studio: open `Client/Aziez.rbxmx`, right-click the `Aziez` model and choose **Save as Local Plugin**.

An **Aziez** button appears in the Plugins tab. The first time it talks to the server, Studio asks for permission to
use HTTP requests for `127.0.0.1`: allow it.

## Using it

1. Click the **Aziez** button to open the window.
2. Press the **+** card to create a folder or add a texture (name, asset id, and optionally a flipbook grid).
3. Click a texture to copy its id. Right-click a card to delete it.
4. Open **Settings** (the last icon in the side bar) to turn on *Apply to selection*, change colors, set a background
   image and more. Changes are saved automatically.

On Linux, copying needs one of `wl-clipboard`, `xclip` or `xsel` installed.

## About stored models

Models are encrypted with a key that ships inside the plugin. That keeps them unreadable on disk and detects a
damaged file, but it is obfuscation: anyone who has the plugin can decrypt them. Do not treat it as protection for
anything secret. Mesh and texture ids inside a model stay Roblox asset references, so a model only renders for
accounts that can use those assets.

## Troubleshooting

- **"Can't reach the Aziez server"**: the server is not running, or Studio has HTTP requests blocked for the plugin.
- **Settings are not saved**: the server must be running. Without it, settings are kept inside Studio only and are
  copied to your Aziez folder the next time the server is on (the plugin warns you in the Output window).
- **The window is off screen**: close it and open it again from the toolbar button, or double-click its title bar.

## Terms of use

Aziez is made by **Zynqt** and is © Zynqt, all rights reserved except for what is allowed below.

You are allowed to:

- Use the plugin for free, for personal or commercial Roblox projects.
- Read the code, learn from it, and contribute fixes through pull requests.

You are **not** allowed to:

- Say or imply that you made Aziez, or present it (or a modified copy) as your own work. Keep the credit to Zynqt.
- Sell, resell, rent, or charge for Aziez or any modified copy of it, alone or bundled in a paid product, group,
  game pass or marketplace listing.
- Re-upload it to the Creator Store or anywhere else as your own, with or without changes.

If you share a copy or a modified version for free, keep this notice and link back to this repository.
The plugin is provided as is, without warranty of any kind.
