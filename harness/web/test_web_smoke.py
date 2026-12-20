from __future__ import annotations

import base64
import contextlib
import os
import struct
import time
import zlib
from collections.abc import Callable
from pathlib import Path

import pytest
from playwright.sync_api import Browser, BrowserContext, CDPSession, Page, sync_playwright

from harness.web.serve import serve_dir

_ROOT = Path(__file__).resolve().parents[2]
_WEB = _ROOT / "artifacts/web"
_SHOTS = _WEB / "shots"
Image = tuple[int, int, int, list[bytearray]]

# The view uses these team colors; lighting/fog changes their rendered RGB values.
_ALLY = (47, 125, 255)  # #2F7DFF
_ENEMY = (255, 59, 59)  # #FF3B3B
_START = (195.0, 468.0)
_RETRY = (195.0, 477.0)
_DRAG_Y = 700.0
_START_BOX = (68, 440, 322, 496)
_RETRY_BOX = (68, 450, 322, 505)

_EXTERNAL_URL = os.environ.get("SBG_WEB_URL")

pytestmark = pytest.mark.skipif(
    not _EXTERNAL_URL and not (_WEB / "index.html").exists(),
    reason="web export missing; run the pinned Godot Web export first",
)


def _served() -> contextlib.AbstractContextManager[str]:
    if _EXTERNAL_URL:
        return contextlib.nullcontext(_EXTERNAL_URL.rstrip("/") + "/")
    return serve_dir(_WEB)


def _png(data: bytes) -> Image:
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


def _shot(page: Page, name: str) -> bytes:
    _SHOTS.mkdir(parents=True, exist_ok=True)
    data = page.screenshot(full_page=True, scale="css")
    (_SHOTS / name).write_bytes(data)
    return data


def _cdp_shot(cdp: CDPSession, name: str) -> bytes:
    """Capture a PNG through CDP without Playwright's slow full-page path."""
    _SHOTS.mkdir(parents=True, exist_ok=True)
    result = cdp.send("Page.captureScreenshot", {"format": "png", "fromSurface": True})
    data = base64.b64decode(result["data"])
    (_SHOTS / name).write_bytes(data)
    return data


def _touch(cdp: CDPSession, kind: str, x: float = 0, y: float = 0) -> None:
    points = [] if kind == "touchEnd" else [{"x": x, "y": y, "id": 1}]
    cdp.send("Input.dispatchTouchEvent", {"type": kind, "touchPoints": points})


def _tap(page: Page, cdp: CDPSession, x: float, y: float) -> None:
    _touch(cdp, "touchStart", x, y)
    page.wait_for_timeout(150)
    _touch(cdp, "touchEnd")


def _ally_centroid(image: Image) -> tuple[float, float, int] | None:
    """Find soldiers, excluding the ally count bubble above them."""
    width, height, bpp, rows = image
    points: list[tuple[int, int]] = []
    for y in range(int(height * 0.65), int(height * 0.85)):
        row = rows[y]
        for x in range(width):
            i = x * bpp
            r, g, b = row[i : i + 3]
            if b > 140 and r < 140 and b - r > 60 and b - g > 35:
                points.append((x, y))
    if len(points) < 12:
        return None
    return (
        sum(x for x, _ in points) / len(points) * 390 / width,
        sum(y for _, y in points) / len(points) * 844 / height,
        len(points),
    )


def _enemy_count(image: Image) -> int:
    """Count red/pink soldiers, not the yellow rails or orange gate panels."""
    width, height, bpp, rows = image
    count = 0
    for y in range(height):
        row = rows[y]
        for x in range(width):
            i = x * bpp
            r, g, b = row[i : i + 3]
            if r > 120 and r - g >= 25 and r - b >= 5 and b > g + 5 and g < 200:
                count += 1
    return count


def _region_stats(image: Image, box: tuple[int, int, int, int]) -> tuple[tuple[float, float, float], int]:
    width, height, bpp, rows = image
    x0, y0, x1, y1 = box
    x1, y1 = min(x1, width), min(y1, height)
    values: list[tuple[int, int, int]] = []
    for y in range(max(0, y0), y1):
        row = rows[y]
        for x in range(max(0, x0), x1):
            i = x * bpp
            values.append((row[i], row[i + 1], row[i + 2]))
    if not values:
        return (0.0, 0.0, 0.0), 0
    mean = tuple(sum(value[c] for value in values) / len(values) for c in range(3))
    bright = sum(1 for value in values if min(value) > 180)
    return mean, bright


