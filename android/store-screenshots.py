# Google Play pictures for VYC Track: phone screenshots of public pages (no sign-in, no athlete names)
# and the 1024x500 feature graphic. Writes into android/store-assets/.
import asyncio, os
from PIL import Image, ImageDraw, ImageFont
from playwright.async_api import async_playwright

BASE = "https://vycregistration.avyouthathletics.org"
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "store-assets")
PAGES = [("home", "home.html"), ("schedule", "schedule.html"), ("teams", "team.html"), ("parent", "parent.html")]


def feature():
    im = Image.new("RGB", (1024, 500), "#001C3B")
    d = ImageDraw.Draw(im)
    logo = Image.open(os.path.join(HERE, "..", "icons", "icon-512.png")).convert("RGBA").resize((320, 320), Image.LANCZOS)
    im.paste(logo, (60, 90), logo)
    bold = lambda n: ImageFont.truetype(r"C:\Windows\Fonts\arialbd.ttf", n)
    d.text((430, 140), "VYC Track", font=bold(92), fill="#FFFFFF")
    d.text((430, 240), "& Field", font=bold(92), fill="#FBBF24")
    d.text((434, 360), "Meets, results and your athletes", font=ImageFont.truetype(r"C:\Windows\Fonts\arial.ttf", 34), fill="#CBD5E1")
    im.save(os.path.join(OUT, "feature-graphic-1024x500.png"))


async def main():
    os.makedirs(OUT, exist_ok=True)
    feature()
    async with async_playwright() as p:
        b = await p.chromium.launch(channel="msedge", headless=True)
        ctx = await b.new_context(viewport={"width": 412, "height": 824}, device_scale_factor=2.625, is_mobile=True, has_touch=True,
                                  user_agent="Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36")
        pg = await ctx.new_page()
        for name, path in PAGES:
            await pg.goto(f"{BASE}/{path}?source=android", wait_until="networkidle", timeout=60000)
            await pg.wait_for_timeout(3000)
            f = os.path.join(OUT, f"phone-{name}.png")
            await pg.screenshot(path=f)
            print("saved", f)
        await b.close()


asyncio.run(main())
