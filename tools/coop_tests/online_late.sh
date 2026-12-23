#!/bin/bash
# tools/coop_tests/online_late.sh: a player who joins a Co-op Randomizer session late, and which spots are used up for the
# others (runtime/hle/laonline_v12.c world_load). Two copies of the game on this PC (Alice, Bob), a script as a third
# player (late_ghost.py) and the stand-in relay (port 47636). Needs rando/LaoTest (online_seed.sh's head says how).
# Alice hosts, the script joins and reports three chests opened: a rupee / seashell one, a Small Key's and one with an
# item its finder keeps (a tunic, medicine). Then Bob joins, and two more are reported: a Small Key's and a rupee's.
# Expected: the rupee / seashell chests used up for both; the first key's for Alice alone (Bob wasn't there to get the
# key); the second key's for both; the tunic's for nobody. Prints PASS / FAIL for each.
cd "$(git rev-parse --show-toplevel)" || exit 1
[ -f laonline.ini ] && { echo "a laonline.ini in the checkout would override the modes: move it away"; exit 1; }
[ -f rando/LaoTest/seed.json ] || { echo "no rando/LaoTest: see the top of online_seed.sh"; exit 1; }
PORT=${PORT:-47636}
fail=0
check() { if (eval "$2"); then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi; }
rm -rf logs dev-events-log.txt laonline-*.txt laonline-*.jsonl laonline-*.log
rm -f build/test_ini/late_alice.ini build/test_ini/late_bob.ini
python -u tools/laonline_relay.py $PORT > build/relay_late.log 2>&1 &
RELAY=$!
sleep 1
TITLE=$(python -c "
s=[f'{f}:L:10,{f}:R:10' for f in range(400, 1400, 90)] + [f'{f}:A:8' for f in range(1400, 1800, 100)]
print(','.join(s))")
run() {  # <id> <seconds> <name> <plan>
    rm -rf build/save_$1; mkdir -p build/save_$1/save_0; cp ${SEED:-build/save_seed}/* build/save_$1/save_0/
    tools/coop_tests/run_test.sh $1 $2 LARECOMP_SAVE_DIR=build/save_$1 LARECOMP_HIDDEN=1 "LARECOMP_INPUT=$TITLE" \
        LAONLINE_SERVER=127.0.0.1:$PORT LAONLINE_NAME=$3 LAONLINE_TEST_LOBBY=$4 LARECOMP_RANDO_SEED=LaoTest > /dev/null 2>&1
}
run late_alice 330 Alice host &
CODE=
for i in $(seq 1 150); do
    CODE=$(grep -oE "session host [A-Z0-9]{6}" build/relay_late.log | head -1 | cut -d' ' -f3)
    [ -n "$CODE" ] && break
    sleep 1
done
[ -n "$CODE" ] && {
    python -u tools/coop_tests/late_ghost.py $PORT $CODE build/relay_late.log > build/late_flags.txt 2>&1 &
    for i in $(seq 1 90); do [ "$(grep -c '^flag .* from 1' build/relay_late.log)" -ge 3 ] && break; sleep 1; done
    run late_bob 110 Bob "join:$CODE"  # (its end stops Alice's too)
}
wait $(jobs -p | grep -v "^$RELAY$")
kill $RELAY 2>/dev/null
grep -E '^[A-Z_]+=[0-9]+$' build/late_flags.txt > build/late_vars.sh; . build/late_vars.sh
used() { grep -c "^.*TEAM .*(flag $1) " laonline-world-log.txt 2>/dev/null; }  # (both copies write this one file)
check "Bob joined after the first chests" 'grep -qE "join [0-9]+ Bob lobby V10-$CODE.rando .* [1-9][0-9]* flags" build/relay_late.log'
check "a shared item's chest: used up for both (flag $SHARED_EARLY)" '[ "$(used $SHARED_EARLY)" = 2 ]'
check "a Small Key's chest, opened before Bob came: Alice's only (flag $KEY_EARLY)" '[ "$(used $KEY_EARLY)" = 1 ]'
check "an item its finder keeps: used up for nobody (flag $OWN_EARLY)" '[ "$(used $OWN_EARLY)" = 0 ]'
check "opened while both were there: used up for both (flags $KEY_LIVE, $SHARED_LIVE)" '[ "$(used $KEY_LIVE)" = 2 ] && [ "$(used $SHARED_LIVE)" = 2 ]'
check "no crash" '! grep -qE "FATAL|\[crash\]" build/run_late_alice.log build/run_late_bob.log'
grep -hE "share the world" build/run_late_alice.log build/run_late_bob.log | head -4
cp laonline-world-log.txt build/late_world_log.txt 2>/dev/null
rm -rf logs dev-events-log.txt laonline-*.txt laonline-*.jsonl laonline-*.log
exit $fail