def _button_visible(image: Image, box: tuple[int, int, int, int], background: tuple[int, int, int, int] | None = None) -> bool:
    mean, bright = _region_stats(image, box)
    if bright < 40 or max(mean) > 110:
        return False
    if background is not None:
        other, _ = _region_stats(image, background)
        if max(abs(mean[c] - other[c]) for c in range(3)) < 4:
            return False
    return True


def _boot(page: Page, messages: list[str], url: str) -> None:
    first_message = len(messages)
    page.goto(url, wait_until="domcontentloaded", timeout=60000)
    page.locator("canvas").wait_for(state="visible", timeout=60000)
    deadline = time.monotonic() + 60
    while time.monotonic() < deadline:
        if any("Godot Engine v4.7.2" in line for line in messages[first_message:]):
            return
        page.wait_for_timeout(100)
    pytest.fail(f"Godot engine console line not seen: {messages[first_message:]}")


def _context(browser: Browser) -> BrowserContext:
    return browser.new_context(
        viewport={"width": 390, "height": 844},
        device_scale_factor=3,
        is_mobile=True,
        has_touch=True,
    )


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


def _poll_image(page: Page, name: str, predicate: Callable[[Image], bool], timeout: float, failure: str) -> Image:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        image = _png(_shot(page, name))
        if predicate(image):
            return image
        page.wait_for_timeout(150)
    pytest.fail(failure)


def _drag(
    page: Page,
    cdp: CDPSession | None,
    start_x: float,
    end_x: float,
    name: str,
    accept: Callable[[float], bool],
) -> float:
    """Hold a drag while polling the rendered army position."""
    if cdp is None:
        page.mouse.move(start_x, _DRAG_Y)
        page.mouse.down()
    else:
        _touch(cdp, "touchStart", start_x, _DRAG_Y)
    try:
        for step in range(1, 7):
            x = start_x + (end_x - start_x) * step / 6
            if cdp is None:
                page.mouse.move(x, _DRAG_Y)
            else:
                _touch(cdp, "touchMove", x, _DRAG_Y)
            page.wait_for_timeout(50)
        deadline = time.monotonic() + 25
        while time.monotonic() < deadline:
            image = _png(_shot(page, name))
            centroid = _ally_centroid(image)
            if centroid is not None and accept(centroid[0]):
                return centroid[0]
            page.wait_for_timeout(150)
        pytest.fail(f"army did not reach the requested drag position in {name}")
    finally:
        if cdp is None:
            page.mouse.up()
        else:
            _touch(cdp, "touchEnd")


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
            _poll_image(
                page,
                "boot.png",
                lambda image: _button_visible(image, _START_BOX, (80, 410, 310, 435)),
                15,
                "start screen/button did not render",
            )
            _tap(page, cdp, *_START)
            playing = _poll_image(
                page,
                "playing.png",
                lambda image: _ally_centroid(image) is not None,
                10,
                "Start touch did not reveal blue allies in the lower half",
            )
            start_centroid = _ally_centroid(playing)
            assert start_centroid is not None
            start_x = start_centroid[0]

            left_x = _drag(page, cdp, start_x, 60, "drag-left.png", lambda x: x < start_x - 25)
            right_x = _drag(
                page,
                cdp,
                60,
                374,
                "drag-right.png",
                lambda x: x > left_x + 25 and x > start_x + 20,
            )
            assert left_x < start_x - 20, (start_x, left_x)
            assert right_x > left_x + 20, (left_x, right_x)
            assert right_x > start_x + 20, (start_x, right_x)
            (_WEB / "centroids.txt").write_text(
                f"start={start_x:.2f} left={left_x:.2f} right={right_x:.2f}\n", encoding="utf-8"
            )

            _poll_image(
                page,
                "enemies.png",
                lambda image: _enemy_count(image) >= 20,
                60,
                "no red enemy group became visible within 60 s",
            )

            # battle.gd exposes a deterministic one-ally defeat fixture in web builds.
            _boot(page, messages, url + "?scenario=defeat")
            _poll_image(
                page,
                "defeat.png",
                lambda image: _button_visible(image, _RETRY_BOX),
                90,
                "defeat scenario did not show the Retry screen within 90 s",
            )
            _tap(page, cdp, *_RETRY)
            _poll_image(
                page,
                "restart.png",
                lambda image: _ally_centroid(image) is not None
                and not _button_visible(image, _RETRY_BOX),
                10,
                "Retry touch did not return to a playable battle",
            )
            _assert_clean(messages, errors)
        finally:
            (_WEB / "console.txt").write_text("\n".join(messages + errors) + "\n", encoding="utf-8")
            cdp.detach()
            context.close()
            browser.close()


