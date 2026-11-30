"""Render docs/er-diagram.png and .svg directly from schema/mysql/01_schema.sql.

The diagram is generated from the DDL, so it cannot drift from the schema.
Requires Pillow.  Run:  python tools/generate_er_diagram.py
"""
import io, os, sys, math
from PIL import Image, ImageDraw, ImageFont
from er_parse import parse

D = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_PNG = os.path.join(D, 'docs', 'er-diagram.png')
OUT_SVG = os.path.join(D, 'docs', 'er-diagram.svg')
S = 2  # supersample factor

tables, _ = parse(os.path.join(D, 'schema/mysql/01_schema.sql'))

# ---------------------------------------------------------------- style
BG       = (255, 255, 255)
INK      = (24, 28, 35)
MUTED    = (122, 132, 147)
BORDER   = (205, 212, 222)
PK_TINT  = (247, 249, 252)
EDGE     = (138, 148, 162)
EDGE_CAS = (196, 122, 96)

GROUP = {
    'lookup':      ((97, 114, 138),  'Lookup'),
    'entity':      ((42, 110, 150),  'Entity'),
    'associative': ((176, 106, 74),  'Associative'),
    'fact':        ((72, 122, 92),   'Fact'),
}
KIND = {
    'TOURS': 'lookup', 'COUNTRIES': 'lookup', 'SURFACES': 'lookup',
    'ROUNDS': 'lookup', 'TOURNAMENT_CATEGORIES': 'lookup',
    'PLAYERS': 'entity', 'TOURNAMENTS': 'entity', 'TOURNAMENT_EDITIONS': 'entity',
    'TOURNAMENT_ENTRIES': 'associative',
    'MATCHES': 'fact', 'MATCH_SETS': 'fact', 'MATCH_STATS': 'fact', 'RANKINGS': 'fact',
}

BOXW, ROWH, HEADH = 262, 23, 34
COLX = {0: 60, 1: 400, 2: 740, 3: 1080, 4: 1420}
_TOP = 58    # lane band height added under the title
POS = {
    'TOURS':                 (0, 232 + _TOP),
    'COUNTRIES':             (0, 382 + _TOP),
    'PLAYERS':               (1, 200 + _TOP),
    'TOURNAMENTS':           (1, 560 + _TOP),
    'SURFACES':              (1, 712 + _TOP),
    'TOURNAMENT_CATEGORIES': (1, 842 + _TOP),
    'TOURNAMENT_EDITIONS':   (2, 556 + _TOP),
    'ROUNDS':                (2, 900 + _TOP),
    'TOURNAMENT_ENTRIES':    (3, 410 + _TOP),
    'MATCHES':               (3, 616 + _TOP),
    'MATCH_SETS':            (4, 300 + _TOP),
    'MATCH_STATS':           (4, 520 + _TOP),
    'RANKINGS':              (4, 858 + _TOP),
}
# horizontal lanes for multi-column edges: below the title, above every box
LANE_TOP = [142, 166, 190, 214, 118]

F = os.environ.get('WINDIR', r'C:\Windows') + os.sep + 'Fonts' + os.sep
def font(name, size):
    return ImageFont.truetype(F + name, size * S)
f_title  = font('segoeuib.ttf', 19)
f_sub    = font('segoeui.ttf', 12)
f_thead  = font('segoeuib.ttf', 12)
f_col    = font('consola.ttf', 11)
f_badge  = font('segoeuib.ttf', 8)
f_type   = font('consola.ttf', 9)
f_leg    = font('segoeui.ttf', 11)
f_legb   = font('segoeuib.ttf', 11)

def box_h(t):
    return HEADH + ROWH * len(tables[t]['cols'])

def geom(t):
    c, y = POS[t]
    return COLX[c], y, BOXW, box_h(t)

def row_y(t, colname):
    """Vertical centre of the row for `colname`."""
    x, y, w, h = geom(t)
    for i, c in enumerate(tables[t]['cols']):
        if c['name'] == colname:
            return y + HEADH + i * ROWH + ROWH // 2
    return y + h // 2

W = COLX[4] + BOXW + 60
H = max(POS[t][1] + box_h(t) for t in tables) + 112

img = Image.new('RGB', (W * S, H * S), BG)
d = ImageDraw.Draw(img)

def sc(xy):
    return [v * S for v in xy]

def line(pts, fill, width=2, dash=None):
    pts = [(p[0] * S, p[1] * S) for p in pts]
    if not dash:
        d.line(pts, fill=fill, width=width * S, joint='curve')
        return
    on, off = dash[0] * S, dash[1] * S
    for i in range(len(pts) - 1):
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        seg = math.hypot(x1 - x0, y1 - y0)
        if seg == 0:
            continue
        ux, uy = (x1 - x0) / seg, (y1 - y0) / seg
        pos, draw_on = 0.0, True
        while pos < seg:
            step = min(on if draw_on else off, seg - pos)
            if draw_on:
                d.line([(x0 + ux * pos, y0 + uy * pos),
                        (x0 + ux * (pos + step), y0 + uy * (pos + step))],
                       fill=fill, width=width * S)
            pos += step
            draw_on = not draw_on

