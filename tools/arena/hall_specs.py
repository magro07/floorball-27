#!/usr/bin/env python3
"""Hallentypen, Materialien und Teamzuordnung. Ausführen schreibt assets/data/halls.json:
    python3 tools/arena/hall_specs.py
build_hall.py liest dieselben Angaben für die Geometrie. Keine Halle bildet ein echtes Gebäude nach.
Koordinaten: Feld x +-20, z +-10; z- ist die Fernseite, die Sendekamera steht auf z+."""
import json, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

BASE_MATS = {
    "board_foot": {"tex": "mat_steel", "rough": 0.55, "metal": 0.7},
    "stand_concrete": {"tex": "mat_concrete", "tint": "#6c6e72", "rough": 0.88},
    "aisle_step": {"color": "#54565c", "rough": 0.8},
    "rail_steel": {"tex": "mat_steel", "rough": 0.35, "metal": 0.9},
    "wall_a": {"tex": "mat_wall", "tint": "#dbd1ab", "rough": 0.8},
    "wall_b": {"tex": "mat_panel", "tint": "#b0a68a", "rough": 0.55},
    "wall_trim": {"tex": "mat_wood", "tint": "#8f6640", "rough": 0.5},
    "wall_niche": {"color": "#ecead8", "rough": 0.6},
    "door_frame": {"color": "#6c6860", "rough": 0.5},
    "door_leaf": {"color": "#b4b0a4", "rough": 0.45},
    "roof_sheet": {"color": "#d8d8d4", "rough": 0.7},
    "wood_ceiling": {"tex": "mat_wood", "tint": "#b68a5c", "rough": 0.6},
    "truss_steel": {"tex": "mat_steel", "rough": 0.5, "metal": 0.5},
    "lamp_emission": {"color": "#ffffff", "emis": "#fffaf0", "energy": 6.0},
    "lamp_housing": {"color": "#141416", "rough": 0.5},
    "hoop_board": {"color": "#efefef", "rough": 0.3},
    "hoop_mark": {"color": "#b81712", "rough": 0.4},
    "hoop_ring": {"color": "#d85a10", "rough": 0.4},
    "hall_signs": {"tex": "hall_signs", "rough": 0.6, "double": True},
    "cube_housing": {"color": "#0c0d10", "rough": 0.45},
    "cube_led": {"color": "#101010", "emis": "#f2241c", "energy": 2.0},
    "bench_wood": {"tex": "mat_wood", "tint": "#b08a58", "rough": 0.5},
    "bench_frame": {"tex": "mat_steel", "rough": 0.4, "metal": 0.85},
    "chair_black": {"color": "#08080a", "rough": 0.55},
    "table_wood": {"tex": "mat_wood", "tint": "#8f6640", "rough": 0.45},
    "banner_cloth": {"tex": "banners_atlas", "rough": 0.8, "double": True},
    "bottle_red": {"color": "#c01820", "rough": 0.3},
    "bottle_blue": {"color": "#1a48b4", "rough": 0.3},
    "bottle_clear": {"color": "#d0dce0", "rough": 0.2},
    "towel": {"tex": "mat_towel", "rough": 1.0, "double": True},
    "towel_b": {"tex": "mat_towel", "tint": "#6d8fb4", "rough": 1.0, "double": True},
    "towel_c": {"tex": "mat_towel", "tint": "#8d9096", "rough": 1.0, "double": True},
    "bag_dark": {"color": "#141822", "rough": 0.75},
    "window_glass": {"tex": "mat_sky", "unshaded": True, "energy": 1.25},
    "window_frame": {"color": "#40444a", "rough": 0.5},
    "sun_patch": {"color": "#ffdca8", "alpha": 0.2, "blend": "add", "unshaded": True},
    "curtain": {"tex": "mat_curtain", "tint": "#7b8a8c", "rough": 0.95, "double": True},
    "brick": {"tex": "mat_brick", "rough": 0.85},
    "wall_bars": {"tex": "mat_wood", "tint": "#d0a874", "rough": 0.5},
    "baffle": {"color": "#e8e8e6", "rough": 0.8},
    "seat_a": {"tex": "mat_seat_navy", "rough": 0.6},
    "seat_b": {"tex": "mat_seat_red", "rough": 0.6},
    "hall_strip": {"color": "#050d1a", "emis": "#4090ff", "energy": 3.0},
    "monitor_screen": {"color": "#050508", "emis": "#4080f0", "energy": 2.0},
}

