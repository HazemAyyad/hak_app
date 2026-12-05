"""Import verse boundaries, without copying or modifying recitation audio.

Luhaidan: its3li/quran-word-timings v1.0.0 (CC0), matched MP3Quran audio.
Juhani: Ayah Android audio catalog, matched Ayah version 2 recordings.
"""
import argparse
import concurrent.futures
import json
import pathlib
import time
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[1]
CATALOG = ROOT / 'assets/quran/audio_catalog.json'
QURAN = json.loads((ROOT / 'assets/quran/quran.json').read_text(encoding='utf-8'))

JUHANY_TIMINGS = json.loads((ROOT / 'tool/data/juhany_ayah_timings.json').read_text(encoding='utf-8'))

def fetch(url):
    for attempt in range(3):
        try:
            request = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0'})
            with urllib.request.urlopen(request, timeout=35) as response:
                return json.load(response)
        except Exception:
            if attempt == 2:
                raise
            time.sleep(1)

def chapter(surah, readers):
    count = QURAN['surahs'][surah - 1]['ayahCount']
    result = {}
    if 'luhaydan' in readers:
        luhaidan = fetch(f'https://raw.githubusercontent.com/its3li/quran-word-timings/v1.0.0/data/muhammad-al-luhaidan/quran-com/{surah:03}.json')
        rows = sorted(luhaidan['verse_timings'], key=lambda x: int(x['verse_key'].split(':')[1]))
        if len(rows) != count or [r['verse_key'] for r in rows] != [f'{surah}:{i}' for i in range(1, count + 1)]:
            raise ValueError(f'Incomplete Luhaidan surah {surah}')
        result['luhaydan'] = [[r['timestamp_from'], r['timestamp_to']] for r in rows]
    if 'juhany' in readers:
        bounds = JUHANY_TIMINGS[str(surah)]
        if len(bounds) != count + 1:
            raise ValueError(f'Incomplete Juhani surah {surah}')
        result['juhany'] = [list(pair) for pair in zip(bounds, bounds[1:])]
    for name, ranges in result.items():
        previous = 0
        for start, end in ranges:
            if not (0 <= start < end and start >= previous):
                raise ValueError(f'Invalid {name} boundaries in surah {surah}: {start}, {end}, {previous}')
            previous = end
    print(f'Validated surah {surah}', flush=True)
    return str(surah), result

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--reader', action='append', choices=['juhany', 'luhaydan'])
    readers = parser.parse_args().reader or ['juhany', 'luhaydan']
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        chapters = dict(pool.map(lambda s: chapter(s, readers), range(1, 115)))
    data = json.loads(CATALOG.read_text(encoding='utf-8'))
    for identity, name, server, source in [
        ('juhany', 'عبدالله الجهني', 'https://audio.ayah.app/juhany/', 'https://ayah.app/'),
        ('luhaydan', 'محمد اللحيدان', 'https://cdn.mp3quran.net/audio/muhammad-luhaidan/r1/', 'https://github.com/its3li/quran-word-timings/tree/v1.0.0'),
    ]:
        if identity not in readers:
            continue
        entry = next((e for e in data['everyAyah'] if e['id'] == identity), None)
        if entry is None:
            entry = {'id': identity, 'name': name, 'quality': 'حفص عن عاصم'}
            data['everyAyah'].append(entry)
        version = 'juhany-ayah-v2' if identity == 'juhany' else 'luhaydan-segments-2026-12-01'
        entry.update(clipServer=server, updated=version, timingSource=source,
                     surahClips={s: chapters[s][identity] for s in chapters if identity in chapters[s]})
        if identity == 'juhany':
            entry['file_version'] = 2
            entry['quality'] = '64 kbps'
            for stale_key in ('folder', 'verseFileClips', 'timingExceptions', 'timingCorrections'):
                entry.pop(stale_key, None)
    CATALOG.write_text(json.dumps(data, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
    print(f'Imported 114 surahs for {", ".join(readers)}.', flush=True)
