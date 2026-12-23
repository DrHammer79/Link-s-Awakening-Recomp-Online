"""tools/coop_tests/late_ghost.py <port> <room code> <relay log>: online_late.sh's third player, a script instead of a
game. Joins the Co-op Randomizer session, gets ready, and in its lobby reports spots as used (FLAG_SET): some before Bob
is in the lobby, some after. The flags are the test seed's own, picked by what lies there (rando/LaoTest/seed.json).
Prints them as shell variables."""
import json
import os
import re
import struct
import sys
import time

sys.path.insert(0, 'tools/coop_tests')
from relay_parity import hello, parse_session, session  # noqa: E402

port, code, log = int(sys.argv[1]), sys.argv[2].encode(), sys.argv[3]
seed = json.load(open('rando/LaoTest/seed.json', encoding='utf8'))
placed = seed['decisions']['placements']
chests = [(r[1], int(r[5])) for r in (x.split('\t') for x in seed['tables']['tracker']) if r[0] == 'C' and r[6] == 'chest']


# (not a chest the test's save has opened already: the event flags at 0x5dc0, a bit each)
save = open(os.path.join(os.environ.get('SEED', 'build/save_seed'), 'savedata0.bin'), 'rb').read()


def spots(*starts):
    return [f for name, f in chests if 0 < f < 2048 and not save[0x5dc0 + f // 8] >> f % 8 & 1 and placed.get(name, '').startswith(starts)]


keys, owned, shared = spots('key-D'), spots('blue-tunic', 'red-tunic', 'medicine'), spots('rupee-', 'seashell')
early = {'KEY_EARLY': keys[0], 'OWN_EARLY': owned[0], 'SHARED_EARLY': shared[0]}
late = {'KEY_LIVE': keys[1], 'SHARED_LIVE': shared[1]}
for k, f in {**early, **late}.items():
    print(f'{k}={f}', flush=True)


def wait_for(pattern, seconds, c=None):
    for i in range(seconds):
        if re.search(pattern, open(log, encoding='utf8', errors='replace').read()):
            return True
        if c and i % 10 == 0:
            c.send(b'\x07' + struct.pack('<I', 1))
        time.sleep(1)
    return False


def used(c, flags):
    for f in flags:
        c.send(b'\x03' + struct.pack('<I', f))


_, _, token, password, lobby = parse_session(session(port, 3, code, name=b'Ghost', mode=2))
session(port, 5, code, token=token, name=b'Ghost', mode=2, ready=True)
wait_for(f'join \\d+ Alice lobby {lobby.decode()} ', 90)
c = hello(port, b'Ghost', lobby, password)
time.sleep(12)  # (Alice in play, her list of spots read)
used(c, early.values())
if wait_for(f'join \\d+ Bob lobby {lobby.decode()} ', 200, c):
    time.sleep(12)
    used(c, late.values())
    for _ in range(3):
        c.send(b'\x07' + struct.pack('<I', 1))
        time.sleep(10)
c.close()
