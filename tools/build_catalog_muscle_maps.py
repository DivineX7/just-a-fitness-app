"""Render offline muscle region diagrams for exercises without movement art."""

import hashlib
import json
import re
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "assets" / "catalog"
SCALE = 2
WIDTH, HEIGHT = 460, 412
PRIMARY, SECONDARY = "#27675C", "#ABCFC3"
BACKGROUND, OUTLINE, TEXT = "#F5F9F7", "#B6C7C2", "#1F3930"
BODY, INACTIVE = "#E8F0ED", "#DCE7E3"

# Each shape defines one half of a stylized figure. Points use the body's
# center line as x=0. The left half is a reflection of the right half.
BODY_SHAPE = """
M 0 48 C 5 48 10 46 12 41 L 13 40
C 16 46 17 51 24 55 C 34 57 42 57 46 64
C 51 68 51 82 54 95 L 61 119
C 62 124 64 131 68 139 L 76 161
C 79 168 79 171 78 175 L 80 181
C 82 185 80 190 77 191 C 75 191 72 188 70 183
L 69 178 C 63 178 63 172 64 169
L 53 147 C 49 139 45 131 44 125
L 37 109 C 34 102 32 96 32 88
C 31 98 28 111 27 123 C 26 135 28 142 30 151
C 34 166 32 185 28 203 L 23 228
C 22 233 24 237 25 242 C 29 254 26 264 23 276
L 20 296 C 19 302 22 306 26 310
C 29 314 27 317 22 318 L 10 318
C 6 317 5 313 7 308 L 8 299
L 7 278 C 6 265 7 252 8 243
C 9 237 8 233 7 227 L 4 200
C 3 191 2 181 0 178 Z
"""

REGIONS = {
    "front": {
        "neck": "M 3 49 C 7 49 10 47 12 45 L 16 53 24 57 Q 12 61 3 56 Z",
        "front_shoulder": "M 30 60 Q 44 60 48 69 Q 50 75 45 83 L 35 81 Q 34 72 30 60 Z",
        "upper_chest": "M 3 60 Q 12 63 22 59 L 28 62 32 70 Q 16 74 3 69 Z",
        "lower_chest": "M 3 71 Q 19 77 32 72 L 34 83 Q 20 94 3 86 Z",
        "upper_arm": "M 37 85 Q 43 88 47 83 Q 50 97 55 113 L 50 118 Q 43 114 37 96 Z",
        "forearm": "M 51 122 L 56 119 Q 66 137 74 163 L 68 165 Q 61 148 53 137 Q 50 130 51 122 Z",
        "diaphragm": "M 2 87 Q 8 87 14 90 L 13 95 Q 8 93 2 93 Z",
        "abdominal": "M 2 97 Q 8 95 14 97 L 15 115 Q 15 135 10 151 L 2 156 Z",
        "serratus": "M 17 93 L 30 88 29 98 21 107 17 105 Z",
        "side_abdominal": "M 17 109 Q 23 108 28 101 L 27 115 Q 23 141 17 145 L 14 147 Q 19 118 17 109 Z",
        "front_hip": "M 11 151 Q 19 147 25 137 L 28 152 Q 25 165 17 171 L 12 169 Z",
        "inner_thigh": "M 7 164 Q 13 175 18 174 Q 15 201 10 221 L 7 208 4 190 Q 4 174 7 164 Z",
        "front_thigh": "M 26 155 Q 32 167 28 189 Q 25 207 21 222 L 13 225 Q 18 207 20 180 Q 22 169 26 155 Z",
        "shin": "M 12 241 Q 19 244 21 239 Q 26 255 20 274 L 16 295 11 296 Q 9 272 10 257 Z",
    },
    "back": {
        "neck": "M 3 48 Q 9 48 13 44 L 16 52 Q 11 57 3 58 Z",
        "trapezius_upper": "M 3 60 Q 12 58 16 53 L 27 58 Q 29 62 28 69 L 18 77 3 74 Z",
        "trapezius_middle": "M 3 77 L 18 80 28 72 28 80 Q 25 86 14 92 L 3 92 Z",
        "trapezius_lower": "M 3 95 Q 16 96 20 90 Q 13 107 3 116 Z",
        "rear_shoulder": "M 31 60 Q 43 61 48 69 Q 51 77 45 82 L 37 83 30 74 Z",
        "rotator": "M 30 79 L 36 85 33 92 25 94 19 94 Q 29 87 30 79 Z",
        "side_back": "M 23 96 Q 31 95 33 90 Q 29 110 26 122 L 24 130 Q 15 126 11 117 Z",
        "lower_back": "M 3 118 L 9 117 Q 13 126 22 132 L 24 140 Q 13 141 3 152 Z",
        "upper_arm": "M 37 86 Q 44 86 48 82 Q 50 97 55 112 L 50 117 Q 42 110 37 96 Z",
        "forearm": "M 51 121 L 56 118 Q 66 139 74 162 L 68 165 60 148 Q 53 136 51 121 Z",
        "outer_hip": "M 14 145 Q 20 142 26 141 L 29 151 Q 24 154 16 156 Z",
        "glutes": "M 3 153 Q 16 157 28 153 Q 33 164 30 172 Q 20 180 9 173 L 3 169 Z",
        "back_thigh": "M 8 177 Q 18 185 30 175 Q 29 193 22 218 L 14 225 Q 9 216 8 203 L 6 190 Z",
        "upper_calf": "M 11 239 Q 16 246 21 238 Q 28 248 25 259 L 22 272 Q 17 279 11 271 Q 8 259 11 239 Z",
        "lower_calf": "M 11 273 Q 17 281 22 274 L 17 294 11 295 Z",
    },
}

