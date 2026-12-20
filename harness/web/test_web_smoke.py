from __future__ import annotations

import contextlib
import os
import struct
import time
import zlib
from pathlib import Path

import pytest
from playwright.sync_api import Browser, BrowserContext, CDPSession, Page, sync_playwright

from harness.web.serve import serve_dir

_ROOT = Path(__file__).resolve().parents[2]
_WEB = _ROOT / "artifacts/web"
_SHOTS = _WEB / "shots"
_PLAYER = (79, 195, 247)  # #4FC3F7
_COIN = (255, 213, 79)  # #FFD54F

# SBG_WEB_URL points the smoke at an already-running server (e.g. the deploy image).
_EXTERNAL_URL = os.environ.get("SBG_WEB_URL")

pytestmark = pytest.mark.skipif(
    not _EXTERNAL_URL and not (_WEB / "index.html").exists(),
    reason="web export missing; run the pinned Godot Web export first",
)


def _served() -> contextlib.AbstractContextManager[str]:
    if _EXTERNAL_URL:
        return contextlib.nullcontext(_EXTERNAL_URL.rstrip("/") + "/")
    return serve_dir(_WEB)


def _png(data: bytes) -> tuple[int, int, int, list[bytearray]]:
    """Decode a non-interlaced 8-bit RGB/RGBA PNG using only the stdlib."""
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    pos = 8
    compressed: list[bytes] = []
    width = height = depth = color = interlace = 0
    while pos < len(data):
        size = struct.unpack(">I", data[pos : pos + 4])[0]
        kind = data[pos + 4 : pos + 8]
        payload = data[pos + 8 : pos + 8 + size]
        if kind == b"IHDR":
            width, height, depth, color, _, _, interlace = struct.unpack(">IIBBBBB", payload)
        elif kind == b"IDAT":
            compressed.append(payload)
        pos += size + 12
    assert depth == 8 and color in (2, 6) and interlace == 0
    bpp = 3 if color == 2 else 4
    raw = zlib.decompress(b"".join(compressed))
    stride = width * bpp
    rows: list[bytearray] = []
    previous = bytearray(stride)
    offset = 0
    for _ in range(height):
        filter_type = raw[offset]
        offset += 1
        row = bytearray(raw[offset : offset + stride])
        offset += stride
        for i in range(stride):
            left = row[i - bpp] if i >= bpp else 0
            up = previous[i]
            upper_left = previous[i - bpp] if i >= bpp else 0
            if filter_type == 0:
                predictor = 0
            elif filter_type == 1:
                predictor = left
            elif filter_type == 2:
                predictor = up
            elif filter_type == 3:
                predictor = (left + up) // 2
            else:
                p = left + up - upper_left
                pa, pb, pc = abs(p - left), abs(p - up), abs(p - upper_left)
                predictor = left if pa <= pb and pa <= pc else up if pb <= pc else upper_left
            row[i] = (row[i] + predictor) & 255
        rows.append(row)
        previous = row
    return width, height, bpp, rows


def _color_mean(image: tuple[int, int, int, list[bytearray]], color: tuple[int, int, int], bottom: bool = False) -> tuple[float, float, int]:
    width, height, bpp, rows = image
    points: list[tuple[int, int]] = []
    for y in range(int(height * 0.8) if bottom else 0, height):
        row = rows[y]
        for x in range(width):
            i = x * bpp
            if tuple(row[i : i + 3]) == color:
                points.append((x, y))
    assert points, f"color {color} not found"
    return (
        sum(x for x, _ in points) / len(points) * 390 / width,
        sum(y for _, y in points) / len(points) * 844 / height,
        len(points),
    )


def _score_signature(image: tuple[int, int, int, list[bytearray]]) -> bytes:
    width, height, bpp, rows = image
    end_x = int(width * 0.6)
    end_y = int(height * 0.1)
    return b"".join(bytes(rows[y][: end_x * bpp]) for y in range(end_y))


def _shot(page: Page, name: str) -> bytes:
    _SHOTS.mkdir(parents=True, exist_ok=True)
    data = page.screenshot(full_page=True, scale="css")
    (_SHOTS / name).write_bytes(data)
    return data


def _touch(cdp: CDPSession, kind: str, x: float = 0, y: float = 0) -> None:
    points = [] if kind == "touchEnd" else [{"x": x, "y": y, "id": 1}]
    cdp.send("Input.dispatchTouchEvent", {"type": kind, "touchPoints": points})


def _drag(page: Page, cdp: CDPSession, start_x: float, end_x: float, hold: int = 900) -> None:
    _touch(cdp, "touchStart", start_x, 700)
    for step in range(1, 7):
        _touch(cdp, "touchMove", start_x + (end_x - start_x) * step / 6, 700)
        page.wait_for_timeout(50)
    page.wait_for_timeout(hold)
    _touch(cdp, "touchEnd")


def _mouse_drag(page: Page, start_x: float, end_x: float) -> None:
    page.mouse.move(start_x, 700)
    page.mouse.down()
    for step in range(1, 7):
        page.mouse.move(start_x + (end_x - start_x) * step / 6, 700)
        page.wait_for_timeout(50)
    page.wait_for_timeout(900)
    page.mouse.up()


