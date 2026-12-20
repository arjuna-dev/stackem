"""Optional browser check after generating the console."""
import json
from pathlib import Path
from urllib.parse import unquote

from playwright.sync_api import sync_playwright

out = Path(".console").resolve()
run = json.loads((out / "run.json").read_text())
with sync_playwright() as pw:
    browser = pw.chromium.launch(channel="chrome")
    page = browser.new_page(viewport={"width": 375, "height": 800})
    page.goto((out / "report.html").as_uri())
    for title in ["Tests", "Documents", "How it works"]:
        page.get_by_role("link", name=title, exact=True).click()
        page.locator("aside summary").press("Enter")
        assert page.locator("aside a").first.is_visible()
        if title == "Tests":
            assert page.locator("article").count() == len(run["results"])
            page.locator("article summary").first.press("Enter")
            assert page.locator("article code").first.is_visible()
        assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
        for href in page.locator("a").evaluate_all("els => els.map(e => e.getAttribute('href'))"):
            assert (out / unquote(href)).is_file(), href
        page.screenshot(path=out / (title + ".png"))
    browser.close()
(out / "browser.html").write_text(f"""<!doctype html><title>Console check</title>
<h1>Chrome check passed</h1><p>Console run {run['time']}</p>
<code>uv run --with playwright scripts/check_console.py</code>
<p>Navigation, keyboard controls, links and width at 375 pixels.</p>
<a href="tests.html">Tests</a><br>""" + "".join(
    f'<img alt="{title}" src="{title}.png">' for title in ("How it works", "Tests", "Documents")))
print((out / "browser.html").as_uri())
