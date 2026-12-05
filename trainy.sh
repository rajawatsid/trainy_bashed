#!/bin/bash

OLDTTY=$(stty -g)

cleanup() {
    stty "$OLDTTY"
    tput cnorm
}

trap cleanup EXIT
trap 'clear; exit' INT TERM

clear
tput civis
stty -echo

goto() {
    printf '\033[%d;%dH' $(($1 + 1)) $(($2 + 1))
}

SPEED=0.1
DELAY=$SPEED
FRAME=0
SCROLL=0
WIDTH=$(tput cols)

HEALTH=100
MAXHEALTH=100
FUEL=100
MAXFUEL=100
AMMO=0
MAXAMMO=0
SCRAP=0
KILLS=0
DISTANCE=0

SCRAPKILL=4
ZDAMAGE=6

REFUELPRICE=10
REPAIRPRICE=10
AMMOPRICE=5
GUNPRICE=40
AMMOCARPRICE=35
FUELPRICE=30
FUELUPPRICE=40
FUELUPUP=30
PLOWPRICE=30
PLOWUP=30

FUELLVL=0
MAXFUELLVL=3
FRONTLVL=0
MAXFRONTLVL=3
PLOWNAMES=("" "Snow plow" "Steel plow" "Spike ram")

GUNRANGE=40
GUNCD=0
TRACEON=0
TRACEX=0
TRACELEN=0

# engine design: every line must be exactly 17 characters wide
# W in the wheel line becomes the spinning wheel (+ / x)
ENG_SMOKE_A="           o     "
ENG_SMOKE_B="          Oo     "
ENG_1="  ______  _|_    "
ENG_2=" |[][] |___|___|>"
ENG_3=" |_(W)-(W)-(W)_| "

# carriage designs: every line must be exactly 10 characters wide
ART_G0="     [===>"
ART_G1=" _______  "
ART_G2="|  GUN  |="
ART_G3="|(W)_(W)|="

ART_M0="          "
ART_M3="|(W)_(W)|="

ART_F0="          "
ART_F3="|(W)_(W)|="

CARS=()
NCAR=0
MAXCAR=3
CARW=10
GUNS=0
AMMOCARS=0
FUELCARS=0

STATE="drive"
TX=2
BASEX=2
MINSTOP=$((2 + MAXCAR * CARW))
STOPX=0
REMAIN=0
BRAKING=0
SPARKON=0
LEAVET=0
SPARKCH=("*" "'" "." "+" "\`")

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
CHEAT=""

HELP=(
    "Fills the tank by 25"
    "Heals 20 health"
    "10 bullets for the guns"
    "Plow on the front: less damage"
    "Auto-shoots zombies (+SPACE)"
    "+20 ammo storage, comes filled"
    "+25 max fuel, filled free"
    "+25 tank, slower burn (max 3)"
    "Leave the station"
)
CHOICE=0
POPMSG=""
MENUTOP=11

TRACK=""
for ((i=0; i<100; i++))
do
    TRACK="${TRACK}===|"
done

# ---------------------------------------------------------------
# scene compositing
#
# Rows 3..9 are built in memory (BUF) and printed once per frame.
# put() overlays a sprite line onto a row: leading and trailing
# spaces of the sprite are TRANSPARENT (whatever is already on the
# row shows through), spaces inside the sprite stay solid.
# Draw order = layer order: station first, then the train on top.
# ---------------------------------------------------------------

printf -v BLANK '%*s' "$WIDTH" ''
BLANK=${BLANK:0:$((WIDTH - 1))}
BUF=()

begin_scene() {
    for ((r=3; r<=9; r++))
    do
        BUF[$r]=$BLANK
    done
}

flush_scene() {
    for ((r=3; r<=9; r++))
    do
        goto $r 0
        printf '%s' "${BUF[$r]}"
    done
}