def _boot(page: Page, messages: list[str], url: str) -> None:
    page.goto(url, wait_until="domcontentloaded", timeout=30000)
    page.locator("canvas").wait_for(state="visible", timeout=30000)
    deadline = time.monotonic() + 30
    while time.monotonic() < deadline:
        if any("Godot Engine v4.7.2" in line for line in messages):
            break
        page.wait_for_timeout(100)
    else:
        pytest.fail(f"Godot engine console line not seen: {messages}")
    page.wait_for_timeout(1000)


def _context(browser: Browser) -> BrowserContext:
    return browser.new_context(
        viewport={"width": 390, "height": 844},
        device_scale_factor=3,
        is_mobile=True,
        has_touch=True,
    )


def _wait_coin(page: Page) -> tuple[tuple[int, int, int, list[bytearray]], float]:
    # Real-time browser play: screenshots slow down under host load, so accept a coin anywhere above the
    # ground (it falls straight down, so its x is already its landing x) instead of only an early one.
    deadline = time.monotonic() + 20
    while time.monotonic() < deadline:
        data = page.screenshot(full_page=True, scale="css")
        image = _png(data)
        try:
            coin = _color_mean(image, _COIN)
        except AssertionError:
            coin = (0.0, 844.0, 0)
        if coin[2] and coin[1] < 844 * 0.75:
            return image, coin[0]
        page.wait_for_timeout(100)
    pytest.fail("no early falling coin became visible")


def _catch_coin(page: Page, cdp: CDPSession, boot_score: bytes, right_data: bytes) -> None:
    if _score_signature(_png(right_data)) != boot_score:
        # A coin was already caught during the drags: the score label changed in drag-left/right.png.
        # No separate catch.png, so no screenshot claims to show a moment it does not.
        (_SHOTS / "catch.png").unlink(missing_ok=True)
        return
    for _ in range(8):
        image, coin_x = _wait_coin(page)
        player_x = _color_mean(image, _PLAYER, bottom=True)[0]
        _drag(page, cdp, player_x, coin_x, hold=1900)
        page.wait_for_timeout(200)
        data = page.screenshot(full_page=True, scale="css")
        if _score_signature(_png(data)) != boot_score:
            (_SHOTS / "catch.png").write_bytes(data)
            return
    pytest.fail("real touch tracking did not change the visible score after a coin landing")


def _listen(page: Page, messages: list[str], errors: list[str]) -> None:
    def console(message: object) -> None:
        messages.append(f"{message.type}: {message.text}")  # type: ignore[attr-defined]

    def page_error(error: object) -> None:
        errors.append(str(error))

    page.on("console", console)
    page.on("pageerror", page_error)


def _assert_clean(messages: list[str], errors: list[str]) -> None:
    assert not errors, errors
    assert not [line for line in messages if line.startswith("error:")], messages


def test_chromium_web_smoke() -> None:
    with _served() as url, sync_playwright() as playwright:
        browser = playwright.chromium.launch(headless=True)
        context = _context(browser)
        page = context.new_page()
        messages: list[str] = []
        errors: list[str] = []
        _listen(page, messages, errors)
        cdp = context.new_cdp_session(page)
        try:
            _boot(page, messages, url)
            boot_data = _shot(page, "boot.png")
            boot_image = _png(boot_data)
            boot_x = _color_mean(boot_image, _PLAYER, bottom=True)[0]
            boot_score = _score_signature(boot_image)

            _drag(page, cdp, 195, 60)
            left_data = _shot(page, "drag-left.png")
            left_x = _color_mean(_png(left_data), _PLAYER, bottom=True)[0]
            _drag(page, cdp, 60, 374)
            right_data = _shot(page, "drag-right.png")
            right_x = _color_mean(_png(right_data), _PLAYER, bottom=True)[0]
            assert left_x < boot_x - 20, (boot_x, left_x)
            assert right_x > left_x + 20, (left_x, right_x)
            assert right_x > boot_x + 20, (boot_x, right_x)

            _catch_coin(page, cdp, boot_score, right_data)
            _touch(cdp, "touchStart", 344, 30)
            page.wait_for_timeout(80)
            _touch(cdp, "touchEnd")
            page.wait_for_timeout(500)
            restart_data = _shot(page, "restart.png")
            restart_image = _png(restart_data)
            assert page.locator("canvas").is_visible()
            assert abs(_color_mean(restart_image, _PLAYER, bottom=True)[0] - boot_x) < 20
            assert _score_signature(restart_image) == boot_score
            _assert_clean(messages, errors)
        finally:
            (_WEB / "console.txt").write_text("\n".join(messages + errors) + "\n", encoding="utf-8")
            cdp.detach()
            context.close()
            browser.close()


def test_webkit_web_smoke() -> None:
    with _served() as url, sync_playwright() as playwright:
        try:
            browser = playwright.webkit.launch(headless=True)
        except Exception as exc:
            pytest.skip(f"WebKit cannot launch: {exc}")
        context = _context(browser)
        page = context.new_page()
        messages: list[str] = []
        errors: list[str] = []
        _listen(page, messages, errors)
        try:
            _boot(page, messages, url)
            boot = _png(_shot(page, "webkit-boot.png"))
            boot_x = _color_mean(boot, _PLAYER, bottom=True)[0]
            _mouse_drag(page, boot_x, 60)
            dragged = _png(_shot(page, "webkit-drag.png"))
            assert _color_mean(dragged, _PLAYER, bottom=True)[0] < boot_x - 20
            _assert_clean(messages, errors)
        finally:
            (_WEB / "webkit-console.txt").write_text("\n".join(messages + errors) + "\n", encoding="utf-8")
            context.close()
            browser.close()
