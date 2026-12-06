# trainy_bashed
choo choo train

## game idea
- you start with a simple train, nothing attached
- you are driving a train in a zombie apocalypse
- you upgrade your train on stops and number of zombies you are kill - and get scraps
- you have to survive the stations and can upgrade only when you reach a station
- every time you kill zombie it gives scraps, scraps can be traded to upgrade the train

## to install, run
```
curl -fsSL https://raw.githubusercontent.com/rajawatsid/trainy_bashed/main/install.sh | bash
```

## roadmaps
### make moving train
- [x] train moves across terminal, it should stay in left sided
- [ ] adjust speed
- [x] ASCII train

### stats
- [x] variables like health, fuel, scrap, kills, and distance from station
- [x] status bar at top of screen
- [x] fuel burns as train moves, add fuel types
    - [x] coal
    - [x] diesel
    - [x] biofuel
    - [x] nuclear
- [x] game is over when health or fuel end

### zombies
- [x] zombies appear at random on track
- [x] add different types of zombies
    - [x] normal, driving can kill them
    - [x] brutee
    - [x] runner
- [x] zombie if reaches train, damages it

### stations
- [x] should appear at every few distance
- [x] when train stops, an shop menu should be given
- [x] shop menu
    - [x] repair
    - [x] refuel
    - [x] upgrades
- [x] leave station to continue

### upgrades
- [x] armor carriage
- [x] gun carriage
- [x] fuel tank carriage, for more fuel (not applicable for nuclear fuel, need special carriage for that)

## game logic
| Stat | Start Value |
|------|-------------|
|health| 100         |
|fuel  | 100         |
|scrap | 0           |
|armor | 0           |
|damage| 1           |

### how train gets damaged
on loop of game
- roll random number to see if zombie span
- zombie walks towards train
- in unarmored train, zombie can have a random roll. It can either die, or die and damage train

### fuel management
- extra carriage make train heavier, so they use bit more fiel
- refual at stations for scraps

### Balance rules (starting numbers, tweak while playtesting)
- Zombie spawn chance goes up slowly with DISTANCE.
- Zombie attack starts at 5 and grows every station.
- Scrap per kill is small (2 to 5), so upgrades feel earned.
- Prices go up each time you buy the same upgrade.
- Repair costs scrap. You can't just heal for free.
- Rule of thumb: a player who plays well should *just barely*
  afford the next upgrade by the next station.

