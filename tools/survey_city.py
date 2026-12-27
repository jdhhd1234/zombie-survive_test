"""Turn OpenStreetMap extracts into the survey maps in assets/maps.

python tools/survey_city.py <folder with the Overpass answers>

Each region is one or two windows of the real place, rotated and scaled onto
the map of the game (metres, x east, z south). Nothing is drawn by hand: the
roads, rails, water, land use and the lots of the buildings come from the data.
scripts/map/survey.gd reads the result. The queries are in docs/CODE_MAP.md.
Data (c) OpenStreetMap contributors, ODbL 1.0; so are the files written here.
"""

import json
import math
from pathlib import Path
import sys

OUT = Path(__file__).resolve().parents[1] / "assets" / "maps"
CELL = 20.0  # land use grid
LOT = 24.0  # big buildings are cut into lots of about this size
# The city goes on beyond the ground the units can reach, to the edge of the
# canvas (native/src/map/canvas_area.hpp), so that it does not end in a line.
CANVAS = (-960, -1240, 3760, 2480)
CANVAS_EDGE = 90.0  # the last streets stop this far from the edge
BASE = (-200, -190, 335, 380)  # open ground around the base of the player
BASE_EDGE = 26.0  # no paving this close to that open ground
SMALLEST = 45.0  # m2; sheds and garages are left out

LOCAL, COLLECTOR, ARTERIAL, RAIL = range(4)
ROADS = {
    "motorway": (ARTERIAL, 13), "trunk": (ARTERIAL, 13),
    "motorway_link": (LOCAL, 8), "trunk_link": (LOCAL, 8),
    "primary": (ARTERIAL, 14), "secondary": (COLLECTOR, 12),
    "tertiary": (COLLECTOR, 11), "residential": (LOCAL, 9),
    "unclassified": (LOCAL, 9), "living_street": (LOCAL, 8),
    "pedestrian": (LOCAL, 7),
}
# The same numbers as USE_* in native/src/map/map_data.hpp
(NONE, HOUSES, APARTMENTS, COMMERCIAL, DOWNTOWN, INDUSTRY, SCHOOL, PARK,
 RURAL) = range(9)
LAND = {
    "industrial": INDUSTRY, "railway": INDUSTRY, "depot": INDUSTRY,
    "commercial": COMMERCIAL, "retail": COMMERCIAL, "residential": HOUSES,
    "cemetery": PARK, "recreation_ground": PARK, "forest": PARK,
    "farmland": RURAL, "meadow": RURAL,
}
SPECIAL = {
    "church": "church", "chapel": "church", "school": "school",
    "university": "school", "college": "school", "barracks": "barracks",
    "dormitory": "barracks", "hangar": "hangar", "hospital": "hospital",
    "warehouse": "warehouse", "industrial": "warehouse",
}

# window: file names, centre (lat, lon), turn in degrees, scale, target
# rectangle (x, z, width, depth). A road is added from each gate to the
# nearest street. downtown: centre and radius on the map. canvas: where the
# town stops if hills stand around it (assets/shaders/hills.gdshader).
REGIONS = {
    "alpine": {
        "windows": [{
            "files": ["alpine", "alpine_b"],
            "at": (30.3599, -103.6577), "turn": 17, "scale": 1.0,
            "rect": (135, -428, 1755, 856)}],
        "gates": [(135, 0)], "downtown": (640, 60, 230),
        "canvas": (-265, -640, 2365, 1280),
    },
    "waco": {
        "windows": [{
            "files": ["waco", "waco_b", "river"],
            "at": (31.5588, -97.1270), "turn": 0, "scale": 1.0,
            "rect": (135, -428, 1755, 856)}],
        "gates": [(135, 0)], "downtown": (735, 180, 330),
    },
    "killeen": {
        "windows": [{
            "files": ["killeen", "killeen_b"],
            "at": (31.1185, -97.7295), "turn": 180, "scale": 1.0,
            "rect": (135, -428, 1265, 856)}, {
            "files": ["fort"],
            "at": (31.1400, -97.7843), "turn": 180, "scale": 1.0,
            "rect": (1440, -410, 440, 820)}],
        "gates": [(135, 0), (1400, 0), (1440, 0)],
        "downtown": (560, 230, 230),
    },
    "kelly": {
        "windows": [{
            "files": ["kelly", "kelly_b"],
            "at": (29.3931, -98.5571), "turn": 180, "scale": 1.0,
            "rect": (135, -428, 1265, 856)}, {
            "files": ["kelly", "kelly_b"], "airfield": True,
            "at": (29.3853, -98.5803), "turn": 180, "scale": .235,
            "rect": (1440, -410, 440, 820)}],
        "gates": [(135, 0), (1400, 0), (1440, 0)],
        "downtown": None,
    },
}


