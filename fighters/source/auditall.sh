#!/bin/bash
# the audit in four parallel parts. usage: auditall.sh who
who=$1; L=$(../venv/bin/python -c "
import importlib; a = importlib.import_module('${who}_anim'); n = list(a.CLIPS); print(' '.join(','.join(n[i::4]) for i in range(4)))" | tail -1); i=0
for q in $L; do (timeout 560 ../venv/bin/python audit.py $who $q 1 > au_${who}_$i.txt 2>&1) & i=$((i+1)); done; wait
cat au_${who}_?.txt | grep -v " clean$" | cut -c1-330