LIGHT = {"ambient": "#f1f1ec", "energy": 0.66, "key": "#fffaf2", "key_energy": 0.44, "key_rot": [-84, 18], "shadow": 0.3,
         "saturation": 0.94, "contrast": 1.0, "exposure": 1.0, "background": "#d8d6cc", "lamp_gain": 0.34}


def strips(xs, zs, hx=2.4, hz=0.14):
    return [[x, z, hx, hz] for x in xs for z in zs]


HALLS = {
    # Die Schulhalle aus dem Stream: Standard und Maßstab.
    "schule": {
        "name": "Schulsporthalle", "hx": 24.0, "zf": -13.5, "zn": 13.5, "ceil": 9.5, "roof": "flach", "bench": 1,
        "walls": [[0, 3.0, "wall_b", 5.0], [3.0, 3.25, "wall_trim", 1.0], [3.25, 9.5, "wall_a", 6.0]],
                "floor": {"base": "#8ca0b0", "detail": "floor_detail", "tile": 3.0, "lines": "schule", "rough": 0.36},
        "boards": {"bg": "#0e0e10", "text": "#f2f3f5"},
        "crowd": [{"kind": "galerie", "side": 1, "rows": 3, "n": 61}],
        "hoops": [[-15, "f"], [0, "f"], [15, "f"], [0, "l"], [0, "r"]],
        "doors": [[-9.5, "f"], [11.0, "f"], [-16.5, "n"], [16.0, "n"]],
        "niches": True,
        "signs": [["f", -12.6, -8.6, 3.4, 4.5, 0], ["f", 5.6, 9.6, 3.4, 4.5, 1], ["f", -21.8, -17.8, 3.4, 4.5, 1], ["f", 17.8, 21.8, 3.4, 4.5, 0],
                  ["f", -7.0, -4.2, 7.0, 8.2, 2], ["f", 3.0, 5.8, 7.0, 8.2, 4], ["f", 11.0, 14.6, 7.0, 8.2, 3], ["f", -16.0, -12.4, 7.0, 8.2, 5],
                  ["l", -5.0, 5.0, 3.6, 6.1, 3], ["r", -8.0, -3.0, 5.0, 6.2, 5]],
        "banners": [["f", -2.8, 3.3, 5.5], ["f", 2.8, 3.3, 5.5], ["f", -16.8, 3.4, 5.6], ["f", 13.2, 3.4, 5.6], ["f", 19.2, 6.0, 8.3], ["f", -20.0, 6.0, 8.3], ["f", 7.6, 5.0, 6.9], ["f", -9.2, 5.0, 6.9]],
        "score": {"kind": "tafel", "side": "f", "x": 0.0, "y": 7.3, "w": 2.6},
        "cam": {"y": 5.5, "z": 13.42, "fov": 44.0, "near": 0.3, "rail": 0.0},
        "lamps": strips([-18, -9, 0, 9, 18], [-10, -5, 0, 5, 10]),
        "sound": {"rt60": 1.8, "size": 0.55, "bright": 0.5, "note": "Schulhalle, Bezugswert der Tonseite"},
    },
    # Lang und hoch, Trennvorhänge zu den Nachbarfeldern, Oberlichter, Teleskoptribüne auf der Fernseite.
    "dreifach": {
        "name": "Dreifachhalle", "hx": 25.2, "zf": -15.0, "zn": 13.6, "ceil": 10.5, "roof": "flach", "bench": 1,
        "walls": [[0, 2.6, "wall_b", 5.0], [2.6, 10.5, "wall_a", 6.0]],
        "mats": {"wall_a": {"tint": "#e9ecea"}, "wall_b": {"tint": "#a8814e", "tex": "mat_wood"}, "roof_sheet": {"color": "#f0f0ee"},
                 "curtain": {"tint": "#59707a"}, "bench_wood": {"tint": "#c9a57a"}},
        "floor": {"base": "#6f9a8f", "detail": "floor_detail", "tile": 3.0, "lines": "dreifach", "rough": 0.4},
        "boards": {"bg": "#f2f3f5", "text": "#143c78"},
        "crowd": [{"kind": "teleskop", "side": -1, "rows": 5, "n": 150, "x0": -19.0, "x1": 19.0}],
        "curtains": {"x": 25.0, "rolled": [-8.3, 8.3]},
        "windows": [{"side": "f", "n": 10, "x0": -24.0, "x1": 24.0, "y0": 6.6, "y1": 9.2, "gap": 0.35}],
        "sun": [-0.34, -1.0, 0.72],
        "hoops": [[0, "f"]],
        "doors": [],
        "signs": [["f", -6.6, -2.6, 3.4, 4.5, 3], ["f", 2.6, 6.6, 3.4, 4.5, 5], ["f", -16.0, -12.0, 3.4, 4.5, 2], ["f", 12.0, 16.0, 3.4, 4.5, 0]],
        "banners": [["f", -10.6, 3.2, 5.6], ["f", 9.0, 3.2, 5.6], ["f", -21.6, 3.2, 5.6], ["f", 20.0, 3.2, 5.6], ["f", -9.0, 3.2, 5.6], ["f", 10.6, 3.2, 5.6], ["f", -20.0, 3.2, 5.6], ["f", 21.6, 3.2, 5.6]],
        "score": {"kind": "tafel", "side": "f", "x": 0.0, "y": 5.4, "w": 2.8},
        "cam": {"y": 5.6, "z": 13.5, "fov": 44.0, "near": 0.3, "rail": 0.0},
        "lamps": strips([-18, -6, 6, 18], [-11, -5, 1, 7], 3.0, 0.2),
        "light": {"ambient": "#eef2f4", "energy": 0.7, "key": "#fff4e0", "key_energy": 0.5, "key_rot": [-62, 200], "saturation": 0.96, "background": "#e0e4e4"},
        "sound": {"rt60": 2.3, "size": 0.75, "bright": 0.45, "note": "groß und lang, Vorhänge schlucken die Höhen"},
    },
    # Dunkle Decke, Holzlamellen, steile Tribüne auf der Fernseite, Videowand an der Stirn.
    "verein": {
        "name": "Vereinsarena", "hx": 23.6, "zf": -20.5, "zn": 12.6, "ceil": 11.0, "roof": "lamellen", "bench": 1,
        "walls": [[0, 11.0, "wall_a", 6.0]],
        "mats": {"wall_a": {"tint": "#3b4048"}, "roof_sheet": {"color": "#1c1e24"}, "seat_a": {"tint": "#d43030", "tex": "mat_seat_navy"},
                 "wall_trim": {"tint": "#c89a64"}, "stand_concrete": {"tint": "#70747c"}, "slat_wall": {"tex": "mat_slats", "tint": "#c89a64", "rough": 0.6},
                 "lamp_emission": {"energy": 7.0}},
        "floor": {"base": "#3f4c5e", "detail": "floor_detail", "tile": 3.0, "lines": "verein", "rough": 0.3},
        "boards": {"bg": "#f2f3f5", "text": "#c01c1c"},
        "crowd": [{"kind": "tribuene", "side": -1, "rows": 9, "n": 340, "x0": -21.0, "x1": 21.0, "seat": "seat_a"}],
        "slats": ["n", "l", "r"],
        "doors": [[-17.0, "n"], [17.0, "n"]],
        "signs": [["n", -8.0, -4.0, 6.8, 7.9, 0], ["n", 4.0, 8.0, 6.8, 7.9, 1], ["r", -9.0, -5.0, 4.0, 5.1, 3], ["r", 5.0, 9.0, 4.0, 5.1, 2]],
        "banners": [["l", -9.0, 3.6, 6.2], ["l", 9.0, 3.6, 6.2], ["r", -2.0, 3.6, 6.2], ["r", 2.0, 3.6, 6.2], ["n", -1.4, 3.2, 5.6], ["n", 1.4, 3.2, 5.6], ["l", -11.2, 3.6, 6.2], ["l", 11.2, 3.6, 6.2]],
        "score": {"kind": "video", "side": "l", "x": 0.0, "y": 5.0, "w": 7.2},
        "cam": {"y": 6.2, "z": 12.5, "fov": 45.0, "near": 0.3, "rail": 0.0},
        "lamps": strips([-16, -8, 0, 8, 16], [-14, -8, -2, 4, 10], 3.2, 0.12), "lamp_y": 10.15,
        "light": {"ambient": "#e9eef8", "energy": 0.56, "key": "#f4f8ff", "key_energy": 0.56, "shadow": 0.36, "saturation": 1.02, "contrast": 1.04, "background": "#1c1e24", "lamp_gain": 0.42},
        "sound": {"rt60": 1.4, "size": 0.6, "bright": 0.4, "note": "Lamellen und Publikum dämpfen"},
    },
    # Niedrige Satteldecke aus Holz, hohe Fenster mit Sonne, Klinker, Sprossenwand, Holzbänke für wenige Leute.
    "alt": {
        "name": "Alte Turnhalle", "hx": 22.6, "zf": -13.6, "zn": 12.8, "ceil": 11.2, "eave": 6.4, "roof": "sattel", "bench": 1,
        "walls": [[0, 2.5, "brick", 3.0], [2.5, 2.7, "wall_trim", 1.0], [2.7, 11.2, "wall_a", 6.0]],
        "mats": {"wall_a": {"tint": "#e8dcc0"}, "brick": {"tint": "#a65a44"}, "bench_wood": {"tint": "#9c7448"}, "wall_trim": {"tint": "#6e4a2c"}},
        "floor": {"base": "#a07a4e", "detail": "mat_parquet", "tile": 2.6, "lines": "alt", "rough": 0.5},
        "boards": {"bg": "#26221e", "text": "#d8d0bc"},
        "crowd": [{"kind": "wandbank", "side": -1, "rows": 2, "n": 44, "x0": -17.0, "x1": 17.0}],
        "windows": [{"side": "f", "n": 8, "x0": -20.0, "x1": 20.0, "y0": 2.9, "y1": 5.9, "gap": 2.4, "bars": 3}],
        "sun": [0.3, -1.0, 0.95],
        "wall_bars": [["l", -9.0, 9.0], ["r", -9.0, 9.0]],
        "hoops": [[0, "l"], [0, "r"]],
        "doors": [[-20.0, "n"], [20.0, "n"]],
        "signs": [["n", -6.5, -2.5, 3.3, 4.4, 1]],
        "banners": [["l", -4.5, 2.9, 5.2], ["l", 4.5, 2.9, 5.2], ["r", -4.5, 2.9, 5.2], ["r", 4.5, 2.9, 5.2], ["n", 3.0, 2.9, 5.2], ["n", 8.0, 2.9, 5.2], ["n", -8.6, 2.9, 5.2], ["n", -12.0, 2.9, 5.2]],
        "score": {"kind": "holz", "side": "r", "x": 0.0, "y": 7.2, "w": 2.2},
        "cam": {"y": 5.1, "z": 12.72, "fov": 46.0, "near": 0.3, "rail": 0.0},
        "lamps": [[x, z, 0.5, 0.5] for x in (-16, -8, 0, 8, 16) for z in (-6, 6)],
        "lamp_y": 7.2,
        "light": {"ambient": "#f2e8d8", "energy": 0.6, "key": "#ffe6c0", "key_energy": 0.6, "key_rot": [-46, 196], "shadow": 0.4, "saturation": 1.0, "contrast": 1.04, "background": "#c8b89c", "lamp_gain": 0.3},
        "sound": {"rt60": 2.6, "size": 0.45, "bright": 0.65, "note": "hart und hallig, wenig Dämpfung, Holz und Klinker"},
    },
    # Helles Parkett, Tonnendach mit Lichtband, Glasfront an der Stirn, Bänke auf der Fernseite.
    "parkett": {
        "name": "Parketthalle", "hx": 24.4, "zf": -13.4, "zn": 13.0, "ceil": 11.5, "eave": 7.0, "roof": "tonne", "bench": -1,
        "walls": [[0, 3.2, "wall_b", 4.0], [3.2, 11.5, "wall_a", 6.0]],
        "mats": {"wall_a": {"tint": "#f2f2ee"}, "wall_b": {"tint": "#c19a6c", "tex": "mat_wood"}, "roof_sheet": {"color": "#f4f4f2"}},
        "floor": {"base": "#d0a76e", "detail": "mat_parquet", "tile": 2.6, "lines": "parkett", "rough": 0.32},
        "boards": {"bg": "#7c1420", "text": "#f6f2ea"},
        "crowd": [{"kind": "galerie", "side": 1, "rows": 4, "n": 130}],
        "windows": [{"side": "r", "n": 5, "x0": -11.0, "x1": 11.0, "y0": 0.7, "y1": 6.4, "gap": 0.3, "bars": 2}],
        "sun": [-0.75, -1.0, 0.25],
        "hoops": [[0, "l"]],
        "doors": [[-13.0, "f"], [13.0, "f"]],
        "signs": [["f", -19.0, -13.0, 4.4, 6.0, 3], ["f", 13.0, 19.0, 4.4, 6.0, 2], ["f", -5.0, 5.0, 4.4, 6.0, 0], ["l", -9.0, -4.0, 4.0, 5.2, 4]],
        "banners": [["f", -8.0, 3.8, 6.4], ["f", 8.0, 3.8, 6.4], ["f", -10.0, 3.8, 6.4], ["f", 10.0, 3.8, 6.4], ["l", 3.4, 3.8, 6.4], ["l", 7.0, 3.8, 6.4], ["l", -11.0, 3.8, 6.4], ["l", 9.0, 3.8, 6.4]],
        "score": {"kind": "tafel", "side": "l", "x": 0.0, "y": 8.0, "w": 3.0},
        "cam": {"y": 5.6, "z": 12.95, "fov": 44.0, "near": 0.3, "rail": 0.0},
        "lamps": strips([-16, 0, 16], [-5.5, 5.5], 6.0, 0.8),
        "light": {"ambient": "#fff6ea", "energy": 0.68, "key": "#fff0d8", "key_energy": 0.52, "key_rot": [-60, 112], "saturation": 1.0, "background": "#ececE4", "lamp_gain": 0.5},
        "sound": {"rt60": 2.0, "size": 0.6, "bright": 0.7, "note": "Parkett klingt heller, Tonnendach bündelt"},
    },
    # Roter Kunststoffbelag, Sichtbeton, Stahlbinder, Stehplatzblock hinter einem Tor.
    "rotbelag": {
        "name": "Stadtsporthalle", "hx": 29.0, "zf": -13.2, "zn": 13.2, "ceil": 10.0, "roof": "binder", "bench": 1,
        "walls": [[0, 2.2, "wall_b", 4.0], [2.2, 10.0, "wall_a", 6.0]],
        "mats": {"wall_a": {"tex": "mat_concrete", "tint": "#c8c8c2"}, "wall_b": {"tint": "#2c4c7c"}, "roof_sheet": {"color": "#c0c2c4"}, "truss_steel": {"tint": "#3c5c88"}},
        "floor": {"base": "#a84c3c", "detail": "floor_detail", "tile": 2.0, "lines": "rotbelag", "rough": 0.46},
        "boards": {"bg": "#f2d21c", "text": "#141416"},
        "crowd": [{"kind": "stirn", "side": 1, "rows": 7, "n": 210}],
        "hoops": [[-14, "f"], [14, "f"], [14, "n"], [-14, "n"]],
        "doors": [[0.0, "f"], [0.0, "n"], [-24.0, "f"]],
        "signs": [["f", -9.0, -3.5, 3.0, 4.3, 2], ["f", 3.5, 9.0, 3.0, 4.3, 3], ["f", 18.0, 23.0, 3.0, 4.3, 1], ["n", -9.0, -4.0, 5.6, 6.8, 5], ["n", 4.0, 9.0, 5.6, 6.8, 4]],
        "banners": [["f", -1.2, 5.2, 7.6], ["f", 1.2, 5.2, 7.6], ["f", -12.0, 5.2, 7.6], ["f", 12.0, 5.2, 7.6], ["f", -21.0, 5.2, 7.6], ["f", 21.0, 5.2, 7.6], ["l", -3.0, 3.0, 5.4], ["l", 3.0, 3.0, 5.4]],
        "score": {"kind": "tafel", "side": "l", "x": 0.0, "y": 5.0, "w": 3.2},
        "cam": {"y": 5.8, "z": 13.1, "fov": 44.0, "near": 0.3, "rail": 0.0},
        "lamps": [[x, z, 0.7, 0.7] for x in (-20, -10, 0, 10, 20) for z in (-8, 0, 8)], "lamp_y": 7.8,
        "light": {"ambient": "#f4efe8", "energy": 0.62, "key": "#fff0dc", "key_energy": 0.46, "contrast": 1.02, "background": "#c0c0bc", "lamp_gain": 0.26},
        "sound": {"rt60": 2.1, "size": 0.65, "bright": 0.45, "note": "Beton, Belag dämpft den Ball"},
    },
    # Grüner Belag, Holzverkleidung, Fensterband auf der Kameraseite, Galerie gegenüber, Bänke gegenüber der Kamera.
    "gruenbelag": {
        "name": "Stadtparkhalle", "hx": 23.4, "zf": -13.4, "zn": 12.9, "ceil": 9.0, "roof": "flach", "bench": -1,
        "walls": [[0, 9.0, "wall_a", 5.0]],
        "mats": {"wall_a": {"tex": "mat_panel", "tint": "#d0ac80"}, "roof_sheet": {"color": "#e4e0d8"}},
        "floor": {"base": "#4d8a68", "detail": "floor_detail", "tile": 3.0, "lines": "gruenbelag", "rough": 0.42},
        "boards": {"bg": "#14361f", "text": "#f2efe4"},
        "crowd": [{"kind": "galerie", "side": -1, "rows": 3, "n": 90}],
        "windows": [{"side": "l", "n": 4, "x0": -9.0, "x1": 9.0, "y0": 4.8, "y1": 7.8, "gap": 0.4}],
        "sun": [0.9, -1.0, -0.1],
        "hoops": [[-20.5, "n"], [20.5, "n"]],
        "doors": [[-12.0, "n"], [12.0, "n"]],
        "signs": [["n", -7.0, -3.0, 4.2, 5.3, 2], ["n", 3.0, 7.0, 4.2, 5.3, 0], ["r", -5.0, 5.0, 3.6, 5.4, 5]],
        "banners": [["n", 8.0, 3.0, 5.4], ["n", -8.0, 3.0, 5.4], ["r", -7.0, 3.0, 5.4], ["r", 7.0, 3.0, 5.4], ["l", -11.0, 2.6, 4.6], ["l", 11.0, 2.6, 4.6], ["r", 9.0, 3.0, 5.4], ["r", -9.0, 3.0, 5.4]],
        "score": {"kind": "tafel", "side": "r", "x": 0.0, "y": 6.8, "w": 2.6},
        "cam": {"y": 5.3, "z": 12.84, "fov": 45.0, "near": 0.3, "rail": 0.0},
        "lamps": strips([-16, 0, 16], [-9, -3, 3, 9], 4.0, 0.2),
        "light": {"ambient": "#f6f0e4", "energy": 0.64, "key": "#fff0d4", "key_energy": 0.5, "key_rot": [-58, 262], "saturation": 1.0, "background": "#c8bca4", "lamp_gain": 0.3},
        "sound": {"rt60": 1.6, "size": 0.5, "bright": 0.5, "note": "Holz dämpft, warm"},
    },
    # Große Arena aus dem frühen Stand, nur für Finalspiele.
    "finale": {
        "name": "Finalarena", "hx": 23.5, "zf": -13.5, "zn": 13.5, "ceil": 20.0, "roof": "arena", "bench": 1, "bowl": True,
        "mats": {"lamp_emission": {"emis": "#fff8e6", "energy": 14.0}, "bench_wood": {"tint": "#30343c"},
                 "wall_a": {"tint": "#3a4254"}, "wall_b": {"tint": "#141a28"}, "roof_sheet": {"color": "#23262e"}, "truss_steel": {"metal": 0.85}},
        "floor": {"base": "#26324a", "detail": "floor_detail", "tile": 3.0, "lines": "finale", "rough": 0.3},
        "boards": {"bg": "#0e1420", "text": "#f2f3f5"},
        "crowd": [{"kind": "schuessel"}],
        "score": {"kind": "wuerfel"},
        "cam": {"y": 11.2, "z": 26.2, "fov": 26.5, "near": 13.0, "rail": 12.5},
        "lamps": [[-20 + i * 4, s * 7.5, 0.5, 0.5] for i in range(11) for s in (-1, 1)] + [[-24 + i * 8, s * 19.0, 1.3, 0.8] for i in range(7) for s in (-1, 1)]
                 + [[-24 + i * 8, s * 33.0, 1.8, 1.2] for i in range(7) for s in (-1, 1)],
        "lamp_half": 64.0, "lamp_y": 14.0,
        "light": {"ambient": "#cfd8e8", "energy": 0.42, "key": "#fff6ea", "key_energy": 0.92, "key_rot": [-79, 24], "shadow": 0.72, "tone": "filmic",
                  "saturation": 0.98, "contrast": 1.05, "background": "#05070c", "floods": True, "fog": 0.0028, "lamp_gain": 1.0},
        "sound": {"rt60": 3.2, "size": 1.0, "bright": 0.4, "note": "große Halle mit vielen Menschen, PA-Stimme"},
    },
}

