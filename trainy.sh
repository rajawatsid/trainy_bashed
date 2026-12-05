#!/bin/bash

clear
tput civis
stty -echo

SPEED=0.1
FRAME=0
SCROLL=0
WIDTH=$(tput cols)

HEALTH=100
FUEL=100
MAXFUEL=100
SCRAP=0
KILLS=0
DISTANCE=0

STATE="drive"
TX=2

MAXZ=5
LASTSPAWN=0
for ((z=0; z<MAXZ; z++))
do
    ZALIVE[$z]=0
    ZX[$z]=0
done

STW=36
SALIVE=0
SX=0
NEXTSTATION=100

MSG=""
MSGTIMER=0

ITEMS=(
    "Refuel  (+30 fuel, 10 scrap)"
    "Repair  (soon)"
    "Armor   (soon)"
    "Gun     (soon)"
    "Resume journey"
)
CHOICE=0
POPMSG=""

trap 'tput cnorm; stty echo; clear; exit' INT

TRACK=""
for ((i=0; i<100; i++))
do
    TRACK="${TRACK}===|"
done

draw_clipped() {
    ROW=$1
    COL=$2
    TEXT="$3  "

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

draw_stats() {
    tput cup 0 0
    printf "HEALTH: %-4s FUEL: %-4s SCRAP: %-4s KILLS: %-4s DIST: %-6s" "$HEALTH" "$FUEL" "$SCRAP" "$KILLS" "$DISTANCE"
}

clear_zombies() {
    for ((z=0; z<MAXZ; z++))
    do
        if [ ${ZALIVE[$z]} -eq 1 ]; then
            tput cup 9 ${ZX[$z]}
            echo -n "   "
            ZALIVE[$z]=0
        fi
    done
}

draw_menu() {
    tput cup 12 2
    echo "+--------------------------------+"
    tput cup 13 2
    printf "| %-30s |" "STATION SHOP"

    for ((m=0; m<${#ITEMS[@]}; m++))
    do
        tput cup $((14 + m)) 2
        if [ $m -eq $CHOICE ]; then
            printf "| > %-28s |" "${ITEMS[$m]}"
        else
            printf "|   %-28s |" "${ITEMS[$m]}"
        fi
    done

    tput cup 19 2
    echo "+--------------------------------+"
    tput cup 20 2
    printf "| %-30s |" "$POPMSG"
    tput cup 21 2
    echo "+--------------------------------+"
}

shop() {
    CHOICE=0
    POPMSG="j/k or arrows, Enter = select"

    while read -rsn1 -t 0.01 JUNK; do :; done

    draw_stats
    draw_menu

    while true
    do
        read -rsn1 KEY
        if [ "$KEY" = $'\e' ]; then
            read -rsn2 -t 0.1 REST
            KEY="$KEY$REST"
        fi

        case "$KEY" in
            k|h|$'\e[A'|$'\e[D')
                CHOICE=$((CHOICE - 1))
                if [ $CHOICE -lt 0 ]; then
                    CHOICE=$((${#ITEMS[@]} - 1))
                fi
                ;;
            j|l|$'\e[B'|$'\e[C')
                CHOICE=$((CHOICE + 1))
                if [ $CHOICE -ge ${#ITEMS[@]} ]; then
                    CHOICE=0
                fi
                ;;
            ""|" ")
                if [ $CHOICE -eq 0 ]; then
                    if [ $FUEL -ge $MAXFUEL ]; then
                        POPMSG="you are already full..."
                    elif [ $SCRAP -lt 10 ]; then
                        POPMSG="not enough scrap..."
                    else
                        SCRAP=$((SCRAP - 10))
                        FUEL=$((FUEL + 30))
                        if [ $FUEL -gt $MAXFUEL ]; then
                            FUEL=$MAXFUEL
                        fi
                        POPMSG="refuelled!"
                    fi
                elif [ $CHOICE -eq 4 ]; then
                    break
                else
                    POPMSG="not available yet..."
                fi
                ;;
        esac

        draw_stats
        draw_menu
    done

    for ((r=12; r<=21; r++))
    do
        tput cup $r 0
        tput el
    done
}

while [ $HEALTH -gt 0 ] && [ $FUEL -gt 0 ]
do
    # state update
    if [ "$STATE" = "drive" ]; then
        DISTANCE=$((DISTANCE + 1))
        SCROLL=$((SCROLL + 1))
        if [ $SALIVE -eq 1 ]; then
            SX=$((SX - 1))
        elif [ $DISTANCE -ge $NEXTSTATION ]; then
            SALIVE=1
            SX=$WIDTH
            STATE="approach"
        fi

    elif [ "$STATE" = "approach" ]; then
        DISTANCE=$((DISTANCE + 1))
        SCROLL=$((SCROLL + 1))
        SX=$((SX - 1))
        if [ $((SX + STW / 2)) -le $((WIDTH / 2)) ]; then
            SX=$((WIDTH / 2 - STW / 2))
            clear_zombies
            NEXTSTATION=$((DISTANCE + 200 + RANDOM % 301))
            STATE="arrive"
        fi

    elif [ "$STATE" = "arrive" ]; then
        TX=$((TX + 1))
        if [ $TX -ge $((SX + 11)) ]; then
            STATE="shop"
        fi

    elif [ "$STATE" = "leave" ]; then
        TX=$((TX - 1))
        SX=$((SX - 2))
        SCROLL=$((SCROLL + 2))
        if [ $TX -le 2 ]; then
            TX=2
            STATE="drive"
        fi
    fi

    if [ $SALIVE -eq 1 ] && [ $((SX + STW + 2)) -le 0 ]; then
        SALIVE=0
    fi

    # station
    if [ $SALIVE -eq 1 ]; then
        draw_clipped 3 $SX "                  |>"
        draw_clipped 4 $SX "          ________|_______"
        draw_clipped 5 $SX "         |    STATION     |"
        draw_clipped 6 $SX "         |  ____    ____  |"
        draw_clipped 7 $SX "         | |    |  |    | |"
        draw_clipped 8 $SX " ________|_|____|__|____|_|________"
        draw_clipped 9 $SX "|__________________________________|"
    fi

    # train
    if [ "$STATE" = "shop" ]; then
        WHEEL="+"
    elif [ $((FRAME % 2)) -eq 0 ]; then
        WHEEL="+"
    else
        WHEEL="x"
    fi

    LINE1='   _____       '
    LINE2=' _|   []|__||   '
    LINE3="|_{${WHEEL}}----{${WHEEL}}_\\ "

    tput cup 7 $((TX - 1))
    echo " $LINE1 "
    tput cup 8 $((TX - 1))
    echo " $LINE2 "
    tput cup 9 $((TX - 1))
    echo " $LINE3 "

    # track
    OFFSET=$((SCROLL % 4))
    tput cup 10 0
    echo "${TRACK:$OFFSET:$WIDTH}"

    # spawn a zombie
    if [ "$STATE" = "drive" ] && [ $SALIVE -eq 0 ] && [ $((RANDOM % 20)) -eq 0 ] && [ $((FRAME - LASTSPAWN)) -gt 8 ]; then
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
    FRONT=$((TX + 15))
    for ((z=0; z<MAXZ; z++))
    do
        if [ ${ZALIVE[$z]} -eq 1 ]; then
            ZX[$z]=$((${ZX[$z]} - 2))

            tput cup 9 ${ZX[$z]}
            echo -n "Z  "

            if [ ${ZX[$z]} -le $FRONT ]; then
                tput cup 9 ${ZX[$z]}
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

    tput cup 1 2
    printf "%-45s" "$MSG"
    if [ $MSGTIMER -gt 0 ]; then
        MSGTIMER=$((MSGTIMER - 1))
        if [ $MSGTIMER -eq 0 ]; then
            MSG=""
        fi
    fi

    if [ "$STATE" != "shop" ] && [ $((FRAME % 10)) -eq 0 ]; then
        FUEL=$((FUEL - 1))
    fi

    draw_stats

    if [ "$STATE" = "shop" ]; then
        shop
        STATE="leave"
    fi

    FRAME=$((FRAME + 1))
    sleep $SPEED
done

tput cnorm
stty echo
clear
echo "GAME OVER"
echo "Kills: $KILLS   Scrap: $SCRAP   Distance: $DISTANCE"