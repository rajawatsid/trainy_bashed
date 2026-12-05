#!/bin/bash

clear
tput civis

SPEED=0.1
FRAME=0
WIDTH=$(tput cols)

HEALTH=100
FUEL=100
SCRAP=0
KILLS=0
DISTANCE=0

# zombie
ZALIVE=0        # 0 = no zombie, 1 = zombie on screen
ZX=0            # zombie column

# message shown after a hit
MSG=""
MSGTIMER=0

trap 'tput cnorm; clear; exit' INT

TRACK=""
for ((i=0; i<100; i++))
do
    TRACK="${TRACK}===|"
done

# the game runs while we have health AND fuel
while [ $HEALTH -gt 0 ] && [ $FUEL -gt 0 ]
do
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

    # track
    OFFSET=$((FRAME % 4))
    tput cup 8 0
    echo "${TRACK:$OFFSET:$WIDTH}"

    # zombie
    if [ $ZALIVE -eq 0 ]; then
        # no zombie: 1 in 20 chance to spawn one each frame
        if [ $((RANDOM % 20)) -eq 0 ]; then
            ZALIVE=1
            ZX=$((WIDTH - 4))
        fi
    else
        # zombie walks left 2 columns per frame
        ZX=$((ZX - 2))

        # draw 
        tput cup 7 $ZX
        echo -n "Z  "

        if [ $ZX -le 17 ]; then
            # erase zombie
            tput cup 7 17
            echo -n "   "

            ZALIVE=0
            KILLS=$((KILLS + 1))
            SCRAP=$((SCRAP + 3))
            MSG="SPLAT! +3 scrap"
            MSGTIMER=10

            # 1 in 4 chance the zombie also hurts the train
            if [ $((RANDOM % 4)) -eq 0 ]; then
                HEALTH=$((HEALTH - 5))
                MSG="SPLAT! +3 scrap ... but damage done -5 health"
            fi
        fi
    fi

    # hitting message
    tput cup 3 2
    printf "%-45s" "$MSG"
    if [ $MSGTIMER -gt 0 ]; then
        MSGTIMER=$((MSGTIMER - 1))
        if [ $MSGTIMER -eq 0 ]; then
            MSG=""
        fi
    fi


    DISTANCE=$((DISTANCE + 1))

    # burn 1 fuel every 10 frames
    if [ $((FRAME % 10)) -eq 0 ]; then
        FUEL=$((FUEL - 1))
    fi

    tput cup 0 0
    printf "HEALTH: %-4s FUEL: %-4s SCRAP: %-4s KILLS: %-4s DIST: %-6s" "$HEALTH" "$FUEL" "$SCRAP" "$KILLS" "$DISTANCE"

    FRAME=$((FRAME + 1))
    sleep $SPEED
done


tput cnorm
clear
echo "GAME OVER"
echo "Kills: $KILLS   Scrap: $SCRAP   Distance: $DISTANCE"