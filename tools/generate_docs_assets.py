"""Generate original AutoGear documentation artwork.

All images are documentation-only originals drawn from vector primitives and
system fonts. The only project asset referenced is AutoGear's own addon icon
concept (re-drawn here as vectors); no Blizzard textures, fonts or third-party
art are bundled. Outputs docs/images/banner.png, banner.svg, architecture.svg
and decision-flow.svg.
"""
from pathlib import Path
import math

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs" / "images"
OUT.mkdir(parents=True, exist_ok=True)
S = 2

BG_TOP = (24, 27, 31)
BG_BOTTOM = (11, 12, 14)
EDGE = (94, 77, 54)
EDGE_SOFT = (120, 96, 58)
GOLD = (232, 186, 102)
TEXT = (240, 232, 217)
MUTED = (184, 184, 176)
STEEL = (122, 148, 166)
GREEN = (145, 217, 161)
GREEN_DARK = (40, 74, 52)
PANEL = (27, 29, 33)
PANEL2 = (34, 37, 42)


def font(name, size):
    paths = {
        "bold": ["C:/Windows/Fonts/georgiab.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"],
        "serif": ["C:/Windows/Fonts/georgia.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf"],
        "mono": ["C:/Windows/Fonts/consolab.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"],
        "mono_r": ["C:/Windows/Fonts/consola.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"],
    }
    for path in paths.get(name, paths["serif"]):
        try:
            return ImageFont.truetype(path, int(size * S))
        except OSError:
            continue
    return ImageFont.load_default()


def sc(value):
    return int(round(value * S))