class Window:
    def __init__(self, spec):
        self.lat, self.lon = spec["at"]
        self.scale = spec["scale"]
        turn = math.radians(spec["turn"])
        self.cos, self.sin = math.cos(turn), math.sin(turn)
        self.x, self.z, self.w, self.d = spec["rect"]
        self.middle = (self.x + self.w / 2, self.z + self.d / 2)
        self.holes = []

    def widen(self, canvas, holes):
        """Take in the whole canvas but for the given rectangles."""
        x, z, w, d = canvas
        self.x, self.z = x + CANVAS_EDGE, z + CANVAS_EDGE
        self.w, self.d = w - 2 * CANVAS_EDGE, d - 2 * CANVAS_EDGE
        self.holes = holes

    def place(self, node):
        east = (node["lon"] - self.lon) * 111320 * math.cos(
            math.radians(self.lat)) * self.scale
        south = (self.lat - node["lat"]) * 110900 * self.scale
        return (self.middle[0] + east * self.cos - south * self.sin,
                self.middle[1] + east * self.sin + south * self.cos)

    def has(self, p, grow=0.0):
        return (within((self.x, self.z, self.w, self.d), p, grow)
                and not any(within(h, p, -grow) for h in self.holes))

    def clip(self, line):
        """The parts of a polyline inside the window and out of its holes."""
        parts = self.inside((self.x, self.z, self.w, self.d), line)
        for hole in self.holes:
            parts = [p for part in parts for p in self.outside(hole, part)]
        return parts

    def outside(self, rect, line):
        parts, current = [], []
        for a, b in zip(line, line[1:]):
            cut = self.clip_segment(rect, a, b)
            if cut is None:
                if not current or current[-1] != a:
                    current = self.close(parts, current)
                    current = [a]
                current.append(b)
                continue
            if cut[0] != a:
                if not current or current[-1] != a:
                    current = self.close(parts, current)
                    current = [a]
                current.append(cut[0])
            current = self.close(parts, current)
            if cut[1] != b:
                current = [cut[1], b]
        self.close(parts, current)
        return parts

    def inside(self, rect, line):
        parts, current = [], []
        for a, b in zip(line, line[1:]):
            cut = self.clip_segment(rect, a, b)
            if cut is None:
                current = self.close(parts, current)
                continue
            if not current or current[-1] != cut[0]:
                current = self.close(parts, current)
                current = [cut[0]]
            current.append(cut[1])
        self.close(parts, current)
        return parts

    @staticmethod
    def close(parts, current):
        if len(current) > 1:
            parts.append(current)
        return []

    @staticmethod
    def clip_segment(rect, a, b):
        x, z, w, d = rect
        low, high = 0.0, 1.0
        dx, dz = b[0] - a[0], b[1] - a[1]
        for p, q in ((-dx, a[0] - x), (dx, x + w - a[0]),
                     (-dz, a[1] - z), (dz, z + d - a[1])):
            if p == 0:
                if q < 0:
                    return None
                continue
            t = q / p
            if p < 0:
                low = max(low, t)
            else:
                high = min(high, t)
        if low >= high:
            return None
        return ((a[0] + dx * low, a[1] + dz * low) if low > 0 else a,
                (a[0] + dx * high, a[1] + dz * high) if high < 1 else b)


def within(rect, p, grow=0.0):
    x, z, w, d = rect
    return (x - grow <= p[0] <= x + w + grow
            and z - grow <= p[1] <= z + d + grow)


