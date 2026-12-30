#!/usr/bin/env python3
"""Generate a fresh short countdown to verify real system delivery after installation."""
import argparse
import json
import time
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('--seconds', type=int, default=120)
parser.add_argument('--output', default='dist/notification-test.json')
parser.add_argument('--cooldowns', action='store_true', help='Test both helpers together 5 seconds after the upgrade and the Clock Tower 15 seconds after it.')
args = parser.parse_args()
if not 10 <= args.seconds <= 3600:
    parser.error('seconds must be between 10 and 3600')
data = {
    'tag': '#TEST0001',
    'timestamp': int(time.time()),
    'buildings': [
        {'data': 1000001, 'lvl': 16},
        {'data': 1000015, 'lvl': 1, 'cnt': 5},
        {'data': 1000008, 'lvl': 20, 'timer': args.seconds},
    ],
}
if args.cooldowns:
    data['buildings2'] = [{'data': 1000039, 'lvl': 8}]
    data['boosts'] = {'clocktower_cooldown': args.seconds + 15}
    data['helpers'] = [
        {'data': 93000000, 'lvl': 8, 'helper_cooldown': args.seconds + 5},
        {'data': 93000001, 'lvl': 4, 'helper_cooldown': args.seconds + 5},
    ]
path = Path(args.output)
path.parent.mkdir(parents=True, exist_ok=True)
path.write_text(json.dumps(data, ensure_ascii=False, indent=2))
print(f'{path}: test village only; import within {args.seconds} seconds, then lock the phone.')