put() {
    local row=$1 col=$2 text=$3
    local trimmed lead len line

    # trim leading spaces (they become a column offset)
    trimmed=${text#"${text%%[! ]*}"}
    lead=$(( ${#text} - ${#trimmed} ))
    # trim trailing spaces
    trimmed=${trimmed%"${trimmed##*[! ]}"}
    col=$((col + lead))

    # clip against the left edge
    if [ $col -lt 0 ]; then
        trimmed=${trimmed:$((-col))}
        col=0
    fi

    # clip against the right edge
    local avail=$((WIDTH - 1 - col))
    if [ $avail -le 0 ]; then
        return
    fi
    trimmed=${trimmed:0:$avail}

    len=${#trimmed}
    if [ $len -eq 0 ]; then
        return
    fi

    line=${BUF[$row]}
    BUF[$row]="${line:0:$col}${trimmed}${line:$((col + len))}"
}

draw_station() {
    put 3 $SX "                  |>"
    put 4 $SX "          ________|_______"
    put 5 $SX "         |    STATION     |"
    put 6 $SX "         |  ____    ____  |"
    put 7 $SX "         | |    |  |    | |"
    put 8 $SX " ________|_|____|__|____|_|________"
    put 9 $SX "|__________________________________|"
}

draw_stats() {
    goto 0 0
    printf "HEALTH: %-4s FUEL: %-8s AMMO: %-7s SCRAP: %-6s KILLS: %-4s DIST: %-6s" "$HEALTH" "$FUEL/$MAXFUEL" "$AMMO/$MAXAMMO" "$SCRAP" "$KILLS" "$DISTANCE"
}

clear_zombies() {
    for ((z=0; z<MAXZ; z++))
    do
        if [ ${ZALIVE[$z]} -eq 1 ]; then
            goto 9 ${ZX[$z]}
            echo -n "   "
            ZALIVE[$z]=0
        fi
    done
}

bar() {
    BAR=""
    FILLED=$(( ($1 * 7 + $2 - 1) / $2 ))
    for ((b=0; b<7; b++))
    do
        if [ $b -lt $FILLED ]; then
            BAR="${BAR}#"
        else
            BAR="${BAR}-"
        fi
    done
}

draw_carriage() {
    CX=$1

    case "$2" in
        G)
            C0=$ART_G0
            C1=$ART_G1
            C2=$ART_G2
            C3=$ART_G3
            ;;
        M)
            bar $AMMO $MAXAMMO
            C0=$ART_M0
            C1=" _[AMMO]_ "
            C2="|${BAR}|="
            C3=$ART_M3
            ;;
        F)
            bar $FUEL $MAXFUEL
            C0=$ART_F0
            C1=" _[LV${FUELLVL}]_  "
            C2="|${BAR}|="
            C3=$ART_F3
            ;;
    esac
    C3=${C3//W/$WHEEL}

    put 6 $CX "$C0"
    put 7 $CX "$C1"
    put 8 $CX "$C2"
    put 9 $CX "$C3"
}

draw_plow() {
    case $FRONTLVL in
        0) P1='    '; P2='    '; P3='    ' ;;
        1) P1='    '; P2=' /| '; P3='/_| ' ;;
        2) P1=' __ '; P2='/##|'; P3='/##|' ;;
        3) P1='_/\_'; P2='|##>'; P3='\##>' ;;
    esac

    put 7 $((TX + 17)) "$P1"
    put 8 $((TX + 17)) "$P2"
    put 9 $((TX + 17)) "$P3"
}

