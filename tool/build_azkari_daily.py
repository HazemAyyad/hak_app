"""Apply the reviewed Azkari 3.8.47 morning/evening snapshot, offline."""
import hashlib
import json
import re

SNAPSHOT_SHA256 = '8ce61d0a07b9f66fabfae0af05b30ff4e08a99377be7a4599cd6495623b2a0f1'

# Explicit correspondence to the previous daily catalog, for existing counts.
# Split cards inherit the count of the complete passage previously read.
LEGACY = [75, 76, 76, 76, 77, 79, 87, 80, 81, 83, 86, 78, 90, 94,
          82, 82, 84, 88, 89, 85, 97, 98, None, None, None, None, 92, None, 91]


def apply_azkari_daily(payload, root, verses):
    path = root / 'tool/religious_sources/azkari-morning-evening.json'
    assert hashlib.sha256(path.read_bytes()).hexdigest() == SNAPSHOT_SHA256
    snapshot = json.loads(path.read_text(encoding='utf-8'))
    assert snapshot['apk_sha256'] == '93ba0f46f8325203301d3a00d537e489aec8185be91e6ca66fbdc6173b04b7cc'
    originals = {item['id']: item for item in payload['items']}
    groups = {group['id']: group for group in payload['groups']}
    for category, name in [(0, 'morning'), (1, 'evening')]:
        group = groups[f'daily:{name}']
        rows = [row for row in snapshot['rows'] if row['zikirlr_title_fk'] == category]
        assert len(rows) == (29 if category == 0 else 30)
        ids = []
        for position, row in enumerate(rows):
            key = f'azkari-{row["_id"]:03}'
            legacy_position = position if category == 0 or position == 0 else position - 1
            legacy = None if category == 1 and position == 1 else LEGACY[legacy_position]
            # #97 was absent from morning; no earlier morning count exists.
            if category == 0 and legacy == 97:
                legacy = None
            scripture_keys = None
            if position == 0:
                scripture_keys = ['2:255']
            elif category == 1 and position == 1:
                scripture_keys = ['2:285', '2:286']
            elif legacy_position in [1, 2, 3]:
                surah = 111 + legacy_position
                scripture_keys = [f'{surah}:{a}' for a in range(1, {112: 4, 113: 5, 114: 6}[surah] + 1)]
            text, scripture = row['txt'], []
            if scripture_keys:
                canonical = ' '.join(verses[k] for k in scripture_keys)
                text = f'﴿{canonical}﴾'
                scripture = [{'keys': scripture_keys, 'text': canonical}]
            item = {
                'id': key, 'source_id': row['_id'], 'chapter': 27,
                'title': group['title'], 'text': text, 'preface': row['prfx'] or '',
                'target': row['count'], 'audio_url': None,
                'source': f'أذكاري • {group["title"]}',
                'source_url': 'https://play.google.com/store/apps/details?id=com.mbh.azkari',
                'haq_content_id': '', 'scripture': scripture,
                'benefit': row['note'] or '',
            }
            if legacy is not None:
                item['legacy_id'] = f'hisn-api-{legacy:03}'
            # Reuse a recording only for the same complete words. Never attach
            # a morning variant or a three-surah recording to a different card.
            candidate = originals.get(f'hisn-api-{legacy:03}') if legacy else None
            if position == 0:
                item['audio_url'] = originals['hisn-api-075']['audio_url']
            elif candidate and not scripture:
                source_text = candidate['text'].replace('((', '').replace('))', '')
                source_text = re.sub(r'\[.*?\]', '', source_text, flags=re.S)
                source_text = re.sub(r'\([^()]*\)', '', source_text)
                normalize = lambda value: ''.join(c for c in value if '\u0621' <= c <= '\u064a' and c != '\u0640')
                if normalize(source_text) == normalize(text):
                    item['audio_url'] = candidate['audio_url']
            payload['items'].append(item)
            ids.append(key)
        group['item_ids'] = ids
    payload['daily_reference'] = {
        'package': snapshot['package'], 'version': snapshot['version'],
        'apk_sha256': snapshot['apk_sha256'], 'database_sha256': snapshot['database_sha256'],
        'snapshot_sha256': SNAPSHOT_SHA256,
        'quran_text': 'canonical-haq',
    }
    payload['version'] = '2026-11-16.1'