# Deep and closely adjacent muscles are shown in their approximate region.
MUSCLE_REGIONS = {
    "biceps_brachii": ("front.upper_arm",),
    "biceps_long_head": ("front.upper_arm",),
    "biceps_short_head": ("front.upper_arm",),
    "brachialis": ("front.upper_arm",),
    "brachioradialis": ("front.forearm",),
    "calves": ("back.upper_calf", "back.lower_calf"),
    "delt_anterior": ("front.front_shoulder",),
    "delt_lateral": ("front.front_shoulder", "back.rear_shoulder"),
    "delt_posterior": ("back.rear_shoulder",),
    "deltoid": ("front.front_shoulder", "back.rear_shoulder"),
    "diaphragm": ("front.diaphragm",),
    "erector_spinae": ("back.lower_back",),
    "forearms": ("front.forearm", "back.forearm"),
    "gastrocnemius": ("back.upper_calf",),
    "gluteus_maximus": ("back.glutes",),
    "gluteus_medius": ("back.outer_hip",),
    "gluteus_minimus": ("back.outer_hip",),
    "hamstring_complex": ("back.back_thigh",),
    "hamstrings": ("back.back_thigh",),
    "hip_adductors": ("front.inner_thigh",),
    "hip_flexors": ("front.front_hip",),
    "latissimus_dorsi": ("back.side_back",),
    "neck": ("front.neck", "back.neck"),
    "neck_extensors": ("back.neck",),
    "neck_flexors": ("front.neck",),
    "obliques": ("front.side_abdominal",),
    "obliques_external": ("front.side_abdominal",),
    "pecs_clavicular": ("front.upper_chest",),
    "pecs_sternocostal": ("front.lower_chest",),
    "pectoralis_major": ("front.upper_chest", "front.lower_chest"),
    "pectoralis_minor": ("front.upper_chest", "front.lower_chest"),
    "quadratus_lumborum": ("back.lower_back",),
    "quadriceps": ("front.front_thigh",),
    "rectus_abdominis": ("front.abdominal",),
    "rectus_femoris": ("front.front_thigh",),
    "rhomboids": ("back.trapezius_middle",),
    "rotator_cuff": ("back.rotator",),
    "serratus_anterior": ("front.serratus",),
    "soleus": ("back.lower_calf",),
    "teres_major": ("back.rotator",),
    "tibialis_anterior": ("front.shin",),
    "transversus_abdominis": ("front.abdominal", "front.side_abdominal"),
    "trapezius": ("back.trapezius_upper", "back.trapezius_middle", "back.trapezius_lower"),
    "traps_lower": ("back.trapezius_lower",),
    "traps_middle": ("back.trapezius_middle",),
    "traps_upper": ("back.trapezius_upper",),
    "triceps_brachii": ("back.upper_arm",),
    "triceps_lateral_head": ("back.upper_arm",),
    "triceps_long_head": ("back.upper_arm",),
    "wrist_extensors": ("back.forearm",),
    "wrist_flexors": ("front.forearm",),
}

PATH_TOKEN = re.compile(r"[MCLQZ]|-?\d+(?:\.\d+)?")


def points_for(path, x0, y0, direction):
    """Approximate the short cubic and quadratic paths for Pillow."""
    tokens = iter(PATH_TOKEN.findall(path))
    vertices = []
    command = next(tokens)
    while command != "Z":
        coords = []
        token = next(tokens)
        while token not in "MCLQZ":
            coords.append(float(token))
            token = next(tokens)
        while coords:
            if command in ("M", "L"):
                vertices.append(tuple(coords[:2]))
                coords = coords[2:]
            else:
                degree = 2 if command == "Q" else 3
                controls = [vertices[-1], *zip(coords[0:degree * 2:2], coords[1:degree * 2:2])]
                coords = coords[degree * 2:]
                for step in range(1, 13):
                    fraction = step / 12
                    interpolated = controls
                    for _ in range(degree):
                        interpolated = [
                            (left[0] * (1 - fraction) + right[0] * fraction,
                             left[1] * (1 - fraction) + right[1] * fraction)
                            for left, right in zip(interpolated, interpolated[1:])
                        ]
                    vertices.append(interpolated[0])
        command = token
    return [((x0 + direction * x) * SCALE, (y0 + y) * SCALE) for x, y in vertices]


