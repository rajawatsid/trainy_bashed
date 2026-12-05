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

# zombie types: 0 Walker, 1 Runner, 2 Brute, 3 Looter
ZNAME=("Walker" "Runner" "Brute" "Looter")
ZSPD=(2 3 1 2)        # columns moved per frame
ZHPMAX=(1 1 3 2)      # hits needed to kill with a gun (ramming kills anything)
ZSCRAP=(4 6 15 10)    # scrap reward
ZDMGT=(6 5 12 4)      # health damage if it hurts the train
ZWEAR=(1 1 6 2)       # durability the plow loses when it rams one
LOOTFUEL=5            # looter drops this much fuel when SHOT
LOOTAMMO=3            # and this much ammo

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
PLOWREPPRICE=8
PLOWREPAIR=20

# plow durability per tier (index = plow level)
PLOWMAXS=(0 30 60 100)
PLOWDUR=0
PLOWMAX=0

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
MAXCAR=4
CARW=10
GUNS=0
AMMOCARS=0
FUELCARS=0
SOLARCARS=0

# fuel types: 0 Coal, 1 Battery, 2 Diesel, 3 Biofuel, 4 Nuclear
FTNAME=("Coal" "Battery" "Diesel" "Biofuel" "Nuclear")
FTBASE=(100 60 120 70 600)          # base tank size
FTEFF=(10 10 16 9 70)               # efficiency x10 (higher = burns slower)
FTPRICE=(15 25 70 25 250)           # scrap to swap to this fuel
FTREFNAME=("Refuel" "Recharge" "Refuel" "Refuel" "New rods")
FTUNIT=("coal" "" "diesel" "biofuel" "")
FTREFAMT=(25 25 25 25 100)          # amount added by the station refuel
FTREFPRICE=(10 6 14 6 40)
FTDONE=("refuelled!" "recharged!" "refuelled!" "refuelled!" "new rods fitted!")
FTDESC=("Cheap & reliable. Default." "Cheap. Recharge; solar-ready" "Efficient but pricey refills" "Cheap. Zombie kills add fuel" "Practically unlimited fuel.")
FTYPE=0
BIOKILL=2          # biofuel: fuel gained per zombie killed
SOLARPRICE=50
SOLAREVERY=8       # solar carriage adds 1 charge every N frames (battery only)

# ammo upgrades (LV0 = standard)
AMMOLVL=0
MAXAMMOLVL=3
AMMOUPPRICE=35
AMMOUPUP=30
AMMONAMES=("Standard" "Hollow" "AP" "Explosive")
GUNDMGS=(1 2 3 3)       # damage per hit
MISSPCTS=(25 25 20 10)  # chance to miss, in percent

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
    ZT[$z]=0
    ZHP[$z]=0
done

STW=36
SALIVE=0
SX=0
NEXTSTATION=100

MSG=""
MSGTIMER=0
CHEAT=""

HELP=(
    ""
    "Heals 20 health"
    "10 bullets for the guns"
    "Tougher rounds, +10 ammo space"
    "New plow tier, full durability"
    "Restores 20 plow durability"
    "Auto-shoots zombies (+SPACE)"
    "+20 ammo storage, comes filled"
    ""
    "Charges battery fuel in motion"
    "+25 tank, slower burn (max 3)"
    "Leave the station"
)
IDX_FUEL=8
CHOICE=0
POPMSG=""
MENUTOP=11
VIEW=0
VISIBLE=9
FOCUS=0
PCHOICE=0
PCONF=-1
PANMSG=""
PANSHOWN=0
PCOL=38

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

    local ptxt ftxt atxt
    if [ $FRONTLVL -eq 0 ]; then
        ptxt="PLOW: none"
    else
        bar $PLOWDUR $PLOWMAX
        if [ $PLOWDUR -le 0 ]; then
            ptxt="PLOW: [${BAR}] BROKEN!"
        else
            ptxt="PLOW: [${BAR}] ${PLOWDUR}/${PLOWMAX}"
        fi
    fi
    ftxt="FUEL: ${FTNAME[$FTYPE]} LV${FUELLVL}"
    if [ $SOLARCARS -eq 1 ] && [ $FTYPE -eq 1 ]; then
        ftxt="${ftxt} +SUN"
    fi
    atxt="AMMO: ${AMMONAMES[$AMMOLVL]}"

    goto 2 2
    printf "%-76s" "${ptxt}   ${ftxt}   ${atxt}"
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
            case $FTYPE in
                0) C0='  .oOOo.  '; C1=' _[COAL]_ ' ;;
                1) C0=' [+]  [-] '; C1=' _BATTERY_' ;;
                2) C0='  .-==-.  '; C1=' (DIESEL) ' ;;
                3) C0='  \|/&\|/ '; C1=' [BIOFUEL]' ;;
                4) C0='  _.--._  '; C1=' [NUCLEAR]' ;;
            esac
            C2="|${BAR}|="
            C3=$ART_F3
            ;;
        S)
            C0='  /#/#/#/ '
            C1=' _[SOLAR]_'
            if [ $FTYPE -ne 1 ]; then
                C2='|  off  |='
            elif [ $((FRAME % 4)) -lt 2 ]; then
                C2='| *SUN* |='
            else
                C2='|  SUN  |='
            fi
            C3=$ART_M3
            ;;
    esac
    C3=${C3//W/$WHEEL}

    put 6 $CX "$C0"
    put 7 $CX "$C1"
    put 8 $CX "$C2"
    put 9 $CX "$C3"
}

