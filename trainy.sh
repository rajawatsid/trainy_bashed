#!/bin/bash


WIDTH=$(tput cols)
TRAIN="choo"
SPEED=0.05    # smaller number = faster train

LINE1="  _____  \  /"
LINE2=" |   []|__||_"
LINE3=" {O}-{O}-{O}_\ "

for ((i=0; i<WIDTH; i++))
do
    printf "\r%*s%s" "$i" "" "$TRAIN"
    sleep $SPEED
done
echo ""