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

MAXZ=5
LASTSPAWN=0
for ((z=0; z<MAXZ; z++))
do
    ZALIVE[$z]=0
    ZX[$z]=0
done

SALIVE=0
SX=0
NEXTSTATION=100

MSG=""
MSGTIMER=0

trap 'tput cnorm; clear; exit' INT

TRACK=""
for ((i=0; i<100; i++))
do
    TRACK="${TRACK}===|"
done

draw_clipped() {
    ROW=$1
    COL=$2
    TEXT=$3

    if [ $COL -lt 0 ]; then
        TEXT=${TEXT:$((-COL))}
        COL=0
    fi

    AVAIL=$((WIDTH - 1 - COL))
    if [ $AVAIL -gt 0 ]; then
        TEXT=${TEXT:0:$AVAIL}
        tput cup $ROW $COL
        echo -n "$TEXT"
    fi
}

while [ $HEALTH -gt 0 ] && [ $FUEL -gt 0 ]
do
    if [ $((FRAME % 2)) -eq 0 ]; then
        WHEEL="+"
    else
        WHEEL="x"
    fi

    # station
    if [ $SALIVE -eq 0 ] && [ $DISTANCE -ge $NEXTSTATION ]; then
        SALIVE=1
        SX=$WIDTH
    fi

    if [ $SALIVE -eq 1 ]; then
        SX=$((SX - 1))
        draw_clipped 3 $SX "                  |>  "
        draw_clipped 4 $SX "          ________|_______  "
        draw_clipped 5 $SX "         |    STATION     | "
        draw_clipped 6 $SX "         |  ____    ____  | "
        draw_clipped 7 $SX "         | |    |  |    | | "
        draw_clipped 8 $SX " ________|_|____|__|____|_|________"
        draw_clipped 9 $SX "|__________________________________|"

        if [ $((SX + 20)) -le 0 ]; then
            SALIVE=0
            NEXTSTATION=$((NEXTSTATION + 100))
        fi
    fi

    # train
    LINE1='   _____       '
    LINE2=' _|   []|__||   '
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

    # spawn a zombie
    if [ $((RANDOM % 20)) -eq 0 ] && [ $((FRAME - LASTSPAWN)) -gt 8 ]; then
        for ((z=0; z<MAXZ; z++))
        do
            if [ ${ZALIVE[$z]} -eq 0 ]; then
                ZALIVE[$z]=1
                ZX[$z]=$((WIDTH - 4))
                LASTSPAWN=$FRAME
                break
            fi
        done
    fi

    # move every zombie
    for ((z=0; z<MAXZ; z++))
    do
        if [ ${ZALIVE[$z]} -eq 1 ]; then
            ZX[$z]=$((${ZX[$z]} - 2))

            tput cup 7 ${ZX[$z]}
            echo -n "Z  "

            if [ ${ZX[$z]} -le 17 ]; then
                tput cup 7 ${ZX[$z]}
                echo -n "   "

                ZALIVE[$z]=0
                KILLS=$((KILLS + 1))
                SCRAP=$((SCRAP + 3))
                MSG="SPLAT! +3 scrap"
                MSGTIMER=10

                if [ $((RANDOM % 4)) -eq 0 ]; then
                    HEALTH=$((HEALTH - 5))
                    MSG="SPLAT! +3 scrap ... but damage done -5 health"
                fi
            fi
        fi
    done

    tput cup 2 2
    printf "%-45s" "$MSG"
    if [ $MSGTIMER -gt 0 ]; then
        MSGTIMER=$((MSGTIMER - 1))
        if [ $MSGTIMER -eq 0 ]; then
            MSG=""
        fi
    fi

    DISTANCE=$((DISTANCE + 1))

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