def test_chromium_keyboard_smoke() -> None:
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
            _poll_image(
                page,
                "keyboard-boot.png",
                lambda image: _button_visible(image, _START_BOX, (80, 410, 310, 435)),
                15,
                "start screen/button did not render",
            )
            _tap(page, cdp, *_START)
            playing = _poll_image(
                page,
                "keyboard-playing.png",
                lambda image: _ally_centroid(image) is not None,
                10,
                "Start touch did not reveal blue allies in the lower half",
            )
            assert _ally_centroid(playing) is not None

            # Focus the canvas at the centered target so focusing does not steer the army.
            page.locator("canvas").click(position={"x": 195, "y": _DRAG_Y})
            page.wait_for_timeout(200)
            focused = _png(_shot(page, "keyboard-focused.png"))
            start_centroid = _ally_centroid(focused)
            assert start_centroid is not None
            start_x = start_centroid[0]

            page.keyboard.down("ArrowLeft")
            try:
                left = _poll_image(
                    page,
                    "keyboard-left.png",
                    lambda image: (centroid := _ally_centroid(image)) is not None
                    and centroid[0] < start_x - 25,
                    30,
                    "ArrowLeft did not move the army left by more than 25 px",
                )
            finally:
                page.keyboard.up("ArrowLeft")
            left_centroid = _ally_centroid(left)
            assert left_centroid is not None
            left_x = left_centroid[0]
            assert left_x < start_x - 25, (start_x, left_x)

            page.keyboard.down("KeyD")
            try:
                right = _poll_image(
                    page,
                    "keyboard-right.png",
                    lambda image: (centroid := _ally_centroid(image)) is not None
                    and centroid[0] > start_x + 20,
                    30,
                    "KeyD did not move the army right of its start by more than 20 px",
                )
            finally:
                page.keyboard.up("KeyD")
            right_centroid = _ally_centroid(right)
            assert right_centroid is not None
            right_x = right_centroid[0]
            assert right_x > start_x + 20, (start_x, right_x)

            # Let the release event and chase camera settle, then verify that it stopped steering.
            page.wait_for_timeout(250)
            deadline = time.monotonic() + 20
            while time.monotonic() < deadline:
                stopped_a = _png(_cdp_shot(cdp, "keyboard-stopped-a.png"))
                page.wait_for_timeout(500)
                stopped_b = _png(_cdp_shot(cdp, "keyboard-stopped-b.png"))
                stopped_a_centroid = _ally_centroid(stopped_a)
                stopped_b_centroid = _ally_centroid(stopped_b)
                assert stopped_a_centroid is not None and stopped_b_centroid is not None
                drift = abs(stopped_a_centroid[0] - stopped_b_centroid[0])
                if drift < 8:
                    break
            else:
                pytest.fail(f"army did not stop after KeyD release (last drift {drift:.2f} px)")
            _assert_clean(messages, errors)
        finally:
            (_WEB / "keyboard-console.txt").write_text(
                "\n".join(messages + errors) + "\n", encoding="utf-8"
            )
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
            _poll_image(
                page,
                "webkit-boot.png",
                lambda image: _button_visible(image, _START_BOX, (80, 410, 310, 435)),
                15,
                "WebKit start screen/button did not render",
            )
            page.touchscreen.tap(*_START)
            playing = _poll_image(
                page,
                "webkit-playing.png",
                lambda image: _ally_centroid(image) is not None,
                10,
                "WebKit Start touch did not reveal allies",
            )
            start_centroid = _ally_centroid(playing)
            assert start_centroid is not None
            start_x = start_centroid[0]
            left_x = _drag(page, None, start_x, 60, "webkit-drag.png", lambda x: x < start_x - 20)
            assert left_x < start_x - 20, (start_x, left_x)
            _assert_clean(messages, errors)
        finally:
            (_WEB / "webkit-console.txt").write_text("\n".join(messages + errors) + "\n", encoding="utf-8")
            context.close()
            browser.close()
