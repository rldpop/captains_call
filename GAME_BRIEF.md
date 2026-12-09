# Captain's Call: game brief

A T20 cricket strategy game for phones. Written on 9 December 2026 from the current code. The in-app
*How to play* page (`lib/screens/how_to_play_screen.dart`) gives players the same rules.

## The pitch

You are the captain. You don't bat or bowl. You pick the XI, set the batting order and make the call every
over, then watch each ball play out from the players' real T20 international records. A good captain reads
the ground, the phase of the innings and the matchup, then picks the plan that fits.

## At a glance

| | |
|---|---|
| Genre | Cricket strategy and team management, T20 format |
| Platforms | Android and iOS (Flutter), portrait only, light and dark themes |
| Match length | 20 or 5 overs a side |
| Players | Real T20I records from 9 teams: Australia, Bangladesh, England, India, New Zealand, Pakistan, South Africa, Sri Lanka and West Indies |
| Modes | Play vs System, My Club vs System, Play Online, Transfer Market |
| Account | None needed for Play vs System. Google sign-in for the club and online play |
| Home market | India: money in ₹ crore and lakh, daily limits reset at midnight India time, servers in Mumbai (`asia-south1`) |

## Design pillars

1. **Captaincy, not reflexes.** Every input is a decision: who plays, who bats where, who bowls and which
   plan to use. There is no timing or aiming.
2. **Real records decide each ball.** Outcomes come from each batter's and bowler's actual T20I numbers,
   split by phase of the innings.
3. **Every call shows its numbers.** Pickers show phase strike rates, economies and averages, so a player
   can reason out a choice instead of guessing.
4. **Fair online play.** The server rolls every ball and keeps each side's choices hidden. Phones only
   replay what the server decided.

## Core loops

**Match loop:** pick the XI → toss → choose the openers → each over, pick a plan (and a bowler when
fielding) → watch the over ball by ball → pick the next batter after a wicket → innings break with the
target → the chase → result and scorecard.

**Club loop (signed in):** play 20-over online matches → earn money → buy, sell and swap players in the
Transfer Market → field a stronger squad online.

## Game modes

| Mode | Opponent | Player pool | Budget | Sign-in | Pays |
|---|---|---|---|---|---|
| Play vs System | The System (AI) | One era: 2005–15 (179 players), 2016–22 (162) or 2023–26 (119, the default) | ₹100 Cr purse | No | Nothing |
| My Club vs System | The System | The player's club squad | None: the players are already owned | Google | Nothing |
| Play Online | A random player who chose the same match length | The player's club squad | None | Google | 20 overs: ₹50 L for a win, ₹15 L for a loss or tie. 5 overs: nothing |
| Transfer Market | None | 227 market players | Club balance | Google | Not applicable |

Before a match the player picks the match length (20 or 5 overs), the stadium and, for Play vs System, the
era. Play vs System offers six stadiums, one per country: Wankhede (India), Perth Stadium (Australia),
Lord's (England), Bay Oval (New Zealand), Kingsmead (South Africa) and Gaddafi Stadium (Pakistan). Each
shows its average first-innings score and a Batting, Balanced or Bowling tag. The Play Online page, which
also sets the stadium for My Club vs System, offers the same stadiums except Lord's, which appears only in
the 2005–15 data. An online match is played at the stadium chosen by the player who was already waiting in
the queue.

## Building the XI

- **Rules:** exactly 11 players, at least one wicketkeeper and at least 5 bowling options (bowlers,
  all-rounders and part-timers). Against the System, the XI must also fit the ₹100 Cr purse.
- **The System picks first** in Play vs System, and its players can't be picked. In My Club matches it
  never takes one of the player's own squad.
- **Tools:** search, role chips, a country filter (Play vs System), and sorting by price, name or role.
  Auto-fill completes a legal XI, Auto order sorts the batting order by total runs, players can be dragged
  to reorder, and tapping a photo shows the player's record.
- **Play vs System prices:** ₹2–20 Cr in ₹0.5 Cr steps, worked out from the era's stats. Batting value
  weights strike rate above average. Bowling value uses economy, average and strike rate. Small samples are
  discounted, and all-rounders get extra credit for their second skill.
- **Club prices:** fixed card prices of ₹1–15 Cr from `assets/club_catalog.json`. The same prices apply in
  the market and online.

## The captain's calls

