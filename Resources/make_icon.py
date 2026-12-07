"""Builds the menu bar icon: scissors (tilted to point top right) in front of a clipboard.
The clipboard ends in a flat edge with squircle corners where the scissors sit."""
import sys
import numpy as np
from shapely.geometry import Polygon
from shapely.ops import unary_union
from svgelements import Path

OUT = sys.argv[1]
FILL = sys.argv[2] if len(sys.argv) > 2 else "#ffffff"

BORDER = ("M51.6432 19.7862L51.6432 68.7559C51.6432 74.6969 48.6162 77.724 42.7023 77.724L8.92415 77.724C3.0336 77.724 0 74.6969 0 68.7559L0 19.7862C0 13.862 3.0336 10.7947 8.92415 10.7947L10.7822 10.7947C10.7649 10.9844 10.7564 11.1781 10.7564 11.3755L10.7564 14.1245L9.10561 14.1245C5.27841 14.1245 3.31291 16.1068 3.31291 19.8666L3.31291 68.6754C3.31291 72.4119 5.27841 74.4344 9.10561 74.4344L42.5376 74.4344C46.348 74.4344 48.3369 72.4119 48.3369 68.6754L48.3369 19.8666C48.3369 16.1068 46.348 14.1245 42.5376 14.1245L40.8869 14.1245L40.8869 11.3755C40.8869 11.1781 40.8783 10.9844 40.8609 10.7947L42.7023 10.7947C48.6162 10.7947 51.6432 13.862 51.6432 19.7862Z")
CLIP = ("M16.2441 17.009L35.3823 17.009C36.9319 17.009 37.8578 16.0897 37.8578 14.5428L37.8578 11.3755C37.8578 9.80529 36.9319 8.90935 35.3823 8.90935L31.8572 8.90935C31.7562 5.65408 29.104 3.02911 25.8216 3.02911C22.5626 3.02911 19.8871 5.65408 19.7692 8.90935L16.2441 8.90935C14.7179 8.90935 13.7855 9.80529 13.7855 11.3755L13.7855 14.5428C13.7855 16.0897 14.7179 17.009 16.2441 17.009ZM25.8216 11.855C24.2404 11.855 22.9705 10.5617 22.9705 9.00385C22.9705 7.39923 24.2404 6.14619 25.8216 6.14619C27.4029 6.14619 28.6559 7.39923 28.6559 9.00385C28.6559 10.5617 27.4029 11.855 25.8216 11.855Z")
SCISSORS_A = ("M81.3346 49.8335C79.7011 53.2379 74.9777 53.3653 69.1137 51.2442L43.1036 41.6005L54.544 35.466ZM27.089 16.2977C27.089 19.2347 26.7096 20.527 28.6929 21.6023L38.178 26.6891C36.6407 27.779 35.6224 29.1494 34.9347 30.9386C34.5505 30.5413 34.0239 30.1659 33.2774 29.7708L26.2416 25.9738C25.6374 25.6652 25.1951 25.5445 24.6686 25.5445C22.155 25.5445 20.5833 28.4806 14.8659 28.4806C8.12924 28.4806 2.72325 23.0577 2.72325 16.2977C2.72325 9.4974 8.12924 4.03436 14.8659 4.03436C21.6494 4.03436 27.089 9.48056 27.089 16.2977ZM6.44 16.2977C6.44 21.003 10.2177 24.804 14.8659 24.804C19.6348 24.804 23.3957 21.003 23.3957 16.2977C23.3957 11.5054 19.6348 7.75111 14.8659 7.75111C10.2177 7.75111 6.44 11.5054 6.44 16.2977Z")
SCISSORS_B = ("M14.8659 64.3479C21.6494 64.3479 27.089 58.9017 27.089 52.0845C27.089 49.1475 26.7096 47.8552 28.6929 46.7799L81.3346 18.5487C79.7011 15.1444 74.9777 14.9935 69.1137 17.138L42.2132 27.1118C38.7868 28.3621 37.398 29.9818 36.5863 33.0333L36.0065 35.3486C35.6408 36.7505 35.1535 37.6182 33.2774 38.6114L26.2416 42.4084C25.6374 42.7171 25.1951 42.8377 24.6686 42.8377C22.155 42.8377 20.5833 39.9016 14.8659 39.9016C8.12924 39.9016 2.72325 45.3245 2.72325 52.0845C2.72325 58.8848 8.12924 64.3479 14.8659 64.3479ZM14.8659 60.6311C10.2177 60.6311 6.44 56.8768 6.44 52.0845C6.44 47.3793 10.2177 43.5782 14.8659 43.5782C19.6348 43.5782 23.3957 47.3793 23.3957 52.0845C23.3957 56.8768 19.6348 60.6311 14.8659 60.6311ZM42.7435 35.1094C41.5063 35.1094 40.4364 34.0499 40.4364 32.8023C40.4364 31.5146 41.5063 30.5252 42.7435 30.5252C44.0312 30.5252 45.0842 31.5146 45.0842 32.8023C45.0842 34.0732 44.0312 35.1094 42.7435 35.1094Z")


