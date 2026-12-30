"""Check city coverage and catch accidentally swapped or ambiguous coordinates."""
import json
import plistlib
from pathlib import Path

root = Path(__file__).resolve().parents[1] / 'weather/weather'
areas = plistlib.loads((root / 'area.plist').read_bytes())
index = root / 'Coordinates.json'
coordinates = json.loads(index.read_text()) if index.exists() else {}
codes = {a['areaid'] for a in areas}
assert len(codes) == len(areas)
assert codes <= coordinates.keys(), f"{len(codes - coordinates.keys())} cities without coordinates"
for key, (lat, lon) in coordinates.items():
    assert 3 < lat < 55 and 72 < lon < 136, (key, lat, lon)
for city, province, lat, lon in [
    ('深圳','广东',22.55,114.07), ('北京','北京',39.90,116.40),
    ('朝阳','北京',39.95,116.50), ('朝阳','辽宁',41.57,120.45),
    ('西安','陕西',34.26,108.94), ('上海','上海',31.22,121.46),
    ('重庆','重庆',29.56,106.55), ('苏州','江苏',31.30,120.60),
    ('广州','广东',23.12,113.25), ('成都','四川',30.67,104.07)
]:
    code, = [a['areaid'] for a in areas if a['provcn'] == province and a['namecn'] == city]
    x, y = coordinates[code]
    assert abs(x-lat) < 0.15 and abs(y-lon) < 0.15, (city, x, y)
print(f'PASS {len(codes)} city IDs and regional spot checks')