- **Toss:** a coin flip. The winner chooses to bat or bowl.
- **Openers:** the batting side picks two openers and who faces first.
- **Every over:** the batting side picks a batting plan. The fielding side picks a bowler and a bowling plan.
- **After a wicket:** the batting side picks the next batter.

**Batting plans**

- *Balanced:* the players' natural game.
- *Aggressive:* more fours and sixes, more wickets, fewer dots and singles.
- *Rotate strike:* more ones and twos, fewer boundaries, fewer wickets.
- *Defensive:* protects the wicket and scores slowly.
- *Shield tail:* when a recognised batter is on strike with a tail-ender at the other end, the batter
  refuses singles on balls 1–4 and looks for one on balls 5–6 to keep the strike.

**Bowling plans**

- *Attack for wickets:* more wickets, slightly more boundaries, fewer dots.
- *Yorkers:* fewer boundaries, more dots and wickets, more wides.
- *Contain runs:* fewer boundaries, more dots, fewer wickets.

**Bowling limits:** a bowler can bowl at most a fifth of the overs (4 in a 20-over match, 1 in a 5-over
match) and never two overs in a row. The bowler list only offers bowlers who still leave a legal way to
finish the innings.

### Match phases

The powerplay is the first 30% of the overs (overs 1–6 of a T20). The death is the last 25% (overs 16–20).
The overs in between are the middle overs. The phase changes the base rates: more fours in the powerplay;
more sixes, twos and wickets at the death; more dots and singles in the middle. It also changes how strongly
each plan works:

| Plan | Powerplay | Middle | Death |
|---|---|---|---|
| Aggressive | 1.0 | 0.85 | **1.1** |
| Rotate strike | 0.7 | **1.1** | 0.7 |
| Defensive | 0.85 | **1.0** | 0.6 |
| Attack for wickets | **1.1** | 1.0 | 0.8 |
| Yorkers | 0.4 | 0.6 | **1.2** |
| Contain runs | 0.8 | **1.1** | 0.8 |

*1.0 is the plan's full effect, and bold marks each plan's best phase. Balanced has no effect to scale, and
Shield tail works the same in every phase. The values are `_batStr` and `_bowlStr` in `lib/engine.dart`.*

## How a ball is decided

Each delivery is a weighted random draw over dot, 1, 2, 3, 4, 6, wicket, wide and no-ball. The weights start
from typical T20 rates (about 30% dots, 34% singles, 13% fours, 7% sixes and 5.5% wickets), then change
with:

1. **The matchup:** the batter's strike rate and average in this phase against the bowler's economy and
   wicket rate in this phase, each compared with the whole player pool. Thin records are pulled toward the
   pool average, and a specialist bowler with little batting record is treated as a tail-ender.
2. **Settling in:** a new batter is more likely to get out and hits fewer boundaries in the first few
   balls. Weaker batters take longer to settle.
3. **The phase and both captains' plans**, scaled by the table above.
4. **The ground:** a stadium whose average score is above the overall average gives more boundaries and
   fewer wickets. A low-scoring ground does the reverse.
5. **Free hit:** after a no-ball, the next ball can't take a wicket and boundaries are much more likely.

Wickets split roughly into 62% caught (caught and bowled included), 18% bowled, 11% lbw, 5% run out (not
credited to the bowler) and 4% stumped. A match ends in a win by runs, a win by wickets (with balls to
spare) or a tie. There is no Super Over.

## The System (AI opponent)

- Plays under one of ten made-up team names, such as Royal Strikers, Harbour Titans and Desert Falcons.
- **XI:** 5 bowlers, 5 batters and one more batter or all-rounder, including a keeper and within the ₹100 Cr
  purse. Some randomness makes it change from match to match.
- **Bowling:** the eligible bowler with the best economy for the phase, with a little noise. Plans: Attack
  70% of the time in the powerplay, Contain or Attack evenly in the middle overs, Yorkers 60% of the time
  at the death.
- **Batting first:** Aggressive 40% of the time in the powerplay and 60% at the death, Rotate strike 30% of
  the time in the middle overs, Balanced otherwise.
- **Chasing:** Aggressive when it needs more than 11 an over, Rotate strike when it needs under 6.5, and
  Balanced in between.
- **Wickets down:** with 7 or more wickets down, it often holds back from Aggressive in either innings.
- **Toss:** it bats or bowls at random.
- **Autoplay** is available in matches against the System only. It plays the rest of the current innings
  with the System's logic for both sides, until the innings ends or the player taps Stop.

## My Club and the Transfer Market