BENCH_Z = 11.05
SIT_H = 0.33
BENCH_X = (4.9, 8.1, 11.3)
BENCH_TILT = ((0.03, 0.0), (-0.02, 0.06), (0.05, -0.04))
PEN_X = 2.62


def bench_seats(s):
    """[team, x, y, z, yaw]: Team 0 auf der linken Seite. yaw dreht die Figur (Blick +Z) zum Feld."""
    import math
    out = []
    for team, sx in enumerate((-1, 1)):
        for x, (tilt, dz) in zip(BENCH_X, BENCH_TILT):
            bx = sx * x
            for lx in (-1.05, -0.35, 0.35, 1.05):
                yaw = math.pi - tilt if s > 0 else -tilt
                out.append([team, round(bx + lx * math.cos(tilt), 3), SIT_H, round(s * (BENCH_Z + dz) + lx * math.sin(tilt), 3), round(yaw, 4)])
    return out


def penalty_seats(s):
    """Strafbänke neben dem Zeitnehmertisch: je Team zwei Plätze, [x, y, z, yaw]."""
    import math
    yaw = math.pi if s > 0 else 0.0
    return [[[sx * (PEN_X + d), SIT_H, round(s * BENCH_Z, 3), round(yaw, 4)] for d in (-0.34, 0.34)] for sx in (-1, 1)]


