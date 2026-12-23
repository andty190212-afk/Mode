#!/bin/bash
# how far forearms and wrists turn in all clips, four parts at once. usage: turnall.sh who
who=$1; export NUMBA_THREADING_LAYER=workqueue NUMBA_NUM_THREADS=1; mapfile -t L < <(../venv/bin/python -c "
import ${who}_anim as a; n = list(a.CLIPS); [print(','.join(n[i::4])) for i in range(4)]")
for i in 0 1 2 3; do ../venv/bin/python wrung.py $who "${L[$i]}" > wr_$i.txt 2>&1 & done; wait; cat wr_?.txt | sort | grep -v "sum *-\?[0-9]*\.\. *-\?[0-9]*$"; cat wr_?.txt | wc -l
