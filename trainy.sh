#!/bin/bash

clear

WIDTH=($tput cols)
TRAIN="🚂"

# to move train across screen
for ((i=0; i<WIDTH; i++))
do
    printf "/r%*s%s" "$i" "" "$TRAIN"
    sleep 0.1
done
echo ""