draw_plow() {
    local LV=$FRONTLVL
    if [ $LV -gt 0 ] && [ $PLOWDUR -le 0 ]; then
        LV=9
    fi

    case $LV in
        0) P1='    '; P2='    '; P3='    ' ;;
        9) P1='    '; P2='  . '; P3=' ,x ' ;;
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

zsprite() {
    case ${ZT[$1]} in
        0) ZS="Z" ;;
        1) ZS="R" ;;
        2) ZS="[${ZHP[$1]}]" ;;
        3) if [ ${ZHP[$1]} -ge 2 ]; then ZS='$$'; else ZS='$'; fi ;;
    esac
}

pick_type() {
    local r=$((RANDOM % 100))
    if [ $DISTANCE -lt 100 ]; then
        NEWT=0
    elif [ $DISTANCE -lt 250 ]; then
        if [ $r -lt 70 ]; then NEWT=0
        elif [ $r -lt 90 ]; then NEWT=1
        else NEWT=3; fi
    else
        if [ $r -lt 45 ]; then NEWT=0
        elif [ $r -lt 70 ]; then NEWT=1
        elif [ $r -lt 85 ]; then NEWT=2
        else NEWT=3; fi
    fi
}

# kill_zombie <slot> <gun|ram>: scores the kill and sets MSG
kill_zombie() {
    local zk=$1 how=$2
    local t=${ZT[$zk]}
    local gain=${ZSCRAP[$t]}

    ZALIVE[$zk]=0
    KILLS=$((KILLS + 1))
    SCRAP=$((SCRAP + gain))
    MSGTIMER=10

    local bio=""
    if [ $FTYPE -eq 3 ]; then
        FUEL=$((FUEL + BIOKILL))
        if [ $FUEL -gt $MAXFUEL ]; then FUEL=$MAXFUEL; fi
        bio=" +$BIOKILL bio"
    fi

    if [ "$how" = "gun" ]; then
        MSG="BANG! ${ZNAME[$t]} down, +$gain scrap$bio"
        if [ $t -eq 3 ]; then
            FUEL=$((FUEL + LOOTFUEL))
            if [ $FUEL -gt $MAXFUEL ]; then FUEL=$MAXFUEL; fi
            if [ $MAXAMMO -gt 0 ]; then
                AMMO=$((AMMO + LOOTAMMO))
                if [ $AMMO -gt $MAXAMMO ]; then AMMO=$MAXAMMO; fi
            fi
            MSG="BANG! Looter loot: +$gain scrap +$LOOTFUEL fuel$bio"
        fi
    else
        MSG="SPLAT! ${ZNAME[$t]} +$gain scrap$bio"
    fi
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

    if [ $((RANDOM % 100)) -lt ${MISSPCTS[$AMMOLVL]} ]; then
        MSG="miss! the zombie keeps coming"
        MSGTIMER=6
        return 0
    fi

    ZHP[$TARGET]=$((${ZHP[$TARGET]} - ${GUNDMGS[$AMMOLVL]}))
    if [ ${ZHP[$TARGET]} -gt 0 ]; then
        MSG="hit! ${ZNAME[${ZT[$TARGET]}]} has ${ZHP[$TARGET]} hp left"
        MSGTIMER=8
        return 0
    fi

    goto 9 $TZX
    echo -n "     "
    kill_zombie $TARGET gun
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

printf -v D12 '%*s' 12 ''; D12=${D12// /-}
printf -v D18 '%*s' 18 ''; D18=${D18// /-}
printf -v D29 '%*s' 29 ''; D29=${D29// /-}
printf -v D32 '%*s' 32 ''; D32=${D32// /-}
D18E=${D18//-/=}

recalc_maxfuel() {
    MAXFUEL=$((${FTBASE[$FTYPE]} + 25 * FUELCARS + 25 * FUELLVL))
}

build_items() {
    if [ $FRONTLVL -ge $MAXFRONTLVL ]; then
        PLOWTEXT="Front: MAXED"
    else
        PLOWTEXT="Front: ${PLOWNAMES[$((FRONTLVL + 1))]} - ${PLOWPRICE} scrap"
    fi

    if [ $FRONTLVL -eq 0 ]; then
        PREPTEXT="Plow repair - no plow"
    elif [ $PLOWDUR -ge $PLOWMAX ]; then
        PREPTEXT="Plow repair - not needed"
    else
        PREPTEXT="Plow repair +${PLOWREPAIR} - ${PLOWREPPRICE} scrap"
    fi

    REFTEXT="${FTREFNAME[$FTYPE]} +${FTREFAMT[$FTYPE]}${FTUNIT[$FTYPE]:+ ${FTUNIT[$FTYPE]}} - ${FTREFPRICE[$FTYPE]} scrap"

    if [ $GUNS -eq 0 ]; then
        RNDTEXT="Rounds: needs a gun"
    elif [ $AMMOLVL -ge $MAXAMMOLVL ]; then
        RNDTEXT="Rounds: ${AMMONAMES[$AMMOLVL]} - MAXED"
    else
        RNDTEXT="Rounds: ${AMMONAMES[$((AMMOLVL + 1))]} - ${AMMOUPPRICE} scrap"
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
        FUELTEXT="Fuel type: ${FTNAME[$FTYPE]}  >"
    else
        FUELTEXT="Fuel carriage - ${FUELPRICE} scrap"
    fi

    if [ $SOLARCARS -ge 1 ]; then
        SOLTEXT="Solar carriage - OWNED"
    elif [ $FUELCARS -eq 0 ]; then
        SOLTEXT="Solar carriage - locked"
    else
        SOLTEXT="Solar carriage - ${SOLARPRICE} scrap"
    fi

    if [ $FUELLVL -ge $MAXFUELLVL ]; then
        UPTEXT="Fuel upgrade - MAXED"
    else
        UPTEXT="Fuel upgrade LV$((FUELLVL + 1)) - ${FUELUPPRICE} scrap"
    fi

    ITEMS=(
        "$REFTEXT"
        "Repair +20 hp - ${REPAIRPRICE} scrap"
        "Ammo +10 - ${AMMOPRICE} scrap"
        "$RNDTEXT"
        "$PLOWTEXT"
        "$PREPTEXT"
        "$GUNTEXT"
        "$AMMOTEXT"
        "$FUELTEXT"
        "$SOLTEXT"
        "$UPTEXT"
        "Resume journey"
    )
}

set_help() {
    case $CHOICE in
        0) POPMSG="Adds ${FTREFAMT[$FTYPE]} to your ${FTNAME[$FTYPE]} tank" ;;
        8)
            if [ $FUELCARS -gt 0 ]; then
                POPMSG="ENTER or l: pick a fuel type"
            else
                POPMSG="Unlocks fuel types, +25 tank"
            fi
            ;;
        9)
            if [ $FUELCARS -eq 0 ]; then
                POPMSG="Needs the fuel carriage first"
            else
                POPMSG="${HELP[9]}"
            fi
            ;;
        *) POPMSG="${HELP[$CHOICE]}" ;;
    esac
}

draw_menu() {
    build_items

    # keep the cursor inside the scroll window
    if [ $CHOICE -lt $VIEW ]; then
        VIEW=$CHOICE
    fi
    if [ $CHOICE -ge $((VIEW + VISIBLE)) ]; then
        VIEW=$((CHOICE - VISIBLE + 1))
    fi

    local up="---" dn="---"
    if [ $VIEW -gt 0 ]; then up=" ^ "; fi
    if [ $((VIEW + VISIBLE)) -lt ${#ITEMS[@]} ]; then dn=" v "; fi

    goto $MENUTOP 2
    printf '+--- STATION SHOP %s%s+' "$D12" "$up"

    for ((m=0; m<VISIBLE; m++))
    do
        local idx=$((VIEW + m))
        goto $((MENUTOP + 1 + m)) 2
        if [ $idx -eq $CHOICE ]; then
            printf "| > %-28.28s |" "${ITEMS[$idx]}"
        else
            printf "|   %-28.28s |" "${ITEMS[$idx]}"
        fi
    done

    DIV=$((MENUTOP + 1 + VISIBLE))
    goto $DIV 2
    printf '+%s%s+' "$D29" "$dn"
    goto $((DIV + 1)) 2
    printf "| %-30.30s |" "$POPMSG"
    goto $((DIV + 2)) 2
    printf '+%s+' "$D32"
}

# ---- fuel type side panel ----

draw_panel() {
    if [ $CHOICE -ne $IDX_FUEL ] || [ $FUELCARS -eq 0 ]; then
        if [ $PANSHOWN -eq 1 ]; then
            for ((pr=0; pr<=10; pr++))
            do
                goto $((MENUTOP + pr)) $PCOL
                printf '%34s' ''
            done
            PANSHOWN=0
        fi
        return
    fi
    PANSHOWN=1

    local hl=$FTYPE
    if [ $FOCUS -eq 1 ]; then
        hl=$PCHOICE
    fi

    goto $MENUTOP $PCOL
    if [ $FOCUS -eq 1 ]; then
        printf '+=== FUEL TYPE %s+' "$D18E"
    else
        printf '+--- FUEL TYPE %s+' "$D18"
    fi

    for ((t=0; t<5; t++))
    do
        local st mk="  "
        if [ $t -eq $FTYPE ]; then
            st="ACTIVE"
        else
            st="${FTPRICE[$t]} scrap"
        fi
        if [ $FOCUS -eq 1 ] && [ $t -eq $PCHOICE ]; then
            mk="> "
        fi
        goto $((MENUTOP + 1 + t)) $PCOL
        printf "| %s%-9s%-19s |" "$mk" "${FTNAME[$t]}" "$st"
    done

    local cap=$((${FTBASE[$hl]} + 25 * FUELCARS + 25 * FUELLVL))
    local eff=${FTEFF[$hl]}
    local info1
    printf -v info1 "Tank %d   Efficiency %d.%dx" $cap $((eff / 10)) $((eff % 10))

    goto $((MENUTOP + 6)) $PCOL
    printf '+%s+' "$D32"
    goto $((MENUTOP + 7)) $PCOL
    printf "| %-30.30s |" "$info1"
    goto $((MENUTOP + 8)) $PCOL
    printf "| %-30.30s |" "${FTDESC[$hl]}"
    goto $((MENUTOP + 9)) $PCOL
    printf "| %-30.30s |" "$PANMSG"
    goto $((MENUTOP + 10)) $PCOL
    printf '+%s+' "$D32"
}

enter_panel() {
    FOCUS=1
    PCHOICE=$FTYPE
    PCONF=-1
    PANMSG=""
    POPMSG="h=back  j/k=move  ENTER=pick"
}

panel_select() {
    local t=$PCHOICE
    if [ $t -eq $FTYPE ]; then
        PANMSG="already running ${FTNAME[$t]}"
        PCONF=-1
    elif [ $PCONF -ne $t ]; then
        if [ $SCRAP -lt ${FTPRICE[$t]} ]; then
            PANMSG="not enough scrap..."
            PCONF=-1
        else
            PCONF=$t
            PANMSG="ENTER to confirm (tank -> 50%)"
        fi
    else
        SCRAP=$((SCRAP - ${FTPRICE[$t]}))
        FTYPE=$t
        recalc_maxfuel
        FUEL=$((MAXFUEL / 2))
        PCONF=-1
        PANMSG="now running on ${FTNAME[$t]}!"
    fi
}

# ---- purchases ----

buy_refuel() {
    local amt=${FTREFAMT[$FTYPE]} price=${FTREFPRICE[$FTYPE]}
    if [ $FUEL -ge $MAXFUEL ]; then
        POPMSG="already full"
    elif [ $SCRAP -lt $price ]; then
        POPMSG="not enough scrap..."
    else
        SCRAP=$((SCRAP - price))
        FUEL=$((FUEL + amt))
        if [ $FUEL -gt $MAXFUEL ]; then
            FUEL=$MAXFUEL
        fi
        POPMSG="${FTDONE[$FTYPE]}"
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

buy_ammoup() {
    if [ $GUNS -eq 0 ]; then
        POPMSG="you need a gun carriage"
    elif [ $AMMOLVL -ge $MAXAMMOLVL ]; then
        POPMSG="rounds are maxed"
    elif [ $SCRAP -lt $AMMOUPPRICE ]; then
        POPMSG="not enough scrap..."
    else
        SCRAP=$((SCRAP - AMMOUPPRICE))
        AMMOLVL=$((AMMOLVL + 1))
        MAXAMMO=$((MAXAMMO + 10))
        AMMO=$((AMMO + 10))
        AMMOUPPRICE=$((AMMOUPPRICE + AMMOUPUP))
        POPMSG="${AMMONAMES[$AMMOLVL]} rounds loaded!"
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
        PLOWMAX=${PLOWMAXS[$FRONTLVL]}
        PLOWDUR=$PLOWMAX
        POPMSG="${PLOWNAMES[$FRONTLVL]} fitted!"
    fi
}

buy_plowrepair() {
    if [ $FRONTLVL -eq 0 ]; then
        POPMSG="you have no plow"
    elif [ $PLOWDUR -ge $PLOWMAX ]; then
        POPMSG="plow is already fine"
    elif [ $SCRAP -lt $PLOWREPPRICE ]; then
        POPMSG="not enough scrap..."
    else
        SCRAP=$((SCRAP - PLOWREPPRICE))
        PLOWDUR=$((PLOWDUR + PLOWREPAIR))
        if [ $PLOWDUR -gt $PLOWMAX ]; then
            PLOWDUR=$PLOWMAX
        fi
        POPMSG="plow repaired!"
    fi
}

buy_carriage() {
    TYPE=$1

    case "$TYPE" in
        G) PRICE=$GUNPRICE;      OWNED=$GUNS ;;
        M) PRICE=$AMMOCARPRICE;  OWNED=$AMMOCARS ;;
        F) PRICE=$FUELPRICE;     OWNED=$FUELCARS ;;
        S) PRICE=$SOLARPRICE;    OWNED=$SOLARCARS ;;
    esac

    if [ $OWNED -ge 1 ]; then
        POPMSG="you already have one"
    elif [ "$TYPE" = "S" ] && [ $FUELCARS -eq 0 ]; then
        POPMSG="needs a fuel carriage first"
    elif [ $NCAR -ge $MAXCAR ]; then
        POPMSG="train is full ($MAXCAR max)"
    elif [ $SCRAP -lt $PRICE ]; then
        POPMSG="not enough scrap..."
    else
        SCRAP=$((SCRAP - PRICE))
        CARS+=("$TYPE")
        NCAR=$((NCAR + 1))
        BASEX=$((2 + NCAR * CARW))

        case "$TYPE" in
            G)
                GUNS=1
                MAXAMMO=$((MAXAMMO + 10))
                AMMO=$((AMMO + 10))
                POPMSG="gun added! it fires itself"
                ;;
            M)
                AMMOCARS=1
                MAXAMMO=$((MAXAMMO + 20))
                AMMO=$((AMMO + 20))
                POPMSG="ammo carriage! filled free"
                ;;
            F)
                FUELCARS=1
                recalc_maxfuel
                FUEL=$((FUEL + 25))
                POPMSG="fuel carriage! fuel types open"
                ;;
            S)
                SOLARCARS=1
                POPMSG="solar panel! charges battery"
                ;;
        esac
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
        recalc_maxfuel
        FUEL=$((FUEL + 25))
        FUELUPPRICE=$((FUELUPPRICE + FUELUPUP))
        POPMSG="fuel carriage is now LV$FUELLVL!"
    fi
}

