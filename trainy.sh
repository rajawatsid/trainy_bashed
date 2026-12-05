#!/bin/bash

clear
tput civis

SPEED=0.1
FRAME=0
WIDTH=$(tput cols)

trap 'tput cnorm; clear; exit' INT

# track of the pattern ====
TRACK=""
for ((i=0; i<100; i++))
do
    TRACK="${TRACK}===|"
done

while true
do
    # wheel look for this frame
    if [ $((FRAME % 2)) -eq 0 ]; then
        WHEEL="+"
    else
        WHEEL="x"
    fi

    LINE1='   _____ '
    LINE2=' _|   []|__||'
    LINE3="|_{${WHEEL}}----{${WHEEL}}_\\ "


    tput cup 5 2
    echo "$LINE1"
    tput cup 6 2
    echo "$LINE2"
    tput cup 7 2
    echo "$LINE3"

    OFFSET=$((FRAME % 4))
    tput cup 8 0
    echo "${TRACK:$OFFSET:$WIDTH}"

    FRAME=$((FRAME + 1))
    sleep $SPEED
done