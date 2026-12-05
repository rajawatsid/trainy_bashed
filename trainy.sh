#!/bin/bash


WIDTH=$(tput cols)
TRAIN="choo"
SPEED=0.05    # smaller number = faster train

LINE1="   _____  \  /"
LINE2=" _|   []|__||_"
LINE3="/_{O}-{O}-{O}_\ "

for ((i=0; i<WIDTH; i++))
do
    clear

    # for space before train
    SPACES=$(printf "%*s" "$i" "")
    
    echo "${SPACES}${LINE1}"
    echo "${SPACES}${LINE2}"
    echo "${SPACES}${LINE3}"
    

    sleep $SPEED
done