def contours(d, steps=24):
    """Sample every sub-path of an SVG path into a list of point lists."""
    out = []
    for sub in Path(d).as_subpaths():
        pts = []
        for seg in sub:
            if seg.__class__.__name__ in ("Move", "Close"):
                if seg.__class__.__name__ == "Move" and seg.end is not None:
                    pts.append((seg.end.x, seg.end.y))
                continue
            n = 2 if seg.__class__.__name__ == "Line" else steps
            for t in np.linspace(0, 1, n):
                p = seg.point(t)
                pts.append((p.x, p.y))
        out.append(pts)
    return out


def squircle_rect(x0, y0, x1, y1, r, n=5.0, steps=28):
    """Rectangle with continuous (superellipse) corners instead of circular arcs."""
    pts = []
    for cx, cy, a0 in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        for t in np.linspace(0, np.pi / 2, steps):
            c, s = np.cos(t), np.sin(t)
            dx, dy = r * c ** (2 / n), r * s ** (2 / n)
            if a0 == -90:   pts.append((cx + dy, cy - dx))
            elif a0 == 0:   pts.append((cx + dx, cy + dy))
            elif a0 == 90:  pts.append((cx - dy, cy + dx))
            else:           pts.append((cx - dx, cy - dy))
    return Polygon(pts)


# Clipboard = border ring plus the clip with its hole
border = Polygon(contours(BORDER)[0]).buffer(0)
clip_parts = contours(CLIP)
clip = Polygon(clip_parts[0], [clip_parts[1]]).buffer(0)
clipboard = unary_union([border, clip])

# Cut the clipboard back to a flat edge where the scissors sit, with squircle corners
cut = squircle_rect(14.5, 31.5, 90, 100, 7)
clipboard = clipboard.difference(cut)

# Soften the corners of the new flat ends (opening rounds convex corners)
R = 0.9
clipboard = clipboard.buffer(-R, join_style=1).buffer(R, join_style=1).simplify(0.01)


def poly_to_d(geom):
    polys = [geom] if geom.geom_type == "Polygon" else list(geom.geoms)
    d = []
    for p in polys:
        for ring in [p.exterior, *p.interiors]:
            pts = list(ring.coords)
            d.append("M" + " L".join(f"{x:.3f} {y:.3f}" for x, y in pts[:-1]) + "Z")
    return " ".join(d)


svg = f'''<?xml version="1.0" encoding="UTF-8"?>
<svg version="1.1" xmlns="http://www.w3.org/2000/svg" viewBox="-3 0 80 90" width="80" height="90">
  <path fill="{FILL}" fill-rule="evenodd" d="{poly_to_d(clipboard)}"/>
  <g fill="{FILL}" transform="translate(43 58) rotate(-45) scale(0.56) translate(-42 -34)">
    <path d="{SCISSORS_A}"/>
    <path d="{SCISSORS_B}"/>
  </g>
</svg>
'''
open(OUT, "w").write(svg)
print("wrote", OUT, "points:", sum(len(r.coords) for p in ([clipboard] if clipboard.geom_type == 'Polygon' else clipboard.geoms) for r in [p.exterior, *p.interiors]))