def gradient(width, height, top, bottom):
    img = Image.new("RGB", (width, height))
    draw = ImageDraw.Draw(img)
    for y in range(height):
        t = y / max(1, height - 1)
        draw.line([(0, y), (width, y)], fill=tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    return img.convert("RGBA")


def glow(img, cx, cy, rx, ry, color, blur):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    draw.ellipse([sc(cx - rx), sc(cy - ry), sc(cx + rx), sc(cy + ry)], fill=color)
    layer = layer.filter(ImageFilter.GaussianBlur(blur * S))
    img.alpha_composite(layer)


def rounded(draw, box, radius, fill=None, outline=None, width=1):
    draw.rounded_rectangle([sc(box[0]), sc(box[1]), sc(box[2]), sc(box[3])], radius=sc(radius), fill=fill,
                           outline=outline, width=max(1, sc(width)))


def line(draw, points, fill, width=1):
    draw.line([(sc(x), sc(y)) for x, y in points], fill=fill, width=max(1, sc(width)))


def text(draw, xy, value, fnt, fill, anchor="la"):
    draw.text((sc(xy[0]), sc(xy[1])), value, font=fnt, fill=fill, anchor=anchor)


def upgrade_emblem(draw, cx, cy, radius, teeth=14):
    """Gear-ringed plate with a green upgrade arrow: AutoGear's docs mark."""
    inner = radius * 0.80
    outer = radius
    points = []
    for index in range(teeth * 4):
        angle = (index / (teeth * 4)) * math.tau - math.pi / 2
        step = index % 4
        r = outer if step in (1, 2) else inner
        points.append((sc(cx + math.cos(angle) * r), sc(cy + math.sin(angle) * r)))
    draw.polygon(points, fill=(20, 23, 27), outline=EDGE)
    draw.line(points + [points[0]], fill=GOLD, width=sc(3))
    ring = radius * 0.62
    draw.ellipse([sc(cx - ring), sc(cy - ring), sc(cx + ring), sc(cy + ring)], fill=(27, 30, 35), outline=EDGE_SOFT,
                 width=sc(2))
    plate = [(cx - radius * 0.34, cy - radius * 0.26), (cx, cy - radius * 0.36),
             (cx + radius * 0.34, cy - radius * 0.26), (cx + radius * 0.30, cy + radius * 0.28),
             (cx, cy + radius * 0.40), (cx - radius * 0.30, cy + radius * 0.28)]
    draw.polygon([(sc(x), sc(y)) for x, y in plate], fill=(45, 38, 27), outline=GOLD)
    draw.line([(sc(x), sc(y)) for x, y in plate + [plate[0]]], fill=GOLD, width=sc(2))
    arrow = [(cx, cy - radius * 0.27), (cx + radius * 0.24, cy - radius * 0.02),
             (cx + radius * 0.11, cy - radius * 0.02), (cx + radius * 0.11, cy + radius * 0.27),
             (cx - radius * 0.11, cy + radius * 0.27), (cx - radius * 0.11, cy - radius * 0.02),
             (cx - radius * 0.24, cy - radius * 0.02)]
    draw.polygon([(sc(x), sc(y)) for x, y in arrow], fill=GREEN_DARK, outline=GREEN)
    draw.line([(sc(x), sc(y)) for x, y in arrow + [arrow[0]]], fill=GREEN, width=sc(3))


def save(img, name):
    img = img.resize((img.width // S, img.height // S), Image.LANCZOS)
    path = OUT / name
    img.save(path, "PNG", optimize=True)
    print(path)


def banner_png():
    width, height = 1280, 360
    img = gradient(width * S, height * S, BG_TOP, BG_BOTTOM)
    glow(img, 190, 180, 200, 160, (232, 186, 102, 30), 58)
    glow(img, 205, 140, 120, 110, (145, 217, 161, 26), 42)
    draw = ImageDraw.Draw(img)
    rounded(draw, (18, 18, width - 18, height - 18), 18, outline=EDGE, width=3)
    rounded(draw, (27, 27, width - 27, height - 27), 13, outline=EDGE_SOFT, width=1)
    upgrade_emblem(draw, 178, 180, 104)
    text(draw, (336, 84), "AutoGear", font("bold", 80), TEXT)
    line(draw, [(340, 196), (1124, 196)], EDGE, 1)
    text(draw, (340, 214), "Quest reward and bag upgrade recommendations for your spec",
         font("serif", 25), MUTED)
    text(draw, (340, 252), "World of Warcraft: Forever 1.60.1  ·  Interface 16001  ·  Lua 5.1", font("mono", 15), GOLD)
    chips = ["9 classes", "28 specs", "quest + bags"]
    widths = [96, 96, 138]
    x = 340
    for label, w in zip(chips, widths):
        fnt = font("mono_r", 13)
        rounded(draw, (x, 288, x + w, 316), 14, fill=PANEL, outline=EDGE, width=1)
        text(draw, (x + 13, 302), label, fnt, MUTED, "lm")
        x += w + 10
    rounded(draw, (x, 288, x + 272, 316), 14, fill=(46, 36, 22), outline=GOLD, width=1)
    text(draw, (x + 13, 302), "Version 1.5.0  ·  MIT  ·  advisory", font("mono", 13), (255, 233, 190), "lm")
    save(img, "banner.png")


def banner_svg():
    chips = [("9 classes", 340, 96), ("28 specs", 446, 96), ("quest + bags", 552, 138)]
    chip_svg = []
    for label, x, width in chips:
        chip_svg.append(
            f'<rect x="{x}" y="288" width="{width}" height="28" rx="14" fill="#1b1d21" stroke="#5e4d36"/>'
            f'<text x="{x + 13}" y="307" font-family="Consolas, monospace" font-size="13" fill="#b8b8b0">{label}</text>'
        )
    cx, cy, radius, inner, teeth = 178, 180, 104, 83, 14
    pts = []
    for index in range(teeth * 4):
        angle = (index / (teeth * 4)) * math.tau - math.pi / 2
        r = radius if index % 4 in (1, 2) else inner
        pts.append(f"{cx + math.cos(angle) * r:.1f},{cy + math.sin(angle) * r:.1f}")
    plate = [(cx - 35, cy - 27), (cx, cy - 37), (cx + 35, cy - 27), (cx + 31, cy + 29), (cx, cy + 42), (cx - 31, cy + 29)]
    plate_pts = " ".join(f"{x:.1f},{y:.1f}" for x, y in plate)
    arrow = [(cx, cy - 28), (cx + 25, cy - 2), (cx + 11, cy - 2), (cx + 11, cy + 28),
             (cx - 11, cy + 28), (cx - 11, cy - 2), (cx - 25, cy - 2)]
    arrow_pts = " ".join(f"{x:.1f},{y:.1f}" for x, y in arrow)
    emblem = [
        f'<polygon points="{" ".join(pts)}" fill="#14171b" stroke="#e8ba66" stroke-width="3"/>',
        f'<circle cx="{cx}" cy="{cy}" r="64" fill="#1b1e23" stroke="#78603a" stroke-width="2"/>',
        f'<polygon points="{plate_pts}" fill="#2d261b" stroke="#e8ba66" stroke-width="2"/>',
        f'<polygon points="{arrow_pts}" fill="#284a34" stroke="#91d9a1" stroke-width="3"/>',
    ]
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="1280" height="360" viewBox="0 0 1280 360" role="img" aria-label="AutoGear banner">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#181b1f"/><stop offset="1" stop-color="#0b0c0e"/>
    </linearGradient>
    <radialGradient id="glow" cx="0.15" cy="0.5" r="0.45">
      <stop offset="0" stop-color="#e8ba66" stop-opacity="0.14"/><stop offset="1" stop-color="#e8ba66" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="glow2" cx="0.16" cy="0.4" r="0.28">
      <stop offset="0" stop-color="#91d9a1" stop-opacity="0.14"/><stop offset="1" stop-color="#91d9a1" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <rect width="1280" height="360" fill="url(#bg)"/>
  <rect width="1280" height="360" fill="url(#glow)"/>
  <rect width="1280" height="360" fill="url(#glow2)"/>
  <rect x="18" y="18" width="1244" height="324" rx="18" fill="none" stroke="#5e4d36" stroke-width="3"/>
  <rect x="27" y="27" width="1226" height="306" rx="13" fill="none" stroke="#78603a" stroke-width="1"/>
  {"".join(emblem)}
  <text x="336" y="152" font-family="Georgia, 'DejaVu Serif', serif" font-weight="700" font-size="80" fill="#f0e8d9">AutoGear</text>
  <line x1="340" y1="196" x2="1124" y2="196" stroke="#5e4d36"/>
  <text x="340" y="240" font-family="Georgia, 'DejaVu Serif', serif" font-size="25" fill="#b8b8b0">Quest reward and bag upgrade recommendations for your spec</text>
  <text x="340" y="268" font-family="Consolas, monospace" font-weight="700" font-size="15" fill="#e8ba66">World of Warcraft: Forever 1.60.1  ·  Interface 16001  ·  Lua 5.1</text>
  {"".join(chip_svg)}
  <rect x="700" y="288" width="272" height="28" rx="14" fill="#2e2416" stroke="#e8ba66"/>
  <text x="713" y="307" font-family="Consolas, monospace" font-weight="700" font-size="13" fill="#ffe9be">Version 1.5.0  ·  MIT  ·  advisory</text>
</svg>
'''
    (OUT / "banner.svg").write_text(svg, encoding="utf-8")
    print(OUT / "banner.svg")


def architecture_svg():
    modules = [
        ("Core.lua", ["settings, schema 4", "event routing, log", "scorer selection", "CanAutomaticallyAct", "/ag commands"]),
        ("Quest.lua", ["QUEST_COMPLETE /", "QUEST_TURNED_IN picker", "complete comparison", "payment guard", "bounded claim state"]),
        ("Equip.lua", ["BAG_UPDATE_DELAYED", "eligibility + bag state", "equip then verify", "refusal backoff", "tool / weapon locks"]),
        ("UI.lua", ["Options panel:", "Overview, Settings,", "Activity tabs;", "Settings canvas entry", "Scan Bags preview"]),
        ("Minimap.lua", ["minimap button", "(open / test / drag)", "addon compartment", "shape-aware position", "saved angle"]),
        ("PawnBridge /", ["Evidence.lua"]),
    ]
    module_svg = []
    for index, (title, lines) in enumerate(modules):
        x = 62 + index * 168
        module_svg.append(f'<rect x="{x}" y="294" width="156" height="116" rx="6" class="inner"/>')
        module_svg.append(f'<text x="{x + 10}" y="316" class="mono" font-size="13">{title}</text>')
        if title == "PawnBridge /":
            body = ["safe optional Pawn calls;", "AGE1: opt-in capture", "out of combat only;", "read-only observation", "of cached item data"]
        else:
            body = lines
        for line_index, item in enumerate(body):
            module_svg.append(f'<text x="{x + 10}" y="{336 + line_index * 15}" class="body" font-size="10.5">{item}</text>')

    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="1120" height="780" viewBox="0 0 1120 780" role="img" aria-label="AutoGear architecture diagram">
  <defs>
    <marker id="arrow" markerWidth="10" markerHeight="10" refX="8" refY="3" orient="auto">
      <path d="M0,0 L8,3 L0,6 Z" fill="#b8b8b0"/>
    </marker>
    <style>
      .box {{ fill: #1b1d21; stroke: #5e4d36; stroke-width: 1.5; }}
      .inner {{ fill: #22252a; stroke: #3d4550; stroke-width: 1; }}
      .title {{ font-family: Georgia, 'DejaVu Serif', serif; font-weight: 700; fill: #f0e8d9; }}
      .body {{ font-family: Georgia, 'DejaVu Serif', serif; fill: #b8b8b0; }}
      .mono {{ font-family: Consolas, 'DejaVu Sans Mono', monospace; fill: #e8ba66; font-weight: 700; }}
      .flow {{ stroke: #b8b8b0; stroke-width: 1.5; fill: none; marker-end: url(#arrow); }}
      .dash {{ stroke: #78603a; stroke-width: 1.2; stroke-dasharray: 5 4; fill: none; }}
    </style>
  </defs>
  <rect width="1120" height="780" fill="#111214"/>
  <text x="560" y="40" text-anchor="middle" class="title" font-size="24">AutoGear architecture</text>
  <text x="560" y="64" text-anchor="middle" class="body" font-size="14">Client events and player commands flow through AutoGear modules to a guarded decision (documentation illustration)</text>

  <rect x="40" y="90" width="320" height="108" rx="8" class="box"/>
  <text x="60" y="116" class="title" font-size="16">WoW Forever client</text>
  <text x="60" y="138" class="body" font-size="12">Events: QUEST_COMPLETE, QUEST_TURNED_IN,</text>
  <text x="60" y="155" class="body" font-size="12">BAG_UPDATE_DELAYED, PLAYER_EQUIPMENT_CHANGED,</text>
  <text x="60" y="172" class="body" font-size="12">SPELLS_CHANGED, SKILL_LINES_CHANGED,</text>
  <text x="60" y="189" class="body" font-size="12">PLAYER_LOGIN, PLAYER_REGEN_ENABLED, spec events</text>

  <rect x="400" y="90" width="320" height="108" rx="8" class="box"/>
  <text x="420" y="116" class="title" font-size="16">Player UI and commands</text>
  <text x="420" y="138" class="body" font-size="12">/ag and /autogear slash commands</text>
  <text x="420" y="155" class="body" font-size="12">Options panel: Overview / Settings / Activity</text>
  <text x="420" y="172" class="body" font-size="12">Minimap button: click, right-click test, drag</text>
  <text x="420" y="189" class="body" font-size="12">Addon compartment entry; Settings canvas entry</text>

  <rect x="760" y="90" width="320" height="108" rx="8" class="box"/>
  <text x="780" y="116" class="title" font-size="16">Scoring dependencies</text>
  <text x="780" y="138" class="body" font-size="12">LibForeverGear 0.2.2 (required): GetProfile,</text>
  <text x="780" y="155" class="body" font-size="12">ScoreLiveItem, GetAccuracyStatus, evidence capture</text>
  <text x="780" y="172" class="body" font-size="12">Pawn (optional): comparison only, never automatic</text>
  <text x="780" y="189" class="mono" font-size="11">Required library stays advisory (automatic = false)</text>

  <path d="M200 198 V256" class="flow"/>
  <path d="M560 198 V256" class="flow"/>
  <path d="M920 198 V256" class="flow"/>

  <rect x="40" y="252" width="1040" height="176" rx="10" class="box"/>
  <text x="62" y="278" class="title" font-size="18">AutoGear 1.5.0 modules (Interface 16001, Lua 5.1, strict 5.1 syntax)</text>
  {"".join(module_svg)}

  <path d="M280 474 V432" class="flow"/>
  <path d="M840 428 V470" class="flow"/>

  <rect x="40" y="474" width="500" height="122" rx="8" class="box"/>
  <text x="60" y="500" class="title" font-size="15">Client API boundary (guarded reads)</text>
  <text x="60" y="522" class="body" font-size="12">C_Item.GetItemInfo / GetItemInfoInstant / GetItemStats</text>
  <text x="60" y="540" class="body" font-size="12">C_Container.GetContainerItemInfo · GetItemUniquenessByID</text>
  <text x="60" y="558" class="body" font-size="12">C_SpecializationInfo · GetQuestReward / GetQuestMoneyToGet</text>
  <text x="60" y="576" class="mono" font-size="11">issecretvalue / canaccessvalue guards; pcall-safe reads</text>
  <text x="60" y="592" class="body" font-size="11">Target: Forever 1.60.1 build 1.60.1.71619 (verified installed build)</text>

  <rect x="580" y="474" width="500" height="122" rx="8" class="box"/>
  <text x="600" y="500" class="title" font-size="15">Decision outcomes</text>
  <text x="600" y="521" class="body" font-size="11.5">Manual comparison (default safe) · Recommend (chat, log, preview)</text>
  <text x="600" y="538" class="body" font-size="11.5">Automatic (explicit opt-in, modeled-live only): LibForeverGear source,</text>
  <text x="600" y="555" class="body" font-size="11.5">complete comparison, confirmed eligibility, matching spec and class,</text>
  <text x="600" y="572" class="body" font-size="11.5">positive finite gain, accessible accuracy status</text>
  <text x="600" y="590" class="mono" font-size="11">In combat: paused · unconfirmed claim: never retried blindly</text>

  <rect x="40" y="628" width="1040" height="106" rx="8" class="box"/>
  <text x="60" y="654" class="title" font-size="15">Per-character SavedVariables (flushed on /reload or logout)</text>
  <text x="60" y="676" class="body" font-size="12">AutoGearDB schema 4 — spec, Pawn scale, quest/equip modes, armor policy, protected slots, log (120 lines)</text>
  <text x="60" y="695" class="body" font-size="12">AutoGearEvidenceDB — up to 8 opt-in AGE1: Base64 JSON captures; nothing is uploaded automatically</text>
  <text x="60" y="714" class="mono" font-size="11.5">Scoring data is advisory: catalog snapshot build 70938 vs target/installed 71619; heuristic weights</text>

  <text x="560" y="762" text-anchor="middle" class="body" font-size="11.5">Illustration of the 1.5.0 source layout; offline mocks only, in-game acceptance on build 71619 is pending.</text>
</svg>
'''
    (OUT / "architecture.svg").write_text(svg, encoding="utf-8")
    print(OUT / "architecture.svg")


def decision_flow_svg():
    steps = [
        ("Exact item link", ["|Hitem:...|h from a", "bag slot, worn slot", "or quest reward", "choice; never title", "or base id alone"], 40),
        ("Eligibility", ["equippable, level,", "armor tier + weapon", "skill, profession", "tool, BoE, bag", "lock/bind, unique,", "protected slots"], 240),
        ("Live score", ["LibForeverGear", "GetProfile +", "ScoreLiveItem on the", "exact link; or a", "pinned Pawn scale", "for comparison only"], 440),
        ("Action gate", ["mode = automatic,", "source is LibForever-", "Gear advisory,", "modeled-live, earned", "eligibility, matching", "spec, gain > 0"], 640),
        ("Outcome", ["Manual: review it", "Recommend: chat/log", "Automatic: equip or", "claim, then verify", "(paused in combat)"], 840),
    ]
    boxes = []
    for title, lines, x in steps:
        boxes.append(f'<rect x="{x}" y="110" width="170" height="176" rx="8" class="box"/>')
        boxes.append(f'<text x="{x + 12}" y="136" class="title" font-size="15">{title}</text>')
        for index, line in enumerate(lines):
            boxes.append(f'<text x="{x + 12}" y="{158 + index * 17}" class="body" font-size="11.5">{line}</text>')
    for x in (210, 410, 610, 810):
        boxes.append(f'<path d="M{x} 196 H{x + 26}" class="flow"/>')
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="1060" height="520" viewBox="0 0 1060 520" role="img" aria-label="AutoGear gear decision flow">
  <defs>
    <marker id="arrow" markerWidth="10" markerHeight="10" refX="8" refY="3" orient="auto">
      <path d="M0,0 L8,3 L0,6 Z" fill="#b8b8b0"/>
    </marker>
    <style>
      .box {{ fill: #1b1d21; stroke: #5e4d36; stroke-width: 1.5; }}
      .title {{ font-family: Georgia, 'DejaVu Serif', serif; font-weight: 700; fill: #f0e8d9; }}
      .body {{ font-family: Georgia, 'DejaVu Serif', serif; fill: #b8b8b0; }}
      .mono {{ font-family: Consolas, 'DejaVu Sans Mono', monospace; fill: #e8ba66; }}
      .flow {{ stroke: #b8b8b0; stroke-width: 1.5; fill: none; marker-end: url(#arrow); }}
      .abstain {{ fill: #2a1f1d; stroke: #96503e; stroke-width: 1.2; }}
    </style>
  </defs>
  <rect width="1060" height="520" fill="#111214"/>
  <text x="530" y="40" text-anchor="middle" class="title" font-size="22">Gear decision flow</text>
  <text x="530" y="64" text-anchor="middle" class="body" font-size="13">From an exact item link to a manual hint, a recommendation, or a gated modeled-live action</text>
  {"".join(boxes)}
  <rect x="40" y="326" width="490" height="112" rx="8" class="abstain"/>
  <text x="60" y="352" class="title" font-size="15">Abstain or stay manual when...</text>
  <text x="60" y="374" class="body" font-size="12">Item data missing or loading · bag locked or state unavailable</text>
  <text x="60" y="392" class="body" font-size="12">Unmodeled effect, set, enchant or trinket · Pawn scale pinned</text>
  <text x="60" y="410" class="body" font-size="12">Incomplete quest comparison · in combat (paused) · not Forever</text>
  <text x="60" y="428" class="body" font-size="12">Unconfirmed claim or equip is never retried blindly</text>
  <rect x="550" y="326" width="470" height="112" rx="8" class="box"/>
  <text x="570" y="352" class="title" font-size="15">Guard rails</text>
  <text x="570" y="374" class="body" font-size="12">One equip per scan; target revalidated right before acting</text>
  <text x="570" y="392" class="body" font-size="12">BoE off by default · skipped tools · worn tools kept</text>
  <text x="570" y="410" class="body" font-size="12">Equip refusal backoff 2, 4, 8, 16 up to 30 minutes</text>
  <text x="570" y="428" class="body" font-size="12">Level or skill change resets backoff and scan state</text>
  <text x="530" y="466" text-anchor="middle" class="body" font-size="12">Action fields: link, slot, worn, gain, source, note, eligibility, confidence, reason</text>
  <text x="530" y="486" text-anchor="middle" class="mono" font-size="11.5">confidence = modeled-live only for complete live LibForeverGear comparisons</text>
  <text x="530" y="510" text-anchor="middle" class="body" font-size="11">Illustration of AutoGear 1.5.0 behavior; not a screenshot of the in-game interface.</text>
</svg>
'''
    (OUT / "decision-flow.svg").write_text(svg, encoding="utf-8")
    print(OUT / "decision-flow.svg")


if __name__ == "__main__":
    banner_png()
    banner_svg()
    architecture_svg()
    decision_flow_svg()
