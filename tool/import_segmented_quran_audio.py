"""Import verse boundaries, without copying or modifying recitation audio.

Luhaidan: its3li/quran-word-timings v1.0.0 (CC0), matched MP3Quran audio.
Juhani: MP3Quran read 62, matched MP3Quran recordings.
"""
import argparse
import concurrent.futures
import hashlib
import json
import pathlib
import time
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[1]
CATALOG = ROOT / 'assets/quran/audio_catalog.json'
QURAN = json.loads((ROOT / 'assets/quran/quran.json').read_text(encoding='utf-8'))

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
        timings = fetch(f'https://www.mp3quran.net/api/v3/ayat_timing?surah={surah}&read=62')
        # The API includes an introduction/basmalah row numbered zero.
        rows = sorted((r for r in timings if int(r['ayah']) > 0), key=lambda r: int(r['ayah']))
        if [int(r['ayah']) for r in rows] != list(range(1, count + 1)):
            # Read 62 currently has only 165 of An-Nisa's 176 timings.
            # Its QUL copy also runs beyond the audio duration. Keep the
            # existing individual ayah files for this surah rather than
            # assigning an incorrect Quran passage to an ayah number.
            if surah != 4 or len(rows) != 165:
                raise ValueError(f'Incomplete Juhani surah {surah}')
            print('An-Nisa: retained individual ayah files (incomplete provider timings)', flush=True)
        else:
            ranges = [[r['start_time'], r['end_time']] for r in rows]
            if surah == 2:
                alignment = json.loads((ROOT / 'tool/data/juhany_baqarah_alignment.json').read_text(encoding='utf-8'))
                signature = hashlib.sha256(json.dumps(ranges, separators=(',', ':')).encode()).hexdigest()
                if signature != alignment['provider_ranges_sha256'] or len(alignment['ranges']) != count:
                    raise ValueError('Juhani Baqarah timings changed: revalidate the recording alignment')
                ranges = alignment['ranges']
            result['juhany'] = ranges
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
    if 'juhany' in readers:
        reads = fetch('https://www.mp3quran.net/api/v3/ayat_timing/reads')
        matched = next(r for r in reads if int(r['id']) == 62)
        if matched['folder_url'] != 'https://cdn.mp3quran.net/audio/abdullah-juhani/r1/' or int(matched['soar_count']) != 114:
            raise ValueError('Changed Juhani timing source')
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        chapters = dict(pool.map(lambda s: chapter(s, readers), range(1, 115)))
    data = json.loads(CATALOG.read_text(encoding='utf-8'))
    for identity, name, server, source in [
        ('juhany', 'عبدالله الجهني', 'https://cdn.mp3quran.net/audio/abdullah-juhani/r1/', 'https://www.mp3quran.net/api/v3/ayat_timing?read=62'),
        ('luhaydan', 'محمد اللحيدان', 'https://cdn.mp3quran.net/audio/muhammad-luhaidan/r1/', 'https://github.com/its3li/quran-word-timings/tree/v1.0.0'),
    ]:
        if identity not in readers:
            continue
        entry = next((e for e in data['everyAyah'] if e['id'] == identity), None)
        if entry is None:
            entry = {'id': identity, 'name': name, 'quality': 'حفص عن عاصم'}
            data['everyAyah'].append(entry)
        version = 'juhany-mp3quran-aligned-2026-12-01' if identity == 'juhany' else 'luhaydan-segments-2026-12-01'
        entry.update(clipServer=server, updated=version, timingSource=source,
                     surahClips={s: chapters[s][identity] for s in chapters if identity in chapters[s]})
        if identity == 'juhany':
            entry['timingExceptions'] = {'4': 'Individual EveryAyah files: MP3Quran read 62 timings are incomplete.'}
            entry['timingCorrections'] = {'2': 'tool/data/juhany_baqarah_alignment.json'}
            # The long MP3 can seek several seconds late on Android. This
            # individual file contains 387 ms before the verified boundary.
            entry['verseFileClips'] = {'2:25': [387, 28762]}
    CATALOG.write_text(json.dumps(data, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
    print(f'Imported 114 surahs for {", ".join(readers)}.', flush=True)
