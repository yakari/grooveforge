#!/usr/bin/env python3
"""Draw the icons of the three Google Play tip products.

    python3 gen_tip_icons.py

Writes design/tips/<product id>.svg and a 512x512 PNG of each, rendered by
Inkscape. The products are the optional tips of the Play Store build (see
lib/services/play_tips.dart); each is named after something a musician could
buy with it:

    tip_small   A few picks
    tip_medium  A set of strings
    tip_large   A jack cable

Same palette as the app icon: the night-blue ground and forge glow of
grooveforge_icon_background_full.svg, and the logo's orange and ice-blue
strokes, drawn as neon lines with a soft glow.
"""
import os
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "tips")
SIZE = 512

ORANGE = "#e2701c"
AMBER = "#ffc072"
ICE = "#9fd8e6"
ICE_LIGHT = "#d8eef5"

# Background and glow shared by the three icons. The ground is the app
# icon's, so the tips look like they belong to GrooveForge in Play's sheet.
DEFS = """
  <defs>
    <radialGradient id="ground" cx="0.5" cy="0.34" r="0.86">
      <stop offset="0" stop-color="#26323e" />
      <stop offset="0.34" stop-color="#172836" />
      <stop offset="0.66" stop-color="#0a1828" />
      <stop offset="1" stop-color="#040c1a" />
    </radialGradient>
    <radialGradient id="forge" cx="0.5" cy="0.58" r="0.52">
      <stop offset="0" stop-color="#c2581f" stop-opacity="0.42" />
      <stop offset="0.5" stop-color="#8e3b16" stop-opacity="0.2" />
      <stop offset="1" stop-color="#8e3b16" stop-opacity="0" />
    </radialGradient>
    <filter id="glow" x="-30%" y="-30%" width="160%" height="160%">
      <feGaussianBlur in="SourceGraphic" stdDeviation="7" result="blur" />
      <feMerge>
        <feMergeNode in="blur" />
        <feMergeNode in="SourceGraphic" />
      </feMerge>
    </filter>
  </defs>
  <rect width="512" height="512" fill="url(#ground)" />
  <rect width="512" height="512" fill="url(#forge)" />
"""

# A guitar pick pointing down, centred on the origin, about 200 px tall.
PICK = ("M0,-100 C62,-100 92,-74 84,-26 C74,30 24,80 0,100 "
        "C-24,80 -74,30 -84,-26 C-92,-74 -62,-100 0,-100 Z")


def picks():
    """Three picks scattered as if dropped on an amp: one big, two smaller,
    one of them upside down."""
    def pick(x, y, angle, scale, stroke, fill):
        return ('<path d="%s" transform="translate(%d %d) rotate(%d) '
                'scale(%.2f)" fill="%s" stroke="%s" stroke-width="%.1f" '
                'stroke-linejoin="round" />' % (PICK, x, y, angle, scale,
                                                fill, stroke, 10 / scale))
    return ('<g filter="url(#glow)">'
            + pick(352, 168, 32, 0.62, ICE, "#10283a")
            + pick(366, 352, 168, 0.56, AMBER, "#2a1a10")
            + pick(212, 270, -14, 1.05, ORANGE, "#3a1c0c")
            + '</g>')


def strings():
    """A coiled guitar string with its ball end, as it comes out of the
    packet: three loops, then the free end running out to the ball."""
    loops = "".join(
        '<ellipse cx="%d" cy="%d" rx="118" ry="104" fill="none" '
        'stroke="%s" stroke-width="%d" />' % (232 + 12 * i, 236 + 6 * i,
                                              colour, width)
        for i, (colour, width) in enumerate(((ICE, 9), (ICE_LIGHT, 7),
                                             (ICE, 9))))
    tail = ('<path d="M372,246 C404,292 410,350 394,400" fill="none" '
            'stroke="%s" stroke-width="9" stroke-linecap="round" />' % ICE)
    ball = ('<circle cx="390" cy="414" r="17" fill="%s" stroke="%s" '
            'stroke-width="6" />' % (ORANGE, AMBER))
    return '<g filter="url(#glow)">' + loops + tail + ball + '</g>'


def cable():
    """A quarter-inch jack plug, tip up and tilted, with its cable curling
    away below it."""
    plug = """
    <g transform="translate(292 214) rotate(35)">
      <path d="M0,-150 L10,-136 L10,-112 L-10,-112 L-10,-136 Z"
            fill="{amber}" stroke="{amber}" stroke-width="4"
            stroke-linejoin="round" />
      <rect x="-14" y="-108" width="28" height="12" rx="3"
            fill="#0a1828" stroke="{ice}" stroke-width="5" />
      <rect x="-14" y="-92" width="28" height="70" rx="4"
            fill="{amber}" fill-opacity="0.25" stroke="{amber}"
            stroke-width="7" />
      <rect x="-34" y="-20" width="68" height="128" rx="16"
            fill="#3a1c0c" stroke="{orange}" stroke-width="9" />
      <line x1="-34" y1="18" x2="34" y2="18" stroke="{orange}"
            stroke-width="5" />
      <line x1="-34" y1="34" x2="34" y2="34" stroke="{orange}"
            stroke-width="5" />
      <path d="M-18,108 L-12,140 L12,140 L18,108" fill="#10283a"
            stroke="{ice}" stroke-width="7" stroke-linejoin="round" />
    </g>""".format(amber=AMBER, ice=ICE, orange=ORANGE)
    # The cable leaves the strain relief (rotated 35 degrees) and loops back.
    wire = ('<path d="M212,330 C172,386 92,376 102,312 C112,252 198,272 '
            '174,346 C154,410 112,436 106,476" fill="none" stroke="%s" '
            'stroke-width="12" stroke-linecap="round" />' % ICE)
    return '<g filter="url(#glow)">' + wire + plug + '</g>'


ICONS = {
    "tip_small": picks,
    "tip_medium": strings,
    "tip_large": cable,
}


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, draw in ICONS.items():
        svg = ('<svg xmlns="http://www.w3.org/2000/svg" width="{s}" '
               'height="{s}" viewBox="0 0 {s} {s}">{defs}{art}</svg>\n'
               .format(s=SIZE, defs=DEFS, art=draw()))
        svg_path = os.path.join(OUT, name + ".svg")
        with open(svg_path, "w") as f:
            f.write(svg)
        png_path = os.path.join(OUT, name + ".png")
        subprocess.run(["inkscape", svg_path, "--export-type=png",
                        "--export-filename=" + png_path,
                        "--export-width=%d" % SIZE,
                        "--export-background-opacity=1"],
                       check=True, capture_output=True)
        print("  %s" % os.path.relpath(png_path, HERE))


if __name__ == "__main__":
    main()