def rrect(xy, r, fill=None, outline=None, width=1):
    d.rounded_rectangle(sc(xy), radius=r * S, fill=fill, outline=outline,
                        width=max(1, width * S))

# ---------------------------------------------------------------- edges
def crowfoot(x, y, col):
    """'Many' end: fork opening left, attached at the child's left edge."""
    for dy in (-7, 0, 7):
        line([(x - 13, y + dy), (x, y)], col, 2)

def onebar(x, y, col, side=1):
    """'One' end: single perpendicular tick near the parent."""
    line([(x + 7 * side, y - 8), (x + 7 * side, y + 8)], col, 2)

svg_edges, svg_boxes = [], []

def esc(s):
    return (s.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;'))

long_lane = 0
edges = []
for tname, t in tables.items():
    for fk in t['fks']:
        edges.append((fk['ref_table'], tname, fk['col'], fk['ref_col'], fk['cascade']))

# keep a stable, legible order: short hops first
def span(e):
    return POS[e[1]][0] - POS[e[0]][0]
edges.sort(key=lambda e: (span(e), POS[e[0]][1]))

chan_used = {}
for parent, child, fkcol, pkcol, casc in edges:
    px, py, pw, ph = geom(parent)
    cx, cy, cw, ch = geom(child)
    y_from = row_y(parent, pkcol)
    y_to = row_y(child, fkcol)
    col = EDGE_CAS if casc else EDGE
    dash = (7, 5) if casc else None
    sp = POS[child][0] - POS[parent][0]
    x_out = px + pw
    x_in = cx

    if sp == 1:
        gap_start, gap_end = px + pw, cx
        k = (POS[parent][0], 0)
        n = chan_used.get(k, 0)
        chan_used[k] = n + 1
        mid = gap_start + 26 + (n % 3) * 14
        pts = [(x_out, y_from), (mid, y_from), (mid, y_to), (x_in - 14, y_to)]
    else:
        lane = LANE_TOP[long_lane % len(LANE_TOP)]
        long_lane += 1
        xa = x_out + 20 + (long_lane % 3) * 10
        xb = x_in - 34 - (long_lane % 3) * 10
        pts = [(x_out, y_from), (xa, y_from), (xa, lane),
               (xb, lane), (xb, y_to), (x_in - 14, y_to)]

    line(pts, col, 2, dash)
    onebar(x_out, y_from, col, 1)
    crowfoot(x_in, y_to, col)
    svg_edges.append((pts, '#%02x%02x%02x' % col, casc, (x_in, y_to), (x_out, y_from)))

# ---------------------------------------------------------------- boxes
for tname, t in tables.items():
    x, y, w, h = geom(tname)
    kind = KIND[tname]
    accent = GROUP[kind][0]
    # shadow + body
    rrect((x + 2, y + 3, x + w + 2, y + h + 3), 7, fill=(238, 241, 245))
    rrect((x, y, x + w, y + h), 7, fill=(255, 255, 255), outline=BORDER, width=1)
    # header
    d.rounded_rectangle(sc((x, y, x + w, y + HEADH + 8)), radius=7 * S, fill=accent)
    d.rectangle(sc((x, y + HEADH - 1, x + w, y + HEADH + 1)), fill=accent)
    d.text(sc((x + 12, y + 9)), tname, font=f_thead, fill=(255, 255, 255))
    nk = len(t['cols'])
    d.text(sc((x + w - 12, y + 10)), '%d' % nk, font=f_badge,
           fill=(255, 255, 255), anchor='ra')

    pkset = set(t['pk'])
    fkmap = {f['col']: f for f in t['fks']}
    for i, c in enumerate(t['cols']):
        ry = y + HEADH + i * ROWH
        is_pk, is_fk = c['name'] in pkset, c['name'] in fkmap
        if is_pk:
            d.rectangle(sc((x + 1, ry, x + w - 1, ry + ROWH)), fill=PK_TINT)
        if i:
            d.line(sc((x + 10, ry, x + w - 10, ry)), fill=(240, 243, 247), width=1 * S)
        badge = ('PK' if is_pk else '') + (' FK' if is_fk else '')
        if badge:
            d.text(sc((x + 11, ry + 5)), badge.strip(), font=f_badge,
                   fill=accent if is_pk else MUTED)
        d.text(sc((x + 52, ry + 4)), c['name'], font=f_col,
               fill=INK if (is_pk or is_fk) else (64, 72, 84))
        d.text(sc((x + w - 11, ry + 5)), c['type'], font=f_type, fill=MUTED, anchor='ra')
    svg_boxes.append((tname, x, y, w, h, accent, t))

# ---------------------------------------------------------------- titles
d.text(sc((60, 30)), 'Professional Tennis Analytics Database', font=f_title, fill=INK)
d.text(sc((60, 58)),
       'Entity relationship diagram  \u00b7  13 tables  \u00b7  16 foreign keys  \u00b7  '
       '14 CHECK constraints  \u00b7  implemented in MySQL 8.0 and Microsoft Access',
       font=f_sub, fill=MUTED)

# legend
ly = H - 54
lx = 60
d.text(sc((lx, ly - 20)), 'LEGEND', font=f_badge, fill=MUTED)
for key in ('lookup', 'entity', 'associative', 'fact'):
    col, lab = GROUP[key]
    rrect((lx, ly, lx + 13, ly + 13), 3, fill=col)
    d.text(sc((lx + 20, ly)), lab, font=f_leg, fill=INK)
    lx += 20 + int(d.textlength(lab, font=f_leg) / S) + 26
lx += 10
line([(lx, ly + 7), (lx + 30, ly + 7)], EDGE, 2)
onebar(lx, ly + 7, EDGE, 1)
crowfoot(lx + 44, ly + 7, EDGE)
d.text(sc((lx + 52, ly)), 'one-to-many', font=f_leg, fill=INK)
lx += 52 + int(d.textlength('one-to-many', font=f_leg) / S) + 26
line([(lx, ly + 7), (lx + 44, ly + 7)], EDGE_CAS, 2, (7, 5))
d.text(sc((lx + 52, ly)), 'ON DELETE CASCADE', font=f_leg, fill=INK)
lx += 52 + int(d.textlength('ON DELETE CASCADE', font=f_leg) / S) + 26
d.text(sc((lx, ly)), 'PK primary key    FK foreign key', font=f_leg, fill=MUTED)

img = img.resize((W, H), Image.LANCZOS)
img.save(OUT_PNG, 'PNG', optimize=True)
print('wrote %s  (%d x %d, %.1f KB)' % (OUT_PNG, W, H, os.path.getsize(OUT_PNG) / 1024.0))

# ---------------------------------------------------------------- SVG twin
sv = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" '
      'viewBox="0 0 %d %d" font-family="Segoe UI, Arial, sans-serif">' % (W, H, W, H),
      '<rect width="%d" height="%d" fill="#ffffff"/>' % (W, H),
      '<text x="60" y="48" font-size="19" font-weight="700" fill="#181c23">'
      'Professional Tennis Analytics Database</text>',
      '<text x="60" y="70" font-size="12" fill="#7a8493">Entity relationship diagram '
      '\u00b7 13 tables \u00b7 16 foreign keys \u00b7 14 CHECK constraints \u00b7 '
      'implemented in MySQL 8.0 and Microsoft Access</text>']