def muscle_regions(muscles):
    return {region for muscle in muscles for region in MUSCLE_REGIONS[muscle]}


def label_font(size):
    for font in ("DejaVuSans.ttf", "segoeui.ttf", "Arial.ttf"):
        try:
            return ImageFont.truetype(font, size * SCALE)
        except OSError:
            continue
    raise OSError("Install DejaVu Sans, Segoe UI or Arial to render German labels.")


def render_primary_secondary(primary, secondary):
    image = Image.new("RGB", (WIDTH * SCALE, HEIGHT * SCALE), BACKGROUND)
    draw = ImageDraw.Draw(image)
    regular = label_font(17)
    small = label_font(15)
    for view, x, label in (("front", 124, "Vorderseite"), ("back", 336, "Rückseite")):
        y = 16
        right = points_for(BODY_SHAPE, x, y, 1)
        left = points_for(BODY_SHAPE, x, y, -1)
        draw.polygon(right + left[::-1], fill=BODY, outline=OUTLINE, width=SCALE)
        draw.rounded_rectangle(
            ((x - 16) * SCALE, (y + 3) * SCALE, (x + 16) * SCALE, (y + 44) * SCALE),
            radius=15 * SCALE, fill=BODY, outline=OUTLINE, width=SCALE,
        )
        for region, path in REGIONS[view].items():
            key = f"{view}.{region}"
            fill = PRIMARY if key in primary else SECONDARY if key in secondary else INACTIVE
            for direction in (-1, 1):
                draw.polygon(points_for(path, x, y, direction), fill=fill)
        draw.text((x * SCALE, 352 * SCALE), label, font=regular, fill=TEXT, anchor="mm")

    for x, fill, label in (
        (82, PRIMARY, "Hauptmuskeln"),
        (260, SECONDARY, "Nebenmuskeln"),
    ):
        draw.rounded_rectangle(
            (x * SCALE, 379 * SCALE, (x + 15) * SCALE, 394 * SCALE),
            radius=3 * SCALE, fill=fill,
        )
        draw.text(((x + 24) * SCALE, 387 * SCALE), label, font=small, fill=TEXT, anchor="lm")
    return image.resize((WIDTH, HEIGHT), Image.Resampling.LANCZOS)


def main():
    rows = json.loads((CATALOG / "exercises.json").read_text(encoding="utf-8"))
    index = CATALOG / "exercise_images.json"
    previous_images = json.loads(index.read_text(encoding="utf-8"))
    images = {
        exercise_id: [image for image in entries if image.get("kind") != "muscle_map"]
        for exercise_id, entries in previous_images.items()
    }
    diagrams = set()
    diagram_count = 0
    for row in rows:
        exercise_id = row["sourceId"]
        if images.get(exercise_id):
            continue
        details = row["details"]
        primary = muscle_regions(details["primaryMuscles"])
        secondary = muscle_regions(details["secondaryMuscles"]) - primary
        key = json.dumps([sorted(primary), sorted(secondary)])
        name = f"muscle-map-{hashlib.sha256(key.encode()).hexdigest()[:16]}.webp"
        if name not in diagrams:
            render_primary_secondary(primary, secondary).save(
                CATALOG / "images" / name, quality=87, method=5,
            )
            diagrams.add(name)
        images[exercise_id] = [{
            "asset": f"assets/catalog/images/{name}",
            "author": "Fitness-App",
            "license": "CC BY-SA 4.0",
            "licenseUrl": "https://creativecommons.org/licenses/by-sa/4.0/",
            "source": "Schematische Muskelregionen nach OpenExerciseDB",
            "kind": "muscle_map",
        }]
        diagram_count += 1
    entries = json.dumps(images, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    index.write_text(entries + "\n", encoding="utf-8")
    generated_assets = CATALOG / "images"
    for asset in generated_assets.glob("muscle-map-*.webp"):
        if asset.name not in diagrams and re.fullmatch(r"muscle-map-[a-f0-9]{16}\.webp", asset.name):
            asset.unlink()
    print(f"{diagram_count} muscle-map entries using {len(diagrams)} offline assets")


if __name__ == "__main__":
    main()
