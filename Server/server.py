"""Aziez local server: stores folders and textures in a JSON file on this PC."""
import json
import os
import shutil
import subprocess
import sys
import threading
import time
import uuid
from pathlib import Path
from typing import Optional, Union

import uvicorn
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, StrictBool

HOST, PORT = "127.0.0.1", 5749
DATA_FILE = Path(os.environ.get("AZIEZ_DATA", Path.home() / "Aziez" / "library.json"))
# Encrypted mesh/model payloads live beside the library so listing the library stays light.
BLOB_FILE = DATA_FILE.with_name("meshes.json")
# The plugin's settings (colors, background image, toggles) live next to the library, on your own PC.
SETTINGS_FILE = DATA_FILE.with_name("settings.json")
MAX_SETTINGS = 200  # keys
MAX_SETTING_TEXT = 500  # characters in one text value
MAX_BLOB_CHARS = 12 * 1024 * 1024  # base64 characters of one stored model

app = FastAPI(title="Aziez")
lock = threading.Lock()


# ---------- storage ----------
def load() -> dict:
    library = {"folders": [], "textures": [], "meshes": []}
    if DATA_FILE.exists():
        with DATA_FILE.open("r", encoding="utf-8") as f:
            library.update(json.load(f))
    return library


def write_json(path: Path, data, indent: Optional[int]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    with tmp.open("w", encoding="utf-8") as f:
        json.dump(data, f, indent=indent, ensure_ascii=False, separators=None if indent else (",", ":"))
    tmp.replace(path)  # atomic: a crash never leaves a half-written file


def save(library: dict) -> None:
    write_json(DATA_FILE, library, 2)


def load_settings() -> Optional[dict]:
    """The saved plugin settings, or None when nothing was ever saved."""
    if not SETTINGS_FILE.exists():
        return None
    with SETTINGS_FILE.open("r", encoding="utf-8") as f:
        return json.load(f)


def load_blobs() -> dict:
    if not BLOB_FILE.exists():
        return {}
    with BLOB_FILE.open("r", encoding="utf-8") as f:
        return json.load(f)


def save_blobs(blobs: dict) -> None:
    write_json(BLOB_FILE, blobs, None)  # compact: the payloads are already base64


def new_id() -> str:
    return uuid.uuid4().hex[:12]


def find(items: list, item_id: str) -> dict:
    for item in items:
        if item["id"] == item_id:
            return item
    raise HTTPException(404, "Not found")


def require_folder(library: dict, folder_id: Optional[str]) -> None:
    if folder_id is not None:
        find(library["folders"], folder_id)


def write_windows_clipboard(text: str) -> None:
    """Puts `text` on the Windows clipboard through the Win32 API (no helper program needed)."""
    import ctypes
    from ctypes import wintypes

    CF_UNICODETEXT, GMEM_MOVEABLE = 13, 0x0002
    user32, kernel32 = ctypes.windll.user32, ctypes.windll.kernel32
    user32.OpenClipboard.argtypes, user32.OpenClipboard.restype = [wintypes.HWND], wintypes.BOOL
    user32.SetClipboardData.argtypes = [wintypes.UINT, wintypes.HANDLE]
    user32.SetClipboardData.restype = wintypes.HANDLE
    kernel32.GlobalAlloc.argtypes, kernel32.GlobalAlloc.restype = [wintypes.UINT, ctypes.c_size_t], wintypes.HGLOBAL
    kernel32.GlobalLock.argtypes, kernel32.GlobalLock.restype = [wintypes.HGLOBAL], wintypes.LPVOID
    kernel32.GlobalUnlock.argtypes = [wintypes.HGLOBAL]
    kernel32.GlobalFree.argtypes = [wintypes.HGLOBAL]

    data = text.encode("utf-16-le") + b"\x00\x00"
    for _ in range(20):  # another program may hold the clipboard for a moment
        if user32.OpenClipboard(None):
            break
        time.sleep(0.05)
    else:
        raise OSError("the clipboard is busy")
    try:
        user32.EmptyClipboard()
        handle = kernel32.GlobalAlloc(GMEM_MOVEABLE, len(data))
        if not handle:
            raise OSError("out of memory")
        pointer = kernel32.GlobalLock(handle)
        ctypes.memmove(pointer, data, len(data))
        kernel32.GlobalUnlock(handle)
        if not user32.SetClipboardData(CF_UNICODETEXT, handle):
            kernel32.GlobalFree(handle)
            raise OSError("Windows refused the clipboard data")
    finally:
        user32.CloseClipboard()


def clipboard_command() -> Optional[list]:
    """The system tool that writes stdin to the clipboard, or None if this machine has none."""
    if sys.platform == "darwin":
        return ["pbcopy"]
    for command in (["wl-copy"], ["xclip", "-selection", "clipboard"], ["xsel", "--clipboard", "--input"]):
        if shutil.which(command[0]):
            return command
    return None


def descendants(library: dict, folder_id: str) -> set:
    found = {folder_id}
    grew = True
    while grew:
        grew = False
        for folder in library["folders"]:
            if folder["parent"] in found and folder["id"] not in found:
                found.add(folder["id"])
                grew = True
    return found


# ---------- models ----------
class FolderIn(BaseModel):
    name: str
    parent: Optional[str] = None
    color: Optional[str] = None  # "#RRGGBB"


class FolderPatch(BaseModel):
    name: Optional[str] = None
    parent: Optional[str] = None
    color: Optional[str] = None
    move: bool = False  # set true to apply `parent` (null = move to root)


class TextureIn(BaseModel):
    name: str
    assetId: str
    folder: Optional[str] = None
    tags: list[str] = []
    flipbook: Optional[str] = None  # "COLSxROWS" sprite sheet grid
    resolution: Optional[str] = None  # sheet size in pixels, "WxH"


class MeshIn(BaseModel):
    name: str
    data: str  # the client's encrypted, compressed model (base64); the server never reads it
    kind: str = "Model"  # "Mesh" for a single MeshPart, "Model" otherwise
    parts: int = 1
    bytes: int = 0  # size before compression, for display


class SettingsIn(BaseModel):
    values: dict[str, Union[StrictBool, float, str]]  # name -> toggle, number or text


class ClipboardIn(BaseModel):
    text: str  # an asset id: digits only, so no other program can use this to fill your clipboard


class TexturePatch(BaseModel):
    name: Optional[str] = None
    assetId: Optional[str] = None
    folder: Optional[str] = None
    move: bool = False
    tags: Optional[list[str]] = None
    flipbook: Optional[str] = None
    resolution: Optional[str] = None


# ---------- routes ----------
@app.get("/ping")
def ping():
    return {"status": "ok", "file": str(DATA_FILE)}


@app.post("/clipboard")
def copy_to_clipboard(body: ClipboardIn):
    text = body.text.strip()
    if not text.isascii() or not text.isdigit() or len(text) > 20:
        raise HTTPException(400, "Only asset ids can be copied")
    command = None if sys.platform == "win32" else clipboard_command()
    if sys.platform != "win32" and command is None:
        raise HTTPException(501, "No clipboard tool found (on Linux install wl-clipboard, xclip or xsel)")
    try:
        if sys.platform == "win32":
            write_windows_clipboard(text)
        else:
            subprocess.run(command, input=text.encode("ascii"), check=True, timeout=5)
    except (subprocess.SubprocessError, OSError) as error:
        raise HTTPException(500, f"Could not write to the clipboard: {error}")
    return {"success": True, "copied": text}


@app.get("/library")
def get_library():
    with lock:
        return load()


@app.post("/folders")
def create_folder(body: FolderIn):
    with lock:
        library = load()
        require_folder(library, body.parent)
        folder = {
            "id": new_id(),
            "name": body.name.strip() or "Folder",
            "parent": body.parent,
            "color": body.color,
        }
        library["folders"].append(folder)
        save(library)
        return folder


@app.patch("/folders/{folder_id}")
def update_folder(folder_id: str, body: FolderPatch):
    with lock:
        library = load()
        folder = find(library["folders"], folder_id)
        if body.name is not None:
            folder["name"] = body.name.strip() or folder["name"]
        if body.color is not None:
            folder["color"] = body.color
        if body.move:
            require_folder(library, body.parent)
            if body.parent in descendants(library, folder_id):
                raise HTTPException(400, "Cannot move a folder into itself")
            folder["parent"] = body.parent
        save(library)
        return folder


@app.delete("/folders/{folder_id}")
def delete_folder(folder_id: str):
    with lock:
        library = load()
        find(library["folders"], folder_id)
        doomed = descendants(library, folder_id)
        library["folders"] = [f for f in library["folders"] if f["id"] not in doomed]
        library["textures"] = [t for t in library["textures"] if t["folder"] not in doomed]
        save(library)
        return {"success": True}


@app.post("/textures")
def create_texture(body: TextureIn):
    asset_id = "".join(c for c in body.assetId if c.isdigit())
    if not asset_id:
        raise HTTPException(400, "Invalid asset id")
    with lock:
        library = load()
        require_folder(library, body.folder)
        texture = {
            "id": new_id(),
            "name": body.name.strip() or f"Texture {asset_id}",
            "assetId": asset_id,
            "folder": body.folder,
            "tags": body.tags,
            "flipbook": body.flipbook,
            "resolution": body.resolution,
            "created": int(time.time()),
        }
        library["textures"].append(texture)
        save(library)
        return texture


@app.patch("/textures/{texture_id}")
def update_texture(texture_id: str, body: TexturePatch):
    with lock:
        library = load()
        texture = find(library["textures"], texture_id)
        if body.name is not None:
            texture["name"] = body.name.strip() or texture["name"]
        if body.assetId is not None:
            digits = "".join(c for c in body.assetId if c.isdigit())
            if not digits:
                raise HTTPException(400, "Invalid asset id")
            texture["assetId"] = digits
        if body.tags is not None:
            texture["tags"] = body.tags
        if body.flipbook is not None:
            texture["flipbook"] = body.flipbook
        if body.resolution is not None:
            texture["resolution"] = body.resolution
        if body.move:
            require_folder(library, body.folder)
            texture["folder"] = body.folder
        save(library)
        return texture


@app.delete("/textures/{texture_id}")
def delete_texture(texture_id: str):
    with lock:
        library = load()
        texture = find(library["textures"], texture_id)
        library["textures"].remove(texture)
        save(library)
        return {"success": True}


@app.get("/settings")
def get_settings():
    with lock:
        values = load_settings()
        return {"exists": values is not None, "values": values or {}}


@app.put("/settings")
def put_settings(body: SettingsIn):
    if len(body.values) > MAX_SETTINGS:
        raise HTTPException(400, "Too many settings")
    for name, value in body.values.items():
        if len(name) > 64 or (isinstance(value, str) and len(value) > MAX_SETTING_TEXT):
            raise HTTPException(400, "A setting is too long")
    with lock:
        write_json(SETTINGS_FILE, body.values, 2)
        return {"success": True}


@app.get("/meshes")
def list_meshes():
    with lock:
        return {"meshes": load()["meshes"]}


@app.get("/meshes/{mesh_id}")
def get_mesh(mesh_id: str):
    with lock:
        find(load()["meshes"], mesh_id)
        data = load_blobs().get(mesh_id)
        if data is None:
            raise HTTPException(404, "Mesh data is missing")
        return {"id": mesh_id, "data": data}


@app.post("/meshes")
def create_mesh(body: MeshIn):
    if not body.data or len(body.data) > MAX_BLOB_CHARS:
        raise HTTPException(400, "Model is empty or too large to store")
    if not body.data.isascii() or not body.data.replace("+", "").replace("/", "").replace("=", "").isalnum():
        raise HTTPException(400, "Model data must be base64")
    with lock:
        library = load()
        mesh = {
            "id": new_id(),
            "name": body.name.strip() or "Model",
            "kind": "Mesh" if body.kind == "Mesh" else "Model",
            "parts": max(1, body.parts),
            "bytes": max(0, body.bytes),
            "stored": len(body.data),
            "created": int(time.time()),
        }
        blobs = load_blobs()
        blobs[mesh["id"]] = body.data
        save_blobs(blobs)  # blob first: a metadata row never points at nothing
        library["meshes"].append(mesh)
        save(library)
        return mesh


@app.delete("/meshes/{mesh_id}")
def delete_mesh(mesh_id: str):
    with lock:
        library = load()
        mesh = find(library["meshes"], mesh_id)
        library["meshes"].remove(mesh)
        save(library)
        blobs = load_blobs()
        if blobs.pop(mesh_id, None) is not None:
            save_blobs(blobs)
        return {"success": True}


if __name__ == "__main__":
    print(f"Aziez library file: {DATA_FILE}")
    uvicorn.run(app, host=HOST, port=PORT)
