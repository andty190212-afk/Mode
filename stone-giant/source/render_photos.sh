#!/bin/bash
# final photos: hero, whole figure, four sides, four close-ups
cd "$(dirname "$0")"; PY=${PY:-python}
run() { "$@" 2>&1 | grep -E "shot|rror" | grep -v CUEW; }
NOBASE=1 run $PY render.py F hero 1600 1600 64 hero
run $PY render.py F figure 1280 1600 52 hero
run $PY render.py F t_q1,t_left,t_back,t_right 640 800 28 studio
run $PY render.py F c_face,c_snake,c_hand,c_fist 640 640 30 studio
echo FINALDONE