def gap_to(rect, p):
    x, z, w, d = rect
    return math.hypot(max(x - p[0], p[0] - x - w, 0),
                      max(z - p[1], p[1] - z - d, 0))


def open_windows(spec):
    """The city window spreads over the canvas around the other ones."""
    windows = [Window(part) for part in spec["windows"]]
    holes = [BASE] + [part["rect"] for part in spec["windows"][1:]]
    windows[0].widen(spec.get("canvas", CANVAS), holes)
    return windows


def clip_polygon(polygon, window):
    """Sutherland-Hodgman against the window."""
    sides = ((0, window.x, 1), (0, window.x + window.w, -1),
             (1, window.z, 1), (1, window.z + window.d, -1))
    for axis, value, sign in sides:
        result = []
        for a, b in zip(polygon, polygon[1:] + polygon[:1]):
            inside = (a[axis] - value) * sign >= 0
            if inside:
                result.append(a)
            if inside != ((b[axis] - value) * sign >= 0):
                t = (value - a[axis]) / (b[axis] - a[axis])
                result.append((a[0] + (b[0] - a[0]) * t,
                               a[1] + (b[1] - a[1]) * t))
        polygon = result
        if not polygon:
            break
    return polygon


def contains(polygon, p):
    inside = False
    for a, b in zip(polygon, polygon[1:] + polygon[:1]):
        if (a[1] > p[1]) != (b[1] > p[1]):
            if p[0] < a[0] + (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]):
                inside = not inside
    return inside


def area(polygon):
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(
        polygon, polygon[1:] + polygon[:1]))) / 2


def frame(polygon):
    """Direction of the longest wall and the box around the polygon in it."""
    a, b = max(zip(polygon, polygon[1:] + polygon[:1]),
               key=lambda e: math.dist(*e))
    length = math.dist(a, b)
    u = ((b[0] - a[0]) / length, (b[1] - a[1]) / length)
    v = (-u[1], u[0])
    along = [p[0] * u[0] + p[1] * u[1] for p in polygon]
    across = [p[0] * v[0] + p[1] * v[1] for p in polygon]
    return u, v, min(along), max(along), min(across), max(across)


def lots_of(polygon, kind):
    """[x, z, yaw, width, depth, kind]; big buildings give several lots."""
    u, v, a0, a1, b0, b1 = frame(polygon)
    yaw = math.atan2(-u[1], u[0])
    columns = max(1, round((a1 - a0) / LOT))
    rows = max(1, round((b1 - b0) / LOT))
    if columns * rows > 1 and area(polygon) < 500:
        columns = rows = 1
    lots = []
    for i in range(columns):
        for j in range(rows):
            a = a0 + (a1 - a0) * (i + .5) / columns
            b = b0 + (b1 - b0) * (j + .5) / rows
            at = (a * u[0] + b * v[0], a * u[1] + b * v[1])
            if columns * rows == 1 or contains(polygon, at):
                lots.append([round(at[0], 1), round(at[1], 1), round(yaw, 3),
                             round((a1 - a0) / columns, 1),
                             round((b1 - b0) / rows, 1), kind])
    return lots


def join_banks(pieces):
    """The banks of the river, chained by their nearest ends into one ring.

    The extract holds only the shore near the window, so the ways of the
    river come in several open pieces. Scraps of islands are left out.
    """
    pieces = sorted((p for p in pieces if len(p) > 20), key=len)
    ring = pieces.pop() if pieces else []
    while pieces:
        end = ring[-1]
        piece = min(pieces, key=lambda p: min(math.dist(end, p[0]),
                                              math.dist(end, p[-1])))
        pieces.remove(piece)
        if math.dist(end, piece[-1]) < math.dist(end, piece[0]):
            piece = piece[::-1]
        ring += piece
    return ring


def dense(line, step=6.0):
    result = [line[0]]
    for a, b in zip(line, line[1:]):
        count = max(1, round(math.dist(a, b) / step))
        result += [(a[0] + (b[0] - a[0]) * i / count,
                    a[1] + (b[1] - a[1]) * i / count)
                   for i in range(1, count + 1)]
    return result


def flat(line):
    return [round(v, 1) for p in line for v in p]