# Zuordnung nach team.arena: gleiche Halle für gleiche Spielstätte.
TEAM_HALL = {
    "Schulzentrum Achter de Weiden": "schule", "Stadtparkhalle": "gruenbelag", "Sporthalle Havelland-Grundschule": "schule",
    "Sporthalle Hoheluft": "schule", "Schlossteichhalle": "parkett", "": "dreifach", "Sporthalle am Rabet": "rotbelag",
    "Sportpark Nord": "verein", "Sporthalle West": "rotbelag", "Sporthalle Gemeinschaftsschule Campus Cordis": "schule",
    "Bildungscampus Riem": "dreifach", "Sportzentrum Kaufering": "dreifach", "Sporthalle Holzstraße": "alt",
    "Sporthalle Rennbahnstraße": "dreifach", 'Sporthalle "Unter den Zindeln"': "alt", "Stadthalle": "parkett", "Tallinnhalle": "gruenbelag",
    "Sportpark Preungesheim": "verein", "Leibnizschule": "schule", "Mehrzweckhalle Kirch-/Pohl-Göns": "gruenbelag",
    "Sportzentrum Eiche Horn": "rotbelag", "ASV-Halle": "verein", "Bezirkssportanlage Nord-Ost": "dreifach",
    "Guts-Muths Turnhalle": "alt", "Sporthalle Kochstedt": "alt", "Stadtsporthalle": "rotbelag",
    "Universitätssporthalle": "parkett", "Von-Steuben-Gesamtschule": "schule",
}