Signing in with Google gives the player one club squad. It is used for online matches and for My Club vs
System, whatever era Play vs System is set to. The server owns the squad, the balance and the daily counts;
the app only displays them.

- **Starting squad:** 15 players dealt at random: 1 keeper, 7 batters, 6 bowlers and 1 all-rounder. One
  costs ₹12–15 Cr, three cost ₹8–12 Cr and eleven cost under ₹8 Cr. It can always field a legal XI.
- **Starting balance:** ₹0. Money comes from selling players and from online rewards.
- **Squad size:** 15 to 25 players.
- **Minimums:** 6 batters (all-rounders count), 6 bowling options and 2 keepers. A transfer may not take the
  squad below a minimum, or further below one it already misses. A starting squad has only 1 keeper, so that
  keeper can't be sold.
- **Buy** at the card price. **Sell** for the full card price, so selling loses nothing. **Exchange** an
  owned player for a market player of the same price or cheaper. No money changes hands, so swapping down
  gives up the difference.
- **Daily limits:** 5 buys, 5 sells and 5 exchanges, reset at midnight India time.
- **The market:** 227 players from the two most recent eras, priced ₹1–15 Cr (median ₹5 Cr): 18 at
  ₹12–15 Cr, 34 at ₹8–12 Cr and 175 under ₹8 Cr.
- **Rewards:** a 20-over online match pays ₹50 L for a win and ₹15 L for a loss or a tie. If a player loses
  connection mid-match, the opponent is paid for a win and the player who dropped gets nothing. 5-over
  matches, abandoned matches and matches against the System pay nothing.

A new club starts at the 15-player minimum with ₹0, so it can neither sell nor buy at first. Its first moves
are exchanges and online matches: two online wins (₹1 Cr) buy the cheapest player on the market.

## Online play

- **Matchmaking:** *Find online opponent* pairs the player with someone waiting for the same match length.
  If no one is waiting, the player joins the queue until someone arrives or the player cancels.
- **Team name:** each player saves a team name that no one else can use. Opponents see it.
- **The server runs the match.** Phones never write match data. Each side sends its choices, and once both
  are in, the server plays the over with secure randomness. Both phones then replay it ball by ball with the
  same animations. Neither side can see the other's choices before the over is played.
- **Decision clock:** 60 seconds to pick the XI, 30 seconds for each choice in the match (the openers, each
  over, the next batter) and 5 seconds for the toss winner's bat-or-bowl call. When time runs out, a choice
  is made automatically: the XI is filled from the squad, a late toss winner bats, the top two in the
  batting order open, the next in the order comes in, batting is Balanced, and the first eligible bowler
  bowls with Attack.
- **Connection:** phones check in about every 15 seconds. A player who can't be reached for a minute
  forfeits.
- **Daily limit:** 20 online matches a day per player. A match counts as soon as two players are paired,
  so leaving and searching again doesn't avoid the limit.
- Autoplay is not available online.

## Presentation

- A coin-flip animation for the toss, shown whoever wins.
- Each ball flashes its result: FOUR!, SIX!, WICKET! or NO BALL! FREE HIT. A six sends the ball off the
  screen with banners, a wicket scatters the stumps and shakes the screen, and the phone vibrates lightly.
- Batters who reach 50, 100, 150 and so on get a milestone card with confetti.
- Player cards show 268 head-shots and country flags. Stadium cards show photos of the grounds.
- The full scorecard is one tap away during a match: batting, extras, fall of wickets and bowling figures.

## Tech at a glance

| Part | What it is |
|---|---|
| App | Flutter (Dart), no WebView. The match engine is `lib/engine.dart` and the game state machine is `lib/controller.dart` |
| Backend | Firebase: Google sign-in, Firestore and Cloud Functions in TypeScript (`functions/src`) |
| Online engine | A server-side port of the match engine in `functions/src/cc/` |
| Game data | `assets/player_stats_*.json` (one file per era, plus the online and club set) and `assets/club_catalog.json` (card prices). `functions/buildOnlineDataset.js` and `functions/buildClubCatalog.js` build the online set and the prices |
| Offline | Play vs System runs entirely on the phone. If Firebase isn't available, the online features are hidden |

## In the code, not yet in the game

- The server accepts 10-over online matches; the app offers only 20 and 5 overs.
- The server supports private matches joined with a code (`ccCreate`, `ccJoin`); the app only offers random
  matchmaking.
- The server keeps points and matches played and won for each user; only the developer test screen shows
  them.