def nearest(p, roads):
    best = None
    for rank, width, bridge, line in roads:
        if rank == RAIL or width in (13, 8):  # not onto a motorway
            continue
        for a, b in zip(line, line[1:]):
            dx, dz = b[0] - a[0], b[1] - a[1]
            size = dx * dx + dz * dz
            t = 0.0
            if size > 0:
                t = max(0, min(1, ((p[0] - a[0]) * dx
                                   + (p[1] - a[1]) * dz) / size))
            q = (a[0] + dx * t, a[1] + dz * t)
            if best is None or math.dist(p, q) < math.dist(p, best):
                best = q
    return best


def load(folder, names):
    found = {}
    for name in names:
        path = folder / f"{name}.json"
        for item in json.loads(path.read_text("utf-8"))["elements"]:
            if item["type"] == "way" and "geometry" in item:
                # The river file has only the points near the window.
                found[(name == "river", item["id"])] = (
                    name, item.get("tags", {}),
                    [g for g in item["geometry"] if g])
    return list(found.values())


def survey(name, spec, folder):
    roads, water, creeks, lots, areas, used = [], [], [], [], [], {}
    suspension = []
    windows = open_windows(spec)
    for part, window in zip(spec["windows"], windows):
        airfield = part.get("airfield", False)
        yard = 0
        shore = []
        for source, tags, nodes in load(folder, part["files"]):
            line = [window.place(n) for n in nodes]
            if len(line) < 2:
                continue
            closed = len(line) > 3 and nodes[0] == nodes[-1]
            if source == "river":
                shore.append(line)
                continue
            if "building" in tags and closed:
                add_lots(lots, line[:-1], tags, window, airfield)
            elif airfield:
                if tags.get("aeroway") in ("runway", "taxiway"):
                    wide = 14
                    if tags["aeroway"] == "runway":
                        wide = 30
                    roads += [[LOCAL, wide, 0, p] for p in window.clip(line)]
                continue
            kind = tags.get("highway")
            if "Suspension Bridge" in tags.get("name", "") and "bridge" in tags:
                kind = "pedestrian"  # mapped as a footpath
                suspension = flat([line[0], line[-1]])
            if kind in ROADS and tags.get("tunnel") != "yes":
                rank, wide = ROADS[kind]
                bridge = int("bridge" in tags)
                for piece in window.clip(line):
                    roads.append([rank, wide, bridge, piece])
                for node, p in zip(nodes, line):
                    if window.has(p):
                        key = (node["lat"], node["lon"])
                        used.setdefault(key, [p, 0])
                        ends = p in (line[0], line[-1])
                        used[key][1] += 2 - int(ends)
            elif tags.get("railway") == "rail":
                yard += int("service" in tags)
                # A rail yard has a track every five metres: keep a third.
                if "service" not in tags or yard % 3 == 0:
                    roads += [[RAIL, 12, 0, p] for p in window.clip(line)]
            elif tags.get("waterway") in ("river", "stream", "canal"):
                # A river with a surveyed shore is water, not a creek.
                if "river" not in part["files"]:
                    creeks += [dense(p) for p in window.clip(line)]
            if closed and (tags.get("natural") == "water"):
                pond = clip_polygon(line[:-1], window)
                if len(pond) > 2 and area(pond) > 300:
                    water.append(pond)
            elif closed:
                use = land_use(tags)
                if use is not None:
                    areas.append((use, line[:-1]))
        if shore:
            water.append(clip_polygon(join_banks(shore), window))
    junctions = [p for p, degree in used.values() if degree > 2]
    for gate in spec["gates"]:
        window = min((Window(p) for p in spec["windows"]),
                     key=lambda w: 0 if w.has(gate, 1) else 1)
        inside = [r for r in roads
                  if any(window.has(p, 1) for p in r[3])]
        roads.append([COLLECTOR, 10, 0, [gate, nearest(gate, inside)]])
    if len(spec["gates"]) > 1:
        roads.append([COLLECTOR, 10, 0, spec["gates"][1:]])
    result = {
        "source": "(c) OpenStreetMap contributors, ODbL 1.0",
        "roads": [[r[0], r[1], r[2], flat(r[3])] for r in roads],
        "junctions": flat(junctions),
        "water": [flat(p) for p in water],
        "creeks": [flat(p) for p in creeks],
        "suspension": suspension,
        "lots": lots,
        "uses": use_grid(spec, areas, lots, roads),
    }
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / f"{name}.json"
    path.write_text(json.dumps(result, separators=(",", ":")), "utf-8")
    print(name, "roads", len(roads), "junctions", len(junctions), "water",
          len(water), "creeks", len(creeks), "lots", len(lots),
          path.stat().st_size // 1024, "KB")


def add_lots(lots, polygon, tags, window, airfield):
    if area(polygon) < SMALLEST * window.scale:
        return
    middle = [sum(p[i] for p in polygon) / len(polygon) for i in (0, 1)]
    if not window.has(middle, -6):
        return
    kind = SPECIAL.get(tags["building"], SPECIAL.get(
        tags.get("military", ""), ""))
    if airfield and area(polygon) > 250:
        kind = "hangar"
    lots += lots_of(polygon, kind)


def land_use(tags):
    if tags.get("natural") in ("wood", "scrub") or "leisure" in tags:
        return PARK
    if tags.get("amenity") in ("school", "university", "college"):
        return SCHOOL
    return LAND.get(tags.get("landuse"))


def use_grid(spec, areas, lots, roads):
    """Land use per cell; where the map says nothing, the lots decide."""
    left, top, width, depth = CANVAS
    columns = math.ceil(width / CELL)
    rows = math.ceil(depth / CELL)
    windows = open_windows(spec)
    areas = [(use, polygon, box(polygon)) for use, polygon in areas]
    areas = sorted(areas, key=lambda a: -area(a[1]))
    near = Neighbours(lots, [p for r in roads if r[0] != RAIL
                             for p in dense(r[3], 20)])
    digits = []
    for row in range(rows):
        for column in range(columns):
            p = (left + (column + .5) * CELL, top + (row + .5) * CELL)
            window = next((w for w in windows if w.has(p)), None)
            use = RURAL
            if window is None or gap_to(BASE, p) < BASE_EDGE:
                digits.append(str(NONE))
                continue
            # An airfield is grass between its strips.
            for value, polygon, around in areas:
                if (window.scale == 1.0 and within(around, p)
                        and contains(polygon, p)):
                    use = value
            if use == RURAL and window.scale == 1.0:
                use = guess(p, near)
            centre = spec["downtown"]
            if centre and use != PARK and math.dist(p, centre[:2]) < centre[2]:
                use = DOWNTOWN
            digits.append(str(use))
    return {"x": left, "z": top, "cell": CELL, "columns": columns,
            "data": "".join(digits)}


def box(polygon):
    xs, zs = zip(*polygon)
    return min(xs), min(zs), max(xs) - min(xs), max(zs) - min(zs)


class Neighbours:
    """Lots and street points sorted into squares, to find the near ones."""

    SIDE = 80.0

    def __init__(self, lots, street):
        self.lots, self.street = {}, {}
        for lot in lots:
            self.lots.setdefault(self.key(lot), []).append(lot)
        for p in street:
            self.street.setdefault(self.key(p), []).append(p)

    def key(self, p):
        return math.floor(p[0] / self.SIDE), math.floor(p[1] / self.SIDE)

    def around(self, table, p):
        x, z = self.key(p)
        return [item for i in (-1, 0, 1) for j in (-1, 0, 1)
                for item in table.get((x + i, z + j), [])]


def guess(p, near):
    sizes = sorted(w * d for x, z, _, w, d, _ in near.around(near.lots, p)
                   if abs(x - p[0]) < 70 and abs(z - p[1]) < 70)
    if sizes:
        middle = sizes[len(sizes) // 2]
        if middle > 420:
            return COMMERCIAL
        if middle > 260:
            return APARTMENTS
        return HOUSES
    if any(math.dist(p, s) < 45 for s in near.around(near.street, p)):
        return HOUSES
    return RURAL


if __name__ == "__main__":
    for region, details in REGIONS.items():
        survey(region, details, Path(sys.argv[1]))
