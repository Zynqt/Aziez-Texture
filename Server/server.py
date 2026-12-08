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
from typing import Optional

import uvicorn
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

HOST, PORT = "127.0.0.1", 5749
DATA_FILE = Path(os.environ.get("AZIEZ_DATA", Path.home() / "Aziez" / "library.json"))

app = FastAPI(title="Aziez")
lock = threading.Lock()


# ---------- storage ----------
def load() -> dict:
    if not DATA_FILE.exists():
        return {"folders": [], "textures": []}
    with DATA_FILE.open("r", encoding="utf-8") as f:
        return json.load(f)


def save(library: dict) -> None:
    DATA_FILE.parent.mkdir(parents=True, exist_ok=True)
    tmp = DATA_FILE.with_suffix(".tmp")
    with tmp.open("w", encoding="utf-8") as f:
        json.dump(library, f, indent=2, ensure_ascii=False)
    tmp.replace(DATA_FILE)  # atomic: a crash never leaves a half-written file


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


if __name__ == "__main__":
    print(f"Aziez library file: {DATA_FILE}")
    uvicorn.run(app, host=HOST, port=PORT)
