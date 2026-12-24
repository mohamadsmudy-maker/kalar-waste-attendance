#!/usr/bin/env python3
"""نەخشەی کۆڵانەکانی کەلار: assets/data/kalar_streets.json دروست دەکاتەوە.

سەرچاوە: OpenStreetMap (ODbL)، لە هەناردەی ڕۆژانەی HOT بۆ ڕێگاکانی عێراق:
  https://production-raw-data-api.s3.amazonaws.com/ISO3/IRQ/roads/lines/hotosm_irq_roads_lines_geojson.zip

بەکارهێنان (دوای کردنەوەی zip ـەکە):
  python3 tool/kalar_streets.py hotosm_irq_roads_lines_geojson.geojson

شێوەی فایلەکە: [[ژمارەی ڕێگا، ناو یان null، [lat, lng, lat, lng, …]], …]
"""
import json
import sys
from pathlib import Path

# سنووری کەلار: باشوور، ڕۆژئاوا، باکوور، ڕۆژهەڵات
SOUTH, WEST, NORTH, EAST = 34.575, 45.255, 34.690, 45.390

# ئەو ڕێگایانەی ئۆتۆمبێلی خۆڵ پێیاندا دەڕوات (نەک ڕێگای پیادە یان ژێر دروستکردن)
KINDS = {
    "primary", "secondary", "tertiary", "unclassified", "residential",
    "living_street", "service", "road", "trunk", "pedestrian",
}
OUT = Path(__file__).resolve().parent.parent / "assets/data/kalar_streets.json"


def main(src: str) -> None:
    rows = []
    with open(src, encoding="utf-8") as f:
        for line in f:
            line = line.strip().rstrip(",")
            if not line.startswith('{ "type": "Feature"'):
                continue
            j = json.loads(line)
            p, pts = j["properties"], j["geometry"]["coordinates"]
            if j["geometry"]["type"] != "LineString" or p["highway"] not in KINDS:
                continue
            lng, lat = [c[0] for c in pts], [c[1] for c in pts]
            if max(lng) < WEST or min(lng) > EAST or max(lat) < SOUTH or min(lat) > NORTH:
                continue
            flat = [round(v, 6) for c in pts for v in (c[1], c[0])]
            rows.append([int(p["osm_id"]), p.get("name:ku") or p.get("name"), flat])
    rows.sort(key=lambda r: r[0])
    OUT.write_text(json.dumps(rows, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"{len(rows)} streets, {OUT.stat().st_size // 1024} KB -> {OUT}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