for pts, colhex, casc, cend, pend in svg_edges:
    pl = ' '.join('%g,%g' % p for p in pts)
    da = ' stroke-dasharray="7 5"' if casc else ''
    sv.append('<polyline points="%s" fill="none" stroke="%s" stroke-width="2"%s/>'
              % (pl, colhex, da))
    x, y = cend
    for dy in (-7, 0, 7):
        sv.append('<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="%s" stroke-width="2"/>'
                  % (x - 13, y + dy, x, y, colhex))
    x, y = pend
    sv.append('<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="%s" stroke-width="2"/>'
              % (x + 6, y - 7, x + 6, y + 7, colhex))
for tname, x, y, w, h, accent, t in svg_boxes:
    ah = '#%02x%02x%02x' % accent
    sv.append('<rect x="%g" y="%g" width="%g" height="%g" rx="7" fill="#fff" '
              'stroke="#cdd4de"/>' % (x, y, w, h))
    sv.append('<path d="M%g %g h%g a7 7 0 0 1 7 7 v%g h%g v%g a7 7 0 0 1 -7 7 h%g z" '
              'fill="%s"/>' % (x + 7, y, w - 14, HEADH - 7, 7, -(HEADH - 7), -(w - 14), ah))
    sv.append('<text x="%g" y="%g" font-size="12" font-weight="700" fill="#fff">%s</text>'
              % (x + 12, y + 22, esc(tname)))
    pkset = set(t['pk']); fkmap = {f['col']: f for f in t['fks']}
    for i, c in enumerate(t['cols']):
        ry = y + HEADH + i * ROWH
        is_pk, is_fk = c['name'] in pkset, c['name'] in fkmap
        if is_pk:
            sv.append('<rect x="%g" y="%g" width="%g" height="%g" fill="#f7f9fc"/>'
                      % (x + 1, ry, w - 2, ROWH))
        badge = ('PK' if is_pk else '') + (' FK' if is_fk else '')
        if badge:
            sv.append('<text x="%g" y="%g" font-size="8" font-weight="700" fill="%s">%s</text>'
                      % (x + 11, ry + 15, ah if is_pk else '#7a8493', badge.strip()))
        sv.append('<text x="%g" y="%g" font-size="11" font-family="Consolas, monospace" '
                  'fill="#181c23">%s</text>' % (x + 52, ry + 16, esc(c['name'])))
        sv.append('<text x="%g" y="%g" font-size="9" font-family="Consolas, monospace" '
                  'fill="#7a8493" text-anchor="end">%s</text>'
                  % (x + w - 11, ry + 16, esc(c['type'])))
sv.append('</svg>')
io.open(OUT_SVG, 'w', encoding='utf-8').write('\n'.join(sv))
print('wrote %s  (%.1f KB)' % (OUT_SVG, os.path.getsize(OUT_SVG) / 1024.0))
