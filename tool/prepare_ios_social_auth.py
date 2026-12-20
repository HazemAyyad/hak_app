"""Create matching native and Flutter configuration for the HAK iOS build."""

import json
import os
from pathlib import Path
import re


root = Path(__file__).resolve().parents[1]
keys = (
    'HAQ_GOOGLE_WEB_CLIENT_ID',
    'HAQ_GOOGLE_IOS_CLIENT_ID',
    'HAQ_FACEBOOK_APP_ID',
    'HAQ_FACEBOOK_CLIENT_TOKEN',
)
values = dict((key, os.environ.get(key, '').strip()) for key in keys)
oauth_pattern = r'[A-Za-z0-9_-]+\.apps\.googleusercontent\.com'
patterns = (oauth_pattern, oauth_pattern, r'[1-9][0-9]*', r'[A-Za-z0-9_-]+')
invalid = [key for key, pattern in zip(keys, patterns) if not re.fullmatch(pattern, values[key])]
if invalid:
    raise SystemExit('Missing or invalid HAK iOS configuration: ' + ', '.join(invalid))
if values[keys[0]] == values[keys[1]]:
    raise SystemExit('Set separate Google OAuth clients for web and iOS.')

callback = '.'.join(reversed(values['HAQ_GOOGLE_IOS_CLIENT_ID'].split('.')))
native = {**values, 'HAQ_GOOGLE_IOS_CALLBACK_SCHEME': callback}
(root / 'ios/Flutter/SocialAuth.local.xcconfig').write_text(
    ''.join(f'{key} = {value}\n' for key, value in native.items()), encoding='utf-8'
)
output = root / '.dart_tool/haq-ios-auth-defines.json'
output.parent.mkdir(exist_ok=True)
output.write_text(json.dumps(values), encoding='utf-8')
print('HAK iOS sign-in configuration is ready. Use --dart-define-from-file=.dart_tool/haq-ios-auth-defines.json.')