shop() {
    CHOICE=0
    VIEW=0
    FOCUS=0
    PCHOICE=$FTYPE
    PCONF=-1
    PANMSG=""
    PANSHOWN=0

    build_items
    local n=${#ITEMS[@]}
    VISIBLE=$(( $(tput lines) - MENUTOP - 4 ))
    if [ $VISIBLE -gt $n ]; then VISIBLE=$n; fi
    if [ $VISIBLE -lt 5 ]; then VISIBLE=5; fi

    set_help

    while read -rsn1 -t 0.01 JUNK; do :; done

    draw_stats
    draw_menu
    draw_panel

    while true
    do
        read -rsn1 KEY
        if [ "$KEY" = $'\e' ]; then
            read -rsn2 -t 0.1 REST
            KEY="$KEY$REST"
        fi

        if [ $FOCUS -eq 1 ]; then
            # ---- fuel type panel has focus ----
            case "$KEY" in
                k|$'\e[A')
                    PCHOICE=$(( (PCHOICE + 4) % 5 ))
                    PCONF=-1
                    PANMSG=""
                    ;;
                j|$'\e[B')
                    PCHOICE=$(( (PCHOICE + 1) % 5 ))
                    PCONF=-1
                    PANMSG=""
                    ;;
                h|$'\e[D'|$'\e')
                    FOCUS=0
                    PCONF=-1
                    PANMSG=""
                    set_help
                    ;;
                ""|" ")
                    panel_select
                    ;;
            esac
        else
            # ---- main shop menu has focus ----
            case "$KEY" in
                k|$'\e[A')
                    CHOICE=$(( (CHOICE + n - 1) % n ))
                    set_help
                    ;;
                j|$'\e[B')
                    CHOICE=$(( (CHOICE + 1) % n ))
                    set_help
                    ;;
                l|$'\e[C')
                    if [ $CHOICE -eq $IDX_FUEL ] && [ $FUELCARS -gt 0 ]; then
                        enter_panel
                    fi
                    ;;
                ""|" ")
                    case $CHOICE in
                        0) buy_refuel ;;
                        1) buy_repair ;;
                        2) buy_ammo ;;
                        3) buy_ammoup ;;
                        4) buy_plow ;;
                        5) buy_plowrepair ;;
                        6) buy_carriage G ;;
                        7) buy_carriage M ;;
                        8)
                            if [ $FUELCARS -gt 0 ]; then
                                enter_panel
                            else
                                buy_carriage F
                            fi
                            ;;
                        9) buy_carriage S ;;
                        10) buy_fuelup ;;
                        11) break ;;
                    esac
                    ;;
            esac
        fi

        render_scene
        draw_stats
        draw_menu
        draw_panel
    done

    local last=$((MENUTOP + 1 + VISIBLE + 2))
    if [ $last -lt $((MENUTOP + 10)) ]; then
        last=$((MENUTOP + 10))
    fi
    for ((r=MENUTOP; r<=last; r++))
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
                pick_type
                ZALIVE[$z]=1
                ZT[$z]=$NEWT
                ZHP[$z]=${ZHPMAX[$NEWT]}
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
            ZX[$z]=$((${ZX[$z]} - ${ZSPD[${ZT[$z]}]}))

            if [ ${ZX[$z]} -gt $FRONT ]; then
                zsprite $z
                goto 9 ${ZX[$z]}
                echo -n "$ZS"
            else
                T=${ZT[$z]}
                EFF=0
                if [ $PLOWDUR -gt 0 ]; then
                    EFF=$FRONTLVL
                fi

                kill_zombie $z ram

                if [ $((RANDOM % (4 + EFF))) -eq 0 ]; then
                    DMG=$((ZDMGT[T] - 2 * EFF))
                    if [ $DMG -lt 1 ]; then
                        DMG=1
                    fi
                    HEALTH=$((HEALTH - DMG))
                    MSG="$MSG ... ouch! -$DMG health"
                fi

                if [ $EFF -gt 0 ]; then
                    PLOWDUR=$((PLOWDUR - ZWEAR[T]))
                    if [ $PLOWDUR -le 0 ]; then
                        PLOWDUR=0
                        MSG="$MSG - PLOW BROKE!"
                        MSGTIMER=16
                    fi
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
    printf "%-70s" "$MSG"
    if [ $MSGTIMER -gt 0 ]; then
        MSGTIMER=$((MSGTIMER - 1))
        if [ $MSGTIMER -eq 0 ]; then
            MSG=""
        fi
    fi

    BURN=$(( (10 - NCAR + FUELLVL) * ${FTEFF[$FTYPE]} / 10 ))
    if [ $BURN -lt 1 ]; then
        BURN=1
    fi
    if [ "$STATE" != "shop" ] && [ $((FRAME % BURN)) -eq 0 ]; then
        FUEL=$((FUEL - 1))
    fi

    # solar carriage charges the battery while driving
    if [ $SOLARCARS -eq 1 ] && [ $FTYPE -eq 1 ] && [ "$STATE" != "shop" ] && [ $FUEL -lt $MAXFUEL ] && [ $((FRAME % SOLAREVERY)) -eq 0 ]; then
        FUEL=$((FUEL + 1))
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