"""Check the city index offline. Pass a path to CN.zip to verify district sources.

Added districts use GeoNames ADM3 reference points, rounded to 0.001 degrees,
and short Chinese names with normalized pinyin. Each cn- ID ends in the GeoNames ID.
Source: https://download.geonames.org/export/dump/CN.zip (CN.txt, 2026-12-30).
GeoNames, CC BY 4.0 https://creativecommons.org/licenses/by/4.0/
"""
import argparse
import json
import plistlib
import re
import zipfile
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('geonames', nargs='?', type=Path, help='GeoNames CN.zip')
args = parser.parse_args()
root = Path(__file__).resolve().parents[1] / 'weather/weather'
areas = plistlib.loads((root / 'area.plist').read_bytes())
index = root / 'Coordinates.json'
coordinates = json.loads(index.read_text()) if index.exists() else {}
codes = {a['areaid'] for a in areas}
assert len(codes) == len(areas)
assert codes == coordinates.keys(), codes ^ coordinates.keys()
assert len({(a['provcn'], a['districtcn'], a['namecn']) for a in areas}) == len(areas)
districts = {a['areaid']: a for a in areas if a['areaid'].startswith('cn-')}
assert len(codes - districts.keys()) == 2565
parents = {(a['provcn'], a['namecn']): a for a in areas if a['districtcn'] == a['namecn']}
for key, area in districts.items():
    assert re.fullmatch(r'cn-[0-9]+', key) and re.fullmatch('[a-z]+', area['nameen']), area
    parent = parents[area['provcn'], area['districtcn']]
    assert area['districten'] == parent['nameen'] and area['proven'] == parent['proven'], area
for city, names in {
    '深圳': '南山 福田 罗湖 盐田 宝安 龙岗 龙华 坪山 光明 大鹏新区',
    '广州': '海珠 天河 黄埔 越秀 荔湾 白云 南沙 番禺 从化 增城 花都',
}.items():
    present = {a['namecn'] for a in areas if a['districtcn'] == city and a['provcn'] == '广东'}
    assert set(names.split()) <= present, (city, set(names.split()) - present)
for key, (lat, lon) in coordinates.items():
    assert 3 < lat < 55 and 72 < lon < 136, (key, lat, lon)
for city, province, lat, lon in [
    ('深圳','广东',22.55,114.07), ('北京','北京',39.90,116.40),
    ('朝阳','北京',39.95,116.50), ('朝阳','辽宁',41.57,120.45),
    ('西安','陕西',34.26,108.94), ('上海','上海',31.22,121.46),
    ('重庆','重庆',29.56,106.55), ('苏州','江苏',31.30,120.60),
    ('广州','广东',23.12,113.25), ('成都','四川',30.67,104.07),
    ('南山','广东',22.56,113.95), ('海珠','广东',23.10,113.25)
]:
    code, = [a['areaid'] for a in areas if a['provcn'] == province and a['namecn'] == city]
    x, y = coordinates[code]
    assert abs(x-lat) < 0.15 and abs(y-lon) < 0.15, (city, x, y)
if args.geonames:
    remaining = {key[3:].encode(): key for key in districts}
    with zipfile.ZipFile(args.geonames) as archive, archive.open('CN.txt') as rows:
        for line in rows:
            key = remaining.pop(line.split(b'\t', 1)[0], None)
            if key is None:
                continue
            fields = line.decode('utf-8').split('\t')
            name = districts[key]['namecn']
            assert fields[7:9] == ['ADM3', 'CN'], key
            assert {name, name + '区'} & set(fields[3].split(',')), (key, name)
            assert coordinates[key] == [round(float(x), 3) for x in fields[4:6]], key
    assert not remaining, remaining
    print(f'PASS {len(districts)} district names and coordinates verified against GeoNames')
print(f'PASS {len(codes)} city IDs and regional spot checks')