def spec(id_):
    h = dict(HALLS[id_])
    light = dict(LIGHT)
    light.update(h.get("light", {}))
    h["light"] = light
    mats = {k: dict(v) for k, v in BASE_MATS.items()}
    for k, v in h.get("mats", {}).items():
        mats.setdefault(k, {}).update(v)
    h["mats"] = mats
    return h


def write_json():
    t = json.load(open(os.path.join(ROOT, "assets", "data", "teams.json")))
    teams = t if isinstance(t, list) else t.get("teams", list(t.values()))
    out = {"default": "schule", "final": "finale", "types": {}, "teams": {}}
    for id_ in HALLS:
        h = spec(id_)
        s = h["bench"]
        g = next((c for c in h["crowd"] if c["kind"] == "galerie"), None)
        h["room"] = {"z0": h["zf"] - (4.0 if g and g["side"] < 0 else 0.0), "z1": h["zn"] + (4.0 if g and g["side"] > 0 else 0.0), "eave": h.get("eave", h["ceil"])}
        if h.get("bowl"):
            h["room"] = {"z0": -28.0, "z1": 28.0, "eave": 16.5}
        h["bench_seats"] = bench_seats(s)
        h["penalty"] = penalty_seats(s)
        h["coach_z"] = s * 10.5
        h["sticks_z"] = [s * 10.68, s * 10.03]
        for k in ("walls", "doors", "signs", "banners", "hoops", "windows", "slats", "wall_bars", "niches", "curtains"):
            h.pop(k, None)
        out["types"][id_] = h
    for x in teams:
        out["teams"][str(x["id"])] = TEAM_HALL[x["arena"]]
    with open(os.path.join(ROOT, "assets", "data", "halls.json"), "w") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    print("halls.json", len(out["types"]), "Hallen,", len(out["teams"]), "Teams")


if __name__ == "__main__":
    write_json()