draw_train() {
    if [ $((FRAME % 4)) -lt 2 ]; then
        SMOKE=$ENG_SMOKE_A
    else
        SMOKE=$ENG_SMOKE_B
    fi
    E3=${ENG_3//W/$WHEEL}

    put 6 $TX "$SMOKE"
    put 7 $TX "$ENG_1"
    put 8 $TX "$ENG_2"
    put 9 $TX "$E3"

    draw_plow

    for ((c=0; c<NCAR; c++))
    do
        draw_carriage $((TX - CARW * (c + 1))) "${CARS[$c]}"
    done
}

render_scene() {
    begin_scene
    if [ $SALIVE -eq 1 ]; then
        draw_station
    fi
    draw_train
    flush_scene
}

draw_sparks() {
    for X in "$@"
    do
        goto 10 $X
        printf '%s' "${SPARKCH[$((RANDOM % 5))]}"
        goto 11 $((X + RANDOM % 3 - 1))
        printf '%s' "${SPARKCH[$((RANDOM % 5))]}"
    done
}

erase_tracer() {
    if [ $TRACELEN -gt 0 ]; then
        goto 8 $TRACEX
        printf '%*s' $TRACELEN ''
    fi
    TRACELEN=0
    TRACEON=0
}

fire_at_nearest() {
    RANGE=$1
    FRONTX=$((TX + 21))

    TARGET=-1
    for ((z=0; z<MAXZ; z++))
    do
        if [ ${ZALIVE[$z]} -eq 1 ]; then
            if [ $TARGET -eq -1 ] || [ ${ZX[$z]} -lt ${ZX[$TARGET]} ]; then
                TARGET=$z
            fi
        fi
    done

    if [ $TARGET -eq -1 ]; then
        return 1
    fi

    TZX=${ZX[$TARGET]}
    if [ $RANGE -gt 0 ] && [ $((TZX - FRONTX)) -gt $RANGE ]; then
        return 1
    fi

    erase_tracer
    TRX=$((FRONTX + 1))
    TRLEN=$((TZX - TRX))
    if [ $((TRX + TRLEN)) -gt $((WIDTH - 1)) ]; then
        TRLEN=$((WIDTH - 1 - TRX))
    fi
    if [ $TRLEN -gt 0 ]; then
        printf -v LINE '%*s' $TRLEN ''
        goto 8 $TRX
        printf '%s' "${LINE// /-}"
        TRACEX=$TRX
        TRACELEN=$TRLEN
        TRACEON=2
    fi

    AMMO=$((AMMO - 1))

    if [ $((RANDOM % 4)) -eq 0 ]; then
        MSG="miss! the zombie keeps coming"
        MSGTIMER=6
        return 0
    fi

    goto 9 $TZX
    echo -n "   "
    ZALIVE[$TARGET]=0
    KILLS=$((KILLS + 1))
    SCRAP=$((SCRAP + SCRAPKILL))
    MSG="BANG! +$SCRAPKILL scrap"
    MSGTIMER=10
    return 0
}

shoot() {
    if [ $GUNS -eq 0 ]; then
        MSG="you need a gun carriage!"
        MSGTIMER=10
        return
    fi

    if [ $AMMO -le 0 ]; then
        MSG="click... out of ammo!"
        MSGTIMER=10
        return
    fi

    if fire_at_nearest 0; then
        GUNCD=6
    else
        MSG="nothing to shoot at"
        MSGTIMER=10
    fi
}

build_items() {
    if [ $FRONTLVL -ge $MAXFRONTLVL ]; then
        PLOWTEXT="Front: MAXED"
    else
        PLOWTEXT="Front: ${PLOWNAMES[$((FRONTLVL + 1))]} - ${PLOWPRICE} scrap"
    fi

    if [ $GUNS -ge 1 ]; then
        GUNTEXT="Gun carriage - OWNED"
    else
        GUNTEXT="Gun carriage - ${GUNPRICE} scrap"
    fi

    if [ $AMMOCARS -ge 1 ]; then
        AMMOTEXT="Ammo carriage - OWNED"
    else
        AMMOTEXT="Ammo carriage - ${AMMOCARPRICE} scrap"
    fi

    if [ $FUELCARS -ge 1 ]; then
        FUELTEXT="Fuel carriage - OWNED"
    else
        FUELTEXT="Fuel carriage - ${FUELPRICE} scrap"
    fi

    if [ $FUELLVL -ge $MAXFUELLVL ]; then
        UPTEXT="Fuel upgrade - MAXED"
    else
        UPTEXT="Fuel upgrade LV$((FUELLVL + 1)) - ${FUELUPPRICE} scrap"
    fi

    ITEMS=(
        "Refuel +25 fuel - ${REFUELPRICE} scrap"
        "Repair +20 hp - ${REPAIRPRICE} scrap"
        "Ammo +10 - ${AMMOPRICE} scrap"
        "$PLOWTEXT"
        "$GUNTEXT"
        "$AMMOTEXT"
        "$FUELTEXT"
        "$UPTEXT"
        "Resume journey"
    )
}

draw_menu() {
    build_items

    goto $MENUTOP 2
    printf "+--- STATION SHOP ---------------+"

    for ((m=0; m<${#ITEMS[@]}; m++))
    do
        goto $((MENUTOP + 1 + m)) 2
        if [ $m -eq $CHOICE ]; then
            printf "| > %-28.28s |" "${ITEMS[$m]}"
        else
            printf "|   %-28.28s |" "${ITEMS[$m]}"
        fi
    done

    DIV=$((MENUTOP + 1 + ${#ITEMS[@]}))
    goto $DIV 2
    printf "+--------------------------------+"
    goto $((DIV + 1)) 2
    printf "| %-30.30s |" "$POPMSG"
    goto $((DIV + 2)) 2
    printf "+--------------------------------+"
}

buy_refuel() {
    if [ $FUEL -ge $MAXFUEL ]; then
        POPMSG="tank is already full"
    elif [ $SCRAP -lt $REFUELPRICE ]; then
        POPMSG="not enough scrap..."
    else
        SCRAP=$((SCRAP - REFUELPRICE))
        FUEL=$((FUEL + 25))
        if [ $FUEL -gt $MAXFUEL ]; then
            FUEL=$MAXFUEL
        fi
        POPMSG="refuelled!"
    fi
}

buy_repair() {
    if [ $HEALTH -ge $MAXHEALTH ]; then
        POPMSG="train is already fine"
    elif [ $SCRAP -lt $REPAIRPRICE ]; then
        POPMSG="not enough scrap..."
    else
        SCRAP=$((SCRAP - REPAIRPRICE))
        HEALTH=$((HEALTH + 20))
        if [ $HEALTH -gt $MAXHEALTH ]; then
            HEALTH=$MAXHEALTH
        fi
        POPMSG="repaired!"
    fi
}

buy_ammo() {
    if [ $GUNS -eq 0 ]; then
        POPMSG="you have no gun carriage"
    elif [ $AMMO -ge $MAXAMMO ]; then
        POPMSG="ammo is already full"
    elif [ $SCRAP -lt $AMMOPRICE ]; then
        POPMSG="not enough scrap..."
    else
        SCRAP=$((SCRAP - AMMOPRICE))
        AMMO=$((AMMO + 10))
        if [ $AMMO -gt $MAXAMMO ]; then
            AMMO=$MAXAMMO
        fi
        POPMSG="ammo restocked!"
    fi
}

buy_plow() {
    if [ $FRONTLVL -ge $MAXFRONTLVL ]; then
        POPMSG="front is maxed"
    elif [ $SCRAP -lt $PLOWPRICE ]; then
        POPMSG="not enough scrap..."
    else
        SCRAP=$((SCRAP - PLOWPRICE))
        FRONTLVL=$((FRONTLVL + 1))
        PLOWPRICE=$((PLOWPRICE + PLOWUP))
        POPMSG="${PLOWNAMES[$FRONTLVL]} fitted!"
    fi
}

buy_carriage() {
    TYPE=$1

    if [ "$TYPE" = "G" ]; then
        PRICE=$GUNPRICE
        OWNED=$GUNS
    elif [ "$TYPE" = "M" ]; then
        PRICE=$AMMOCARPRICE
        OWNED=$AMMOCARS
    else
        PRICE=$FUELPRICE
        OWNED=$FUELCARS
    fi

    if [ $OWNED -ge 1 ]; then
        POPMSG="you already have one"
    elif [ $NCAR -ge $MAXCAR ]; then
        POPMSG="train is full ($MAXCAR max)"
    elif [ $SCRAP -lt $PRICE ]; then
        POPMSG="not enough scrap..."
    else
        SCRAP=$((SCRAP - PRICE))
        CARS+=("$TYPE")
        NCAR=$((NCAR + 1))
        BASEX=$((2 + NCAR * CARW))

        if [ "$TYPE" = "G" ]; then
            GUNS=1
            MAXAMMO=$((MAXAMMO + 10))
            AMMO=$((AMMO + 10))
            POPMSG="gun added! it fires itself"
        elif [ "$TYPE" = "M" ]; then
            AMMOCARS=1
            MAXAMMO=$((MAXAMMO + 20))
            AMMO=$((AMMO + 20))
            POPMSG="ammo carriage! filled free"
        else
            FUELCARS=1
            MAXFUEL=$((MAXFUEL + 25))
            FUEL=$((FUEL + 25))
            POPMSG="fuel carriage! filled free"
        fi
    fi
}

buy_fuelup() {
    if [ $FUELCARS -eq 0 ]; then
        POPMSG="you need a fuel carriage"
    elif [ $FUELLVL -ge $MAXFUELLVL ]; then
        POPMSG="fuel upgrade is maxed"
    elif [ $SCRAP -lt $FUELUPPRICE ]; then
        POPMSG="not enough scrap..."
    else
        SCRAP=$((SCRAP - FUELUPPRICE))
        FUELLVL=$((FUELLVL + 1))
        MAXFUEL=$((MAXFUEL + 25))
        FUEL=$((FUEL + 25))
        FUELUPPRICE=$((FUELUPPRICE + FUELUPUP))
        POPMSG="fuel carriage is now LV$FUELLVL!"
    fi
}

shop() {
    CHOICE=0
    POPMSG="${HELP[0]}"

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
                    CHOICE=$((${#HELP[@]} - 1))
                fi
                POPMSG="${HELP[$CHOICE]}"
                ;;
            j|l|$'\e[B'|$'\e[C')
                CHOICE=$((CHOICE + 1))
                if [ $CHOICE -ge ${#HELP[@]} ]; then
                    CHOICE=0
                fi
                POPMSG="${HELP[$CHOICE]}"
                ;;
            ""|" ")
                case $CHOICE in
                    0) buy_refuel ;;
                    1) buy_repair ;;
                    2) buy_ammo ;;
                    3) buy_plow ;;
                    4) buy_carriage G ;;
                    5) buy_carriage M ;;
                    6) buy_carriage F ;;
                    7) buy_fuelup ;;
                    8) break ;;
                esac
                ;;
        esac

        render_scene
        draw_stats
        draw_menu
    done

    for ((r=MENUTOP; r<=MENUTOP+12; r++))
    do
        goto $r 0
        printf '\033[K'
    done
}

while [ $HEALTH -gt 0 ] && [ $FUEL -gt 0 ]
do
    DELAY=$SPEED

    if [ $TRACEON -gt 0 ]; then
        TRACEON=$((TRACEON - 1))
        if [ $TRACEON -eq 0 ]; then
            erase_tracer
        fi
    fi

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
            STOPX=$((SX + 20))
            if [ $STOPX -lt $MINSTOP ]; then
                STOPX=$MINSTOP
            fi
            STATE="arrive"
        fi

    elif [ "$STATE" = "arrive" ]; then
        TX=$((TX + 1))
        REMAIN=$((STOPX - TX))

        if [ $REMAIN -le 0 ]; then
            BRAKING=0
            MSG=""
            MSGTIMER=0
            STATE="shop"
        elif [ $REMAIN -gt 14 ]; then
            BRAKING=0
        else
            BRAKING=1
            if [ $REMAIN -gt 10 ]; then
                DELAY=0.13
            elif [ $REMAIN -gt 7 ]; then
                DELAY=0.17
            elif [ $REMAIN -gt 4 ]; then
                DELAY=0.22
            elif [ $REMAIN -gt 2 ]; then
                DELAY=0.30
            else
                DELAY=0.40
            fi
        fi

    elif [ "$STATE" = "leave" ]; then
        LEAVET=$((LEAVET + 1))
        if [ $LEAVET -le 3 ]; then
            DELAY=0.30
        elif [ $LEAVET -le 6 ]; then
            DELAY=0.22
        elif [ $LEAVET -le 9 ]; then
            DELAY=0.16
        fi

        TX=$((TX - 1))
        SX=$((SX - 2))
        SCROLL=$((SCROLL + 2))
        if [ $TX -le $BASEX ]; then
            TX=$BASEX
            STATE="drive"
        fi
    fi

    if [ $SALIVE -eq 1 ] && [ $((SX + STW + 2)) -le 0 ]; then
        SALIVE=0
    fi

    # wheel animation
    if [ "$STATE" = "shop" ]; then
        WHEEL="+"
    elif [ $((FRAME % 2)) -eq 0 ]; then
        WHEEL="+"
    else
        WHEEL="x"
    fi

    # station + train, composited (train spaces are transparent)
    render_scene

    # track
    OFFSET=$((SCROLL % 4))
    goto 10 0
    echo "${TRACK:$OFFSET:$WIDTH}"

    # braking sparks
    if [ "$STATE" = "arrive" ] && [ $BRAKING -eq 1 ]; then
        if [ $((FRAME % 4)) -lt 2 ]; then
            MSG="~ SCREEEEEECH ~"
        else
            MSG="- SCREEEECH -"
        fi
        MSGTIMER=2

        goto 11 0
        printf '\033[K'
        draw_sparks $((TX + 4)) $((TX + 8)) $((TX + 12))
        for ((c=0; c<NCAR; c++))
        do
            CX=$((TX - CARW * (c + 1)))
            draw_sparks $((CX + 2)) $((CX + 6))
        done
        SPARKON=1
    elif [ $SPARKON -eq 1 ]; then
        goto 11 0
        printf '\033[K'
        SPARKON=0
    fi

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
    FRONT=$((TX + 21))
    for ((z=0; z<MAXZ; z++))
    do
        if [ ${ZALIVE[$z]} -eq 1 ]; then
            ZX[$z]=$((${ZX[$z]} - 2))

            goto 9 ${ZX[$z]}
            echo -n "Z  "

            if [ ${ZX[$z]} -le $FRONT ]; then
                goto 9 ${ZX[$z]}
                echo -n "   "

                ZALIVE[$z]=0
                KILLS=$((KILLS + 1))
                SCRAP=$((SCRAP + SCRAPKILL))
                MSG="SPLAT! +$SCRAPKILL scrap"
                MSGTIMER=10

                if [ $((RANDOM % (4 + FRONTLVL))) -eq 0 ]; then
                    DMG=$((ZDAMAGE - 2 * FRONTLVL))
                    if [ $DMG -lt 1 ]; then
                        DMG=1
                    fi
                    HEALTH=$((HEALTH - DMG))
                    MSG="SPLAT! +$SCRAPKILL scrap ... ouch! -$DMG health"
                fi
            fi
        fi
    done

    # gun carriage auto fire
    if [ $GUNS -gt 0 ] && [ $AMMO -gt 0 ]; then
        if [ "$STATE" = "drive" ] || [ "$STATE" = "approach" ] || [ "$STATE" = "leave" ]; then
            if [ $GUNCD -gt 0 ]; then
                GUNCD=$((GUNCD - 1))
            elif fire_at_nearest $GUNRANGE; then
                GUNCD=$((6 + RANDOM % 4))
            fi
        fi
    fi

    goto 1 2
    printf "%-45s" "$MSG"
    if [ $MSGTIMER -gt 0 ]; then
        MSGTIMER=$((MSGTIMER - 1))
        if [ $MSGTIMER -eq 0 ]; then
            MSG=""
        fi
    fi

    BURN=$((10 - NCAR + FUELLVL))
    if [ "$STATE" != "shop" ] && [ $((FRAME % BURN)) -eq 0 ]; then
        FUEL=$((FUEL - 1))
    fi

    draw_stats

    if [ "$STATE" = "shop" ]; then
        shop
        STATE="leave"
        LEAVET=0
    fi

    FRAME=$((FRAME + 1))

    PRESS=""
    read -rsn1 -t $DELAY PRESS
    if [ "$PRESS" = " " ]; then
        shoot
    fi

    if [ -n "$PRESS" ]; then
        CHEAT="${CHEAT}${PRESS}"
        if [ ${#CHEAT} -gt 11 ]; then
            CHEAT=${CHEAT: -11}
        fi

        if [ "$CHEAT" = "goodgameggs" ] && [ "$STATE" != "arrive" ]; then
            SCRAP=$((SCRAP + 10000))
            MSG="good game! +10000 scrap"
            MSGTIMER=10
            CHEAT=""
        fi
    fi
done

clear
if [ $HEALTH -le 0 ]; then
    echo "GAME OVER - zombies wrecked your train"
else
    echo "GAME OVER - out of fuel"
fi
echo "Kills: $KILLS   Scrap: $SCRAP   Distance: $DISTANCE"