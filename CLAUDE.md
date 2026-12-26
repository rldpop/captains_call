# Captain's Call: game brief

A T20 cricket strategy game for phones. Written on 9 December 2026 from the current code. The in-app
*How to play* page (`lib/screens/how_to_play_screen.dart`) gives players the same rules.

## Working rules for Claude

- **Ask before starting an Android emulator**, every time: this PC is slow and the emulator slows it further. Say
  what you want to check, and wait for a yes. Prefer `flutter test` or a connected phone where they can answer the
  question. Shut the emulator down as soon as the check is done.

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
| Modes | Quick Play, Daily Challenge, My Club vs System, Play Online, Transfer Market |
| Account | None needed for Quick Play. Google sign-in for the tournament, the club and online play |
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

**Match loop:** pick the XI → toss → team sheets → choose the openers → each over, pick a plan (and a bowler when
fielding; the batting side sees the bowler first) → watch the over ball by ball → after a wicket, the next
batter comes in and either side may change its plan for the rest of the over → innings break with the
target → the chase → result and scorecard.

**Tournament loop (signed in, daily):** today's era → challenge 1 on ₹110 Cr against a ₹100 Cr System XI → win →
challenge 2 on ₹120 Cr against ₹130 Cr → win → challenge 3 on ₹130 Cr against ₹150 Cr → each challenge allows 3 tries, each loss takes ₹2 Cr off
that challenge's purse, and the third loss at one ends the run; everything resets at midnight India time.

**Club loop (signed in):** play 20-over online matches → earn money → buy, sell and swap players in the
Transfer Market → field a stronger squad online.

## Game modes

| Mode | Opponent | Player pool | Budget | Sign-in | Pays |
|---|---|---|---|---|---|
| Quick Play | The System (AI) | One era: 2005–15 (179 players), 2016–22 (162) or 2023–26 (119, the default) | ₹100 Cr purse | No | Nothing |
| Quick Play: Captain's Draft | The System | The same eras, picked in turns | None | No | Nothing |
| Daily Challenge | The System, 3 daily challenges | One era a day, by the date: 2023–26, 2016–22 or 2005–15, at tournament prices | ₹110 / ₹120 / ₹130 Cr by challenge, less ₹2 Cr per loss there | Google | Nothing |
| My Club vs System | The System | The player's club squad | None: the players are already owned | Google | Nothing |
| Play Online | A random player who chose the same match length | The player's club squad | None | Google | 20 overs: ₹1 Cr for a win, ₹30 L for a loss or tie. 5 overs: nothing |
| Play with a friend | A friend who joins the player's room with its code | The player's club squad | None | Google | Nothing |
| Transfer Market | None | 119 market players (the 2023–26 era) | Club balance | Google | Not applicable |

Before a match the player picks the match length (20 or 5 overs), the stadium and, for Quick Play, the
era (the latest first). Quick Play offers four stadiums: Wankhede (India), Lord's (England), Bay Oval (New Zealand) and
Gaddafi Stadium (Pakistan). Perth Stadium and Kingsmead were taken out of the choice (`offered` in `lib/stadiums.dart`)
but Daily Challenge still uses all six. Each shows its average first-innings score and a Batting, Balanced or Bowling
tag. The Play Online page, which also sets the stadium for My Club vs System, offers the same except Lord's, which appears only in
the 2005–15 data. An online match is played at the stadium chosen by the player who was already waiting in
the queue.

## Captain's Draft

A way to pick the teams in Quick Play (built 2026-12-18), and its default since 2026-12-21: *Teams* at the top of the sheet
offers *Captain's Draft* first, then *Purse* (`quickDraft`, true at launch; `draftMode` while such a match is on, in
`lib/controller.dart`). Tests of purse team selection set `quickDraft = false`.

- **Turns:** the user picks one player, the System answers after 0.9 seconds (`draftMs`), until both have 11. The user is
  always first. A pick is final, but the batting order can change until the XI is confirmed.
- **No purse:** prices show nowhere, also not in the record popup; they only sort the list (*Best first*). Picked players
  leave the list.
- **Rules:** 5 bowling options and a keeper for both sides. A player who would leave too few places for them can't be picked,
  and his card says *Need a bowler*, *Need a keeper* or *Bowler or WK* (`draftNeed` in `lib/engine.dart`).
- **The System** takes one of the best left by price, with a little luck, within at most 5 bowlers, 2 all-rounders, 6
  batters and 2 keepers (`draftPick`).
- **The screen** (`_DraftHeader` in `lib/squad_screen.dart`, name chips C, picked 2026-12-21 over the table of rounds): in
  the purse's place, a row for each side, *You 6* and *System 6*, with its picks as name chips (role icon and short name, a tap
  opens the record) in pick order. The row scrolls sideways and follows the newest pick, which is outlined in lime, so the
  header keeps one height. Under them is *Your pick* or *Picking…*, with *Bowlers 1/5* and *Keeper 0/1* (lime until met).
  The filters, the cards and the XI bar are those of every mode. *Auto-fill* finishes the draft for both sides, and asks first.
- **The System's pick** (design B, 2026-12-21): for 1.5 seconds (`draftNewsMs`) it covers the two rows: *SYSTEM'S PICK ·
  ROUND 3*, the short name, and his specialist phase with its key figure (*Middle-overs · Eco 7.0*, *Powerplay · SR 193*),
  or else his role with his overall figure (`_pickNews`). The user's next pick takes it away at once; Auto-fill and reduced
  animations show none.

## Daily Challenge (the tournament)

- **Challenges:** the server makes three challenges each India day, the same for every player, the first
  time anyone asks for them (`tournaments/{day}` in Firestore). Each has a stadium (one of the six featured
  grounds), 20 overs, a System team name and a System XI picked from the day's era at its tournament
  prices within ₹100 Cr, ₹130 Cr and ₹150 Cr (`SYSTEM_BUDGETS_L`, `tourSystemPurses`; changed 2026-12-21 so each
  challenge is harder than the one before), and it spends nearly all of it. The System XI has its usual shape: a keeper
  and 4 more batters, 5 bowlers and one more batter or all-rounder.
- **The era** (built 2026-12-21) goes by the last digit of the India date's day of the month: 1, 4, 7 and 0 the
  2023–26 players (119), 2, 5 and 8 the 2016–22 (162), 3, 6 and 9 the 2005–15 (179) (`eraOfDay` in
  `tournamentRules.ts`, `tourEraOfDay` in `lib/tournament.dart`). It is saved with the challenges and sent as `era`;
  the app plays the match on that era's data (`tourWorlds`, `tourEra` in `lib/controller.dart`) and keeps it for the
  match even if the day turns. The page shows it on the next challenge (*Challenge 2 · 2016–22 era · Wankhede*), and the
  rules sheet has a row for it.
- **The purse:** fixed for each challenge: ₹110 Cr, ₹120 Cr, then ₹130 Cr (`PURSES_L`). Each loss, tie or left match takes ₹2 Cr off that challenge's purse for the retry (`LOSS_CUT_L`), so
  challenge 1 is played on ₹110, ₹108, then ₹106 Cr; the next challenge starts on its full purse. The player builds
  an XI from the day's era (not the club squad), without the System's players. The net run rate doesn't change the purse; it
  only ranks the leaderboard. An all-out side counts its full 20 overs in the NRR, as in cricket.
- **The run:** the challenges are played in order, and each opens only when the one before is won (the
  server refuses any other). Each challenge allows 3 tries (`MAX_TRIES`): a loss, a tie or leaving a match
  after the XI is locked uses one, and the player may pick a new XI and retry (Retry on the result panel or
  on the page). The third failed try ends the run for the day; winning all three makes the player
  the day's champion. Every player meets the same three System XIs.
- **Leaderboard:** the day's top 10 (`tournaments/{day}/board`), ranked by wins first (champions with 3
  above players with 2), then by the average net run rate of the three challenges. A player gets a line once they have played all three (won the first two, then played
  the third, won or lost). Each challenge counts its latest try; a latest try that was left keeps them off it. It shows the player's team name and starts
  empty each day.
- **The page** (`lib/screens/tournament_screen.dart`), in the match screen's look and old gold, fits on one screen without
  scrolling. The bar has the time left today (*Ends in 6h 20m*) and an ⓘ. The next challenge is open, in
  plain text like the match screen's score (picked 2026-12-18): *Challenge 2* in lime with the stadium and its average, the
  team, the tries as dots, *Your purse* and *Their XI* small on one line, and *Play* or *Retry challenge N*. Keep colour
  quiet there: old gold only on the bars, your leaderboard line, the light theme's button, the trophy and the star, and no
  tiles or red. The other two are a line each: ✓ or ✕ with the score, or a lock with the cost of their XI. When the run is over, a card says *Out of tries* or
  *Champion today*. Below is the top 3 of the leaderboard (5 on phones over 860 high), with your own line always in it.
  Sheets open with a tap: their XI, a played match (after a loss, from the tries), the top 10 and the rules.
- **Explaining the rules:** a short *How it works* sheet opens on the first visit (ⓘ reopens it): the purses of the three
  challenges as a table and four rows. Elsewhere: a strip on the squad screen naming the opponent and the try, a
  confirmation before the XI is locked (leaving after that is a loss and uses a try), and the NRR and the next purse on
  the result card.
- **Money:** the tournament purse is for the tournament only. It never reaches the club wallet, and it goes
  back to ₹110 Cr at midnight India time with the next day's challenges.
- **How it runs:** the match is played on the phone, as in Quick Play, with autoplay. The server checks
  the XI when it is locked (`tourStart`) and gets both innings when the match ends (`tourResult`), works out
  the NRR and sets the purse for the next match. A result the phone could not send is sent the next time the tournament page
  opens; a match that was never reported counts as left. Code: `functions/src/cc/tournament.ts`,
  `tournamentRules.ts`, `lib/tournament.dart` and `lib/screens/tournament_screen.dart`.

## Building the XI

- **Rules:** exactly 11 players, at least one wicketkeeper and at least 5 bowling options (bowlers,
  all-rounders and part-timers). Against the System, the XI must also fit the ₹100 Cr purse (in the
  tournament, the day's tournament purse).
- **The System picks first** in Quick Play, and its players can't be picked. In My Club matches it
  never takes one of the player's own squad.
- **The screen** (`lib/squad_screen.dart`), in the match screen's look: on top a green title bar and, in plain
  text like the match score (picked 2026-12-18), the purse (the size of the squad online and in My Club), *Need 8 more* with
  the money left for each, and a thin bar each for *Picked*, *Bowlers* and *Keeper*, lime until there are enough; then the filters and the players. At the foot, under the
  thumb, are *Your XI* (11 slots) and its button (`_XIBar`). When the purse changes it counts to the new amount behind a
  soft highlight that fades (`_PurseFigure`; at once with animations reduced). Under ₹50 Cr with more than 6 to pick
  (`purseTight`, picked 2026-12-21) the purse, *left · max ₹8.5 Cr on one* and the money each turn amber (`p.orange`),
  or it says *left · too little for 8 more* when even the cheapest free players can't fill the places (`xiOutOfReach`).
  At any time, a player who fits the purse but would leave too little for the cheapest players in the other open
  places has an amber price and **+** (`maxOnOne`, `leavesShort` in `lib/controller.dart`; prices only, not the
  bowler and keeper rules). In 2023–26 the cheapest 8 cost about ₹53 Cr, so under ₹50 Cr with 8 open is already too little. *Batting order* slides up from it over the list. The
  button ignores taps for 0.4 seconds after the XI changes, so that a double tap on *Auto-fill* can't confirm the XI.
- **Player plates:** the same in every mode, a plain card each (`_PlayerRow`, picked 2026-12-18) with a thin outline and no shadow:
  the role's icon without a tile, a line from border to border, the short name in SemiBold (*M Nawaz*; full names if two would read the same) and
  flag over the specialist phase, the figures, a line, and the price over a **+** or, for a picked player, a **−**; or
  *Taken*, *XI full* or what he costs over the purse. The figures have one heading over the list, SR and Avg, Eco or
  Avg/Eco by who is listed (`_ListHead`), and an all-rounder has two rows, batting with a small bat over bowling with a small
  ball. It shows no batting number and no count of players. Role
  colours here: green bat, teal ball, gold keeper (`roleInk`, and `RoleGround`
  for tiles), so red means only *can't afford*. A tap on the icon opens the player's record. The plate's parts and the icon filters are in `lib/player_plate.dart`, shared with the Transfer Market and the
  record popup. The team sheets keep the initials avatar.
- **Tools:** role chips and a country filter. In Quick Play and the tournament the chips are cricket icons with
  tiny labels (`IconFilters` in `lib/player_plate.dart`, drawn in `lib/filter_icons.dart`), all on one row:
  All, BAT, BWL, AR and WK, then the specialists PP (powerplay, with bat or ball), MID (middle-order batters)
  and FIN (finishers), which combine with the role and country and turn off on a second tap
  (`phaseMatches` in `lib/engine.dart`). With BWL on, MID and FIN mean bowlers at their best in the middle overs or at
  the death; with AR, bat or ball, and the country. Online and My Club keep text chips with counts. In every mode a
  *Price* button over the list flips between dearest and cheapest first. Search is built but hidden (`_showSearch`).
  Picking a player opens a sheet of the 11 batting slots: tapping an open slot puts them there (the open
  slots before it stay open, and the match bats the XI in slot order with the gaps closed), and *Place by
  runs* puts them just below the last pick with as many runs in this era. A full-width *Auto-fill* button
  under the 11 slots completes the XI in every mode and gives way to *Confirm XI* at 11; it slots its picks in by runs, and drops the dearest picks, with a
  message, when the XI can't be completed within the purse. Auto order packs and sorts the XI by runs,
  players can be dragged or tapped onto another slot to reorder, and tapping a player's icon shows their record (`xiSlots` in `lib/controller.dart`).
- **Quick Play prices:** worked out from the era's stats on a ₹2–20 Cr scale in ₹0.5 Cr steps; in
  practice the cheapest player costs ₹4–5.5 Cr and the median about ₹10–11.5 Cr, so the cheapest legal XI
  costs about ₹70 Cr. Batting value weights strike rate above average. Bowling value uses economy, average
  and strike rate. Small samples are discounted, and all-rounders get extra credit for their second skill.
- **Tournament prices:** each era's players priced the same way from that era's stats, which also decide their
  balls in tournament matches, so they are the Quick Play prices. 2023–26: ₹5.5–20 Cr, median ₹10 Cr, cheapest 11
  ₹69 Cr; 2016–22: ₹4–20 Cr, median ₹11.5 Cr, cheapest 11 ₹72.5 Cr; 2005–15: ₹5–20 Cr, median ₹11 Cr, cheapest 11
  ₹69.5 Cr. `functions/buildTournamentPrices.js` writes `assets/tournament_prices.json` and
  `functions/tournament_prices.json`: `players` is the 2023–26 table (the club copies it), and `eras` has a table
  for each era with its players' roles, which the server uses for the older eras. The app and the server both use it.
- **Club prices:** the tournament's 2023–26 prices, copied into `assets/club_catalog.json` by
  `functions/buildClubCatalog.js`, so every player costs the same in the market, online, My Club and the
  tournament.

## The captain's calls

- **Toss:** a coin flip. The winner chooses to bat or bowl.
- **Team sheets:** after the toss, in every mode, a page shows both elevens in batting order (`lib/team_sheet.dart`),
  one side at a time: it opens on the opponent's, and a tab or a swipe turns to *Your XI*. Each row has the role and two
  figures of the player's record, and a tap opens all of it. The button goes on to the openers or the match.
- **Openers:** the batting side picks two openers and who faces first.
- **Every over:** the fielding side picks a bowler and a bowling plan first. The batting side then sees the
  bowler, never the plan, and picks a batting plan, as in real cricket. The System names its bowler as soon
  as the previous over ends; online, the bowling side locks its choice first and the batting side locks last.
- **After a wicket:** the batting side picks the next batter. With balls left in the over, it may also change
  its batting plan for the rest of the over; then the bowling side sees the new batter and may change its
  bowling plan. A change stays hidden until both sides have chosen, and the over's summary lists the plans in
  order (for example *aggressive → defensive*). A wicket on the innings' last ball brings no one in.

**Batting plans**

- *Balanced:* the players' natural game.
- *Aggressive:* more fours and sixes, more wickets, fewer dots and singles.
- *Rotate strike:* more ones and twos, fewer boundaries, fewer wickets.
- *Defensive:* protects the wicket and scores slowly.
- *Shield tail:* when a recognised batter is on strike with a tail-ender at the other end, the batter
  refuses singles on balls 1–4 and looks for one on balls 5–6 to keep the strike. The card shows only
  when exactly one batter at the crease is a tail-ender (`shieldUseful` in `lib/controller.dart`).
- *Go for it* (key `go`, built 2026-12-22): one batter hits a boundary or gets out, and the other plays Balanced
  (`OverCtx.planFor`). Its card shows where Shield tail's doesn't. A popup asks who goes for it (`GoPicker` in
  `lib/game_screen.dart`), with each batter's chance of a four or six and of getting out each ball (`goForItOdds`), against
  the bowler and ground but not the hidden bowling plan. It lasts until he is out or the over ends; then the plan picked
  before it is back. After a wicket only the batter still in can. It is for a slow scorer who won't get out, with hitters to
  come: in simulated innings it added about 4 to 7 runs there, but it costs runs when only the tail is left. The System
  never uses it. The weights are `_goForIt` in `lib/engine.dart` and `GO_FOR_IT` in `functions/src/cc/world.ts`: keep the
  two the same.

**Bowling plans**

- *Attack for wickets:* more wickets, slightly more boundaries, fewer dots.
- *Yorkers:* fewer boundaries, more dots and wickets, more wides.
- *Contain runs:* fewer boundaries, more dots, fewer wickets.
- *Big turn* (key `turn`, built 2026-12-22): a spinner's own plan, in the place of Yorkers and with the same effects, but
  strongest in the middle overs. So there are always three cards, and the second goes with the bowler (`ownPlan` in
  `lib/engine.dart`, `bowlCardsFor` in `lib/widgets.dart`). A picked Yorkers turns into Big turn when a spinner is chosen, and
  back. The server does the same to what it is sent, as older app versions send Yorkers for everyone.

**Spin and pace** (built 2026-12-22, picked over a *Good v* column and a list grouped by type)

- One rule: a spinner is good against a batter when the ball turns away from his bat. Off spin and left-arm wrist spin are
  good v left-handers, leg spin and slow left-arm v right-handers, and pace is the same for both (`turnsFrom` in
  `lib/models.dart`, `edge` in `lib/engine.dart`). It works by itself, with every plan and in every phase: dots × 1.28, fours
  and sixes × 0.83, wickets × 1.17 when he turns it away, and divided by those when he turns it in (`turnAway`, and
  `TURN_AWAY` in `functions/src/cc/world.ts`: keep the two the same, `test/spin_pace_test.dart` checks it). That is about 2 runs
  an over between away and in, twice the size measured in real T20s; at real size it hardly mattered.
- **What the screens say:** a small ball marks each bowler's type, a curl for spin and lines for pace (`ballKey`). The heading of
  the bowler's table has *Off spin · **good v both***, *good v T Head* or *easier for both*. In *Tap to bowl* the ball is lit,
  with *good v both*, only for a spinner who turns it away from both batters in: lighting it for one batter made players
  choose worse than the top of the list (measured). On phones under 380 wide the ball alone says it.
- **The order** of the bowlers counts the match-up (`edgeWorth`, 5.5% for each batter), so the top of the list is right to take.
  *Bowl now* and *Best now* are never on a spinner who turns it in to both.
- **Batting:** *Who bats next?* names a spinner who is bowling, *K Yadav wrist spin, easier for right-handers* (`PickSpin`),
  and the batters who suit have their hand in bold.
- **Team selection:** with only bowlers listed and the other side known, *Their batters* over *5 right, 3 left* takes the place
  of *Tap an icon for stats*. The record popup says *good v left-handers* after a spinner's style.

**Bowling limits:** a bowler can bowl at most a fifth of the overs (4 in a 20-over match, 1 in a 5-over
match) and never two overs in a row. The bowler list only offers bowlers who still leave a legal way to
finish the innings.

### Match phases

The powerplay is the first 30% of the overs (overs 1–6 of a T20). The death is the last 20% (overs 17–20).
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
| Big turn (spin only) | 0.6 | **1.1** | 0.4 |

*1.0 is the plan's full effect, and bold marks each plan's best phase. Balanced has no effect to scale, and
Shield tail and Go for it work the same in every phase. The values are `_batStr` and `_bowlStr` in `lib/engine.dart`.*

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
4. **Spin:** a spinner who turns the ball away from the batter bowls more dots and wickets and fewer boundaries, and the
   reverse when he turns it in.
5. **The ground:** a stadium whose average score is above the overall average gives more boundaries and
   fewer wickets. A low-scoring ground does the reverse.
6. **Free hit:** after a no-ball, the next ball can't take a wicket and boundaries are much more likely.

Wickets split roughly into 62% caught (caught and bowled included), 18% bowled, 11% lbw, 5% run out (not
credited to the bowler) and 4% stumped. A match ends in a win by runs, a win by wickets (with balls to
spare) or a tie. There is no Super Over.

## The System (AI opponent)

- **Team name** (built 2026-12-21, replacing ten made-up names): after a star in its XI, *Dhoni's XI*, *Team Dhoni* or
  *Dhoni Eleven*, or else after the era (*Class of 2010*, *The 2007 Originals*, *All Stars XI*, *World XI*; 5 or 6 for each
  era). The stars are only the user's 33, by these names (`starNames`, `STAR_NAMES`): Dhoni, Malinga, Bravo (DJ),
  Hussey (MEK), McCullum (BB), Miller (DA), Afridi (Shahid), Surya (SA Yadav), AB (de Villiers), Virat, Rohit, Buttler,
  Sammy, Morgan, Gayle, Warner, Dilshan, Watson, Narine, Pietersen, Hafeez, Babar, Maxwell, Guptill, Kane (Williamson),
  Phillips (GD), Shakib, Iyer (SS), Hardik, Malik (Shoaib), Hope (SD), Brook and Sanju. With two in the XI, the one with
  more T20Is in the era. 25 of them are in 2005–15, 25 in 2016–22 and 12 in 2023–26. Quick Play and My Club take the era a quarter of the time anyway, and a Captain's Draft
  always (it starts with no players). A Daily Challenge day's three names all differ. Code: `lib/team_names.dart` and the
  same rules in `functions/src/cc/tournamentRules.ts` (`systemTeamName`); keep the two the same. The server reads the
  matches from the era tables in `tournament_prices.json`.
- **XI:** 5 bowlers, 5 batters and one more batter or all-rounder, including a keeper and within the ₹100 Cr
  purse. Some randomness makes it change from match to match.
- **Bowling:** the eligible bowler with the best economy for the phase, counting whom a spinner turns the ball away from,
  with a little noise. Plans: Attack 70% of the time in the powerplay; in the middle overs Attack or, as often, Contain
  (Big turn from a spinner); at the death Yorkers 60% of the time (Contain from a spinner). It names the bowler as soon as the previous over ends, and the match screen shows him with his
  economy and strike rate for the phase. It picks the plan when the over starts.
- **Batting first:** Aggressive 40% of the time in the powerplay and 60% at the death, Rotate strike 30% of
  the time in the middle overs, Balanced otherwise.
- **Chasing:** Aggressive when it needs more than 11 an over, Rotate strike when it needs under 6.5, and
  Balanced in between.
- **Wickets down:** with 7 or more wickets down, it often holds back from Aggressive in either innings.
- **After a wicket:** with balls left in the over, it picks its plan again with the same logic: when batting,
  as it sends in the next batter; when bowling, once it has seen the player's new batter.
- **Toss:** it bats or bowls at random.
- **Autoplay** is available in matches against the System only. It plays the rest of the current innings
  with the System's logic for both sides, until the innings ends or the player taps *Stop autoplay*. The *Auto* button
  asks before it starts.

## My Club and the Transfer Market

Signing in with Google gives the player one club squad. It is used for online matches and for My Club vs
System, whatever era Quick Play is set to. The server owns the squad, the balance and the daily counts;
the app only displays them.

- **Starting squad:** 15 players dealt at random: 1 keeper, 7 batters, 6 bowlers and 1 all-rounder. One
  costs ₹9.5–11 Cr and the other fourteen ₹9 Cr or less (no all-rounder costs ₹9 Cr or less, so the dearer
  player is always the all-rounder), and every squad is worth ₹122–124 Cr (`ALLOT_TOTAL_L`, `ALLOT_SPREAD_L`
  in `functions/src/cc/clubRules.ts`), so all users start about equal. It can always field a legal XI.
- **Clearing squads:** each squad is saved with `SQUAD_REV`. Changing that value makes the server deal every
  user a new squad the next time they open the club, play online or play My Club; balances are kept. The
  tournament has the same switch, `TOUR_REV`, which remakes the day's challenges and restarts everyone's run.
- **Starting balance:** ₹0. Money comes from selling players and from online rewards.
- **Deleting the account:** Profile → Delete account removes the sign-in, profile, team name, club and
  tournament data (`deleteAccount` in `functions/src/cc/account.ts`), as Google Play requires.
- **Squad size:** 15 to 25 players.
- **Minimums:** 6 batters (all-rounders count), 6 bowling options and 2 keepers. A transfer may not take the
  squad below a minimum, or further below one it already misses. A starting squad has only 1 keeper, so that
  keeper can't be sold.
- **Buy** at the card price. **Sell** for the full card price, so selling loses nothing. **Exchange** an
  owned player for a market player of the same price or cheaper. No money changes hands, so swapping down
  gives up the difference.
- **Daily limits:** 5 buys, 5 sells and 5 exchanges, reset at midnight India time.
- **The page** (`lib/transfer_screen.dart`), in the calm look of team selection (design A, picked 2026-12-22 over one table
  and grouped lists); an exchange is called *Swap* there. On top, in plain text: the balance (*₹8.2 Cr to spend*), *17 of 25
  players* and their worth, then a thin bar each for batters, bowlers and keepers with the minimum (orange when short). Its
  tabs are *My squad* (*5 sells · 3 swaps left*, dearest first) and *Buy players* (*4 buys left today*, cheapest first, so
  the ones a new club can pay for lead), with a line under the open one. Each player has team selection's plain card
  (`_PlayerCard`), with SR and Avg/Eco once as headings over the list, and at its end the price over its buttons: the swap
  arrows and *Sell* outlined, *Buy* filled green. Each button takes taps over the whole height of the card (`_Deal`). A
  blocked one is plain grey words (*₹50 L short*, *Min 15*, *Keep 2*), never red, and a tap gives the reason in full; a tap
  anywhere else on the card opens the player's record. The filters are the icons of Quick Play's player selection; under
  them are the search (*21 of 104 players* while a filter is on) and the *Price* sort. Swap opens a sheet of the players who
  fit, in the same cards (`_SwapSheet`).
- **The market:** the 119 players of the 2023–26 era, on their 2023–26 stats (online play and My Club use
  the same data), at the tournament prices: ₹5.5–20 Cr (median ₹10 Cr), 11 at ₹15 Cr or more, 28 at
  ₹12–14.5 Cr and 80 under ₹12 Cr.
- **Rewards:** a 20-over online match pays ₹1 Cr for a win and ₹30 L for a loss or a tie. If a player loses
  connection mid-match, the opponent is paid for a win and the player who dropped gets nothing. 5-over
  matches, matches with a friend, abandoned matches and matches against the System pay nothing.

A new club starts at the 15-player minimum with ₹0, so it can neither sell nor buy at first. Its first moves
are exchanges and online matches: six online wins (₹6 Cr) buy the cheapest player on the market (₹5.5 Cr).

## Online play

- **Explaining the rules** (2026-12-22): as in Daily Challenge, a short *How it works* sheet opens on the first visit to Play
  Online, signed in or not, and ⓘ in the bar reopens it (`OnlineRulesSheet` in `lib/screens/online_lobby_screen.dart`): what a
  20-over match pays, then seven rows, the money first: only random 20-over matches pay, spend it on the squad, no reward v a friend or the System. These sheets are built from `RuleLine` and `RuleRow` (`lib/setup_widgets.dart`) and open once with
  `AppSettings.firstTime`.
- **Matchmaking:** *Find opponent* pairs the player with someone waiting for the same match length.
  If no one is waiting, the player joins the queue until someone arrives or the player cancels.
- **Play with a friend:** *Play with a friend* opens a sheet with *Create a room* and *Join with a code*.
  Creating a room (`ccCreate`) uses the page's overs and stadium and shows a 5-character code (no
  look-alike characters) with Copy and Share. The friend types it in (`ccJoin`), and both go to picking
  their XI as in a random match. The room closes after 10 minutes if no one joins (`roomExpiresMs`, swept by
  `sweepEndedMatches`), or when the host taps Close room. Friend matches (`friend: true`) count toward the
  daily limit and pay no club rewards, so two accounts can't farm money.
- **The ground first** (C, picked and built 2026-12-23 over a strip only and a full page; `lib/ground_sheet.dart`): once there is an
  opponent, a sheet slides up over team selection, once a match: the stadium and overs from the server's match (they may be the
  other player's choice), *Batting pitch*, *18% more fours and sixes, 6% fewer wickets* and the average scores of both innings.
  The 60 seconds for the XI run on and show in it. After *Pick your XI* a strip in the header keeps the ground in view, and a tap
  reopens the sheet. The percentages are the engine's `groundFactor`; never say more of a pitch (turn, grass), as spin and pace
  play the same on every ground.
- **Inviting friends** (built 2026-12-25; `lib/invite.dart`): *Invite friends* in the ☰ menu and under the ways to play in Play
  Online opens the phone's share sheet with a message and `installLink`. The room code's Share and the result card's message
  carry the same link. It opens `hosting/public/play.html` (`/play`), whose button goes to the tester opt-in until
  `RELEASED` there is true, then to the store page. No reward for inviting, as spare accounts could farm it.
- **Team name:** each player saves a team name that no one else can use. Opponents see it.
- **The server runs the match.** Phones never write match data. Each over, the bowling side sends its bowler
  and plan first. The batting side, which now sees the bowler, sends its plan last, and the server plays the
  over with secure randomness. After a wicket with balls left in the over, the batting side sends the next
  batter (and its plan for the rest of the over), then the bowling side, which now sees him, sends its plan,
  and the over carries on. Both phones replay the balls with the same animations. A plan stays on the server
  until both sides have chosen; `game.chunk` then carries both plans with the balls they were played with, so each
  side sees the other's from the first ball.
- **Decision clock:** 60 seconds to pick the XI, 30 seconds for each choice in the match (the openers, the
  bowler, the batting plan, the next batter and the plan after a new batter) and 5 seconds for the toss
  winner's bat-or-bowl call. Only the side whose turn it is has a clock; the batting side's starts once it
  sees the bowler. When time runs out, a choice is made automatically: the XI is filled from the squad, a
  late toss winner bats, the top two in the batting order open, the first eligible bowler bowls with Attack,
  batting is Balanced, the next in the order comes in, and after a new batter the bowling plan stays as it
  was.
  Online the team sheets close by themselves after 15 seconds (`sheetSecs`, `SHEET_MS` on the server), and the openers'
  30 seconds start once the player closes them, or they close.
  The clock goes as soon as the player chooses, before the server answers (`_answer` in `lib/controller.dart`); if
  the call fails, the choice comes back with the time it had left. Every check-in sends the match document again,
  so one that still shows the answered choice is ignored (`_sentKey`).
- **Connection:** phones check in about every 15 seconds. A player who can't be reached for a minute
  forfeits.
- **Daily limit:** 20 online matches a day per player. A match counts as soon as two players are paired,
  so leaving and searching again doesn't avoid the limit.
- Autoplay is not available online.
- **Clean-up:** a match record (`ccMatches/{id}`) is deleted once both players have left it, or straight
  away when no opponent ever joined. A record a player never left is deleted an hour after the match ended,
  the next time anyone looks for a match (`sweepEndedMatches`). Rewards, points and daily counts live on
  the players' own docs, so nothing is lost.
  A search left behind when the app was closed goes after 5 minutes (`QUEUE_KEEP_MS`). Only a match still waiting has
  `queuedAtMs`, and a player has one search at a time.
- **Call limits:** one player may make 60 calls at once to a function, then 30 a minute (`functions/src/cc/caller.ts`), and
  each function has at most 10 instances, so a script can't run up the bill. Give every new callable `OPTS` and `uidOf`
  from there; `functions/test/callLimitTest.js` checks the cap.
- **App Check** (`lib/app_check.dart`): proves that calls come from the real app. The server demands it only once
  `ENFORCE_APP_CHECK` in `caller.ts` is true, which it isn't yet: players need an app version that has it first. Steps:
  `PLAY_STORE_GUIDE.md`.

## Presentation

- **Colours and font** (`lib/theme.dart`): made for long play. The dark theme is a deep green, the light theme
  *Fresh Outfield*, a near-white page with a touch of green and white cards (whiter since 2026-12-22, to match the home
  page: `groundTop` and `bg` are the first and last colours of `HomeLook.page`, so change them together); both are a plain
  page with no stripes (only the share card has striped grass). Strong colour is for what matters: lime for "now", and solid balls for a four (blue), a six (gold) and a wicket
  (red). On the match screen your side has a colour: green when you bat, teal when you bowl (`batSolid`,
  `bowlSolid`, the tints `batFill`, `bowlFill` and so on), so red is left for wickets. Keep text on them at 4.5:1 contrast
  or more. Ordinary text is neutral, not green (A, picked 2026-12-22 over warm cream and a green with more contrast), so that
  the lime and your side's colour stand out: near white over grey in the dark theme, ink over grey in the light one (`text`
  and `muted`; `HomeLook.soft` is the same grey, so change them together). Don't fade `muted` further for words, as it falls
  under 4.5:1. The font is Inter in both themes, also for the large
  figures (picked 2026-12-18 over Roboto and Roboto Condensed). It is inside the app (`assets/fonts`, SIL Open Font
  Licence in `OFL.txt`, shown on the app's licence page), so iPhones show it too, in five weights: w400 to w800 (w900
  shows as w800). Text painted by hand, button text styles and the splash must name the font (`textFont`, `figureFont`,
  both Inter).
- **Text sizes** (picked 2026-12-18, as capitals read too large on phones): all text is 8% under the phone's own setting
  (`appTextScale` and `appTextSize`, the app's `MaterialApp.builder`), figures (`tvFigure`) come out at 90% and names,
  plans and buttons (`tvTitle`) at 80% of the size asked for. Tests pump `MaterialApp` without the builder, so their other text is
  the larger 100%.
  The match screen's live figures (the score, *Need 68*, the batters' runs and the bowler's figures) use `tvScore`:
  Bold (w700) and 10% under `tvFigure`, as ExtraBold read too thick there (picked 2026-12-18).
- The match screen, player selection, the Daily Challenge, the Transfer Market and the record popup share one look, after TV score cards: bold names, large
  figures in solid or tinted blocks, and wide buttons with their icon on a tile. Its parts are in `lib/tv_style.dart`
  (`tvTitle`, `tvFigure`, `tvMoney`, `TvButton` and so on).
- The home page is *The ground* (picked 2026-12-22 over a field plan with tinted cards and a white ball with full-colour cards;
  `lib/home_ground.dart`, colours in `HomeLook`): a plain page, near white in the light theme (Radix Colors' Grass, steps 1 to 6)
  and deep green in the dark one, and only in the room under the cards a lawn with faint mown bands, the rope, the 30-yard
  ring and the pitch (`LawnPainter`). Never draw behind the cards or the title. Its three cards (`_HomePlate` in
  `lib/lobby_screen.dart`) are white, or the dark theme's panel, and their only colour is the icon on its soft tile: green Quick
  Play, old gold Daily Challenge and teal Play Online (solid on their own pages, `PageSide` in `lib/setup_widgets.dart`). The
  old gold (`goldSolid`, with dark ink) is softer than a six's gold (`sixBg`). The title is over its line, and at the end is one
  live figure in plain text: the ₹100 Cr purse, the challenges won today (*1/3*) and the club purse (*Sign in* when signed out).
- Choosing a match (shared parts in `lib/setup_widgets.dart`), in the calm look of team selection (picked 2026-12-21): plain
  cards with thin lines, no tiles or tinted blocks. Quick Play opens as a sheet over the home page (`showQuickPlay` in
  `lib/screens/vs_system_screen.dart`): one card of tabs for the teams (*Captain's Draft* over *Pick in turns, no purse*,
  *Purse* over *₹100 Cr to spend*), the era and the overs, the picked one with a line of the page's colour under it
  (`SetupTabs`); then the stadiums as a table, a row each with its flag, what it suits, its average first-innings score
  and a round mark on the one picked (`StadiumList`); then *Start the draft* or *Pick your XI*. On the first visit a short
  *How it works* sheet opens over it (2026-12-22; ⓘ reopens it): Draft and Purse side by side, then four rows (`QuickRulesSheet`). Play Online
  (`lib/screens/online_lobby_screen.dart`) has the club in plain text under its bar (team name, which a tap changes,
  players and purse, then a *Transfer Market* row), the overs (the picked one outlined) and stadium on one line, whose
  stadium opens the same table, and a plain plate for each way to play, its icon without a tile: *Find opponent*, outlined
  in teal with what a win pays, *Play with a friend* and *My Club v System*.
- **Loading** (B, picked and built 2026-12-25 over last-known values kept on the phone and a spinning ball; `lib/loading_bars.dart`):
  on the home page, Play Online and Daily Challenge, soft grey bars (`LoadingBar`) stand where the server's words and figures
  will be, at their size, so nothing moves when they arrive. They breathe slowly, or stay still with animations reduced. After 5
  seconds *Slow connection, still trying…* shows (`SlowLoad`), in the card's line or the page's bar. A home card that failed
  says *Couldn’t load · tap to retry*, and that tap asks again instead of opening the page; Play Online has *Try again* beside the
  error. A tap on *Find opponent* or *Play with a friend* before the team name has come is remembered (*Getting ready…*) and
  goes on by itself (`_whenReady`).
- The home page has no tagline under the title (taken out 2026-12-21). The lawn below its cards is empty unless
  Settings → *Home animations* is on (`homeAnimations` in `lib/settings.dart`, off by default since 2026-12-21). Off, a
  double tap on the grass brings out the batter for that visit, an easter egg (`_egg` in `lib/lobby_screen.dart`). On,
  it has one of two scenes, taking turns one launch each, the captain first (`homeCaptain` and `countLaunch`). Both are drawn in code from one shaded figure rig
  (`lib/home_rig.dart`), tick only while something moves, and with animations reduced show the result of a tap at once.
  - **The captain** (`lib/home_captain.dart`): your captain, seen from behind at mid-off, with his field round the
    ground. Tapping the grass makes him point there, the nearest fielder runs to the spot and it is named (`spotName`,
    for a right-hander); then a ball is bowled. The first is always caught; after that a ball is caught, stopped, or
    goes for four through the widest gap. Tapping the captain makes him clap. The lawn under him follows his
    rope (`captainRope`) and leaves out its own ring and pitch.
  - **The batter** (`lib/home_batter.dart`): in a T20 stance, bat up. Tapping the grass plays the shot that sends the
    ball that way: straight, cover and on drives, flick, leg glance, cut, late cut and pull (`shotForAngle`). Each ball
    goes for six, four, two, one, a dot or bowled (the first is a six) and fills a strip of six balls, with the over's
    runs and the best over. His shirt number is random each launch. The blade is painted in three pieces at their own
    depths, so on leg-side shots it goes behind his body.
- **The tutorial** (*Captain's class*, `lib/screens/tutorial_screen.dart`; design A, picked 2026-12-22 over cards to swipe and tips
  in the first match): seven lessons, ten choices. Five lessons are on players (the middle overs have a choice with bat and
  one with ball), each showing three 2023–26 players with their figures in a phase, SR and Avg or Eco and SR, and asks for one; then the right one is
  outlined, with why and a rule to remember. Lessons 1 and 2 use the same three batters, so the best choice changes with
  the phase. The answer must be the best of the three by `batRating` or `bowlRating`, and the figures in the words are read
  from the data (`test/tutorial_test.dart` checks both, so run it when the data changes). Lessons 6 and 7 (2026-12-22) are on
  Defensive and Shield tail, each with a choice where the plan is right and one where it isn't: a match situation and three
  plans, and once one is picked the runs still to come and how often the side is all out with each, from simulated innings
  (`plans`; the test simulates them again, so change them if the engine changes). Measured: Shield tail is best only in the
  last 4 overs, Rotate strike before that; Defensive loses the fewest wickets, but Rotate strike is nearly as safe. The last page has the plan as a
  table and *Play a match*, which opens Quick Play. It opens by itself on the first launch only (`takeTutorial` in
  `lib/settings.dart`), has *Skip*, and stays in the ☰ menu.
- On opening, the splash (`lib/splash_intro.dart`) shows the logo (a green C holding the stumps, on gold),
  *Captain's Call* in the home page title's style (light, then bold gold) and *Read the game. Make the call.* together on deep green, with no animation. It is the
  app's first frame and stays while the game data loads, for at least 1.1 seconds. The system launch screen
  before it shows a picture of the same logo and words at the same size, so the screen is never blank green and the
  logo never shows alone. Android 12+ shows only a 192 dp circle there, so everything must fit it (`SplashLockup`).
  After changing the splash, draw the pictures again:
  `flutter test test/splash_intro_test.dart --dart-define=SPLASH_IMAGES=true`. `tool/make_icons.py` draws the app icons. The home page shows the title as
  *Captain's* in light type and *Call* in bold gold (green in the light theme), over *T20 Strategy*, all in normal case
  and with no logo (`_BrandHeader` in `lib/lobby_screen.dart`, picked 2026-12-18).
- A coin-flip animation for the toss, shown whoever wins.
- During a match a strip at the top in your side's solid colour says *YOU'RE BATTING* (bat) or *YOU'RE BOWLING* (ball) in Bold,
  with the *Scorecard* button and the match menu, and stays put while the match scrolls (`_RoleBanner` in
  `lib/game_screen.dart`). The heading of the over has the same colour. The row with both team names shows
  only after the result.
- The match screen fits without scrolling on phones from 360 × 740 up, also with a three-button bar at the bottom.
  Keep it that way: `test/play_screen_test.dart` checks it. `PlaySize` picks one of four sizes of text and rows from the
  phone's height. The plan cards are one row when batting too: five narrow cards, the last
  being Shield tail or *Go for it*, in amber (built 2026-12-22, replacing two by two).
- What the match screen shows while an innings is on is in `lib/play_widgets.dart`:
  - **Score card** (`ScoreCard`, picked 2026-12-18 as the one before was too crowded): plain text with no blocks, so the
    score is the one big figure. On the left the score with *12.0 overs* under it; on the right a small *RR 8.67* over
    *48 balls left* or, in a chase, *Need 68 off 48* over a small *RRR 8.50*. Below is the phase track (`_PhaseTrack`): a
    smooth bar for each phase, as wide as its overs, with its score in plain text under it (*PP 53/1*, *Middle 51/2*).
    Finished phases have your side's colour; the current one is lime and fills ball by ball. The target, the partnership
    and a chase's run rate are on the scorecard page. It shows no par or projected score.
  - **Players card** (`PlayersCard`): the two batters in a table, as on a TV score card (picked 2026-12-18 over name
    plates): *V Kohli* (`tvShortName`; full names if the two would read the same), runs, balls, 4s and 6s in one colour,
    without SR or Avg. A small lime bat after the name, which is SemiBold, marks who is on strike. Neither row moves when the
    strike changes (`atCrease`). While an over runs, the bat stays with the batter who faced the newest ball and moves as
    the next one comes (`strikerShown`), so a single never looks like the other batter's. The bowler has a table like it: his overs, runs and wickets (*3*, *12*, *3*), lined up
    under the batters' R, B and 4s, and a small ball after his name, without Eco or SR. A tap on a row opens the player's record, the only place here with the T20I
    figures of those three. When bowling, a row under him says *1 over left* and has *Change bowler*.
  - **The over hub** (2b, picked 2026-12-22 over the batters' table above two tinted plans; before that B2): while an over is
    bowled (`g.midOver`, not in autoplay) one card with nothing to scroll has, in this order, so that the batters are right
    over the balls: the score card without the phase track (`open`), with *5 runs this over* under the rate; both plans in
    one plain line with no colour or icons, *You Balanced* on the left and *They Attack* on the right (`OverPlans`); the
    two batters side by side (`_pair`), the name over runs and balls (*47 (31)*), without headings, 4s, 6s, labels, tints or
    lime; the balls close under them, with the height to spare at the foot; and the bowler's table. The batter who faced the
    newest ball has a small bat in the colour of the text after his name, and the other is greyed out; both have one size
    and never change sides. The right one is aligned to the right edge, with the bat before the name (picked 2026-12-22).
    Their text is small (runs 25 to 29.5), and the big ball or bar is 62 to 76 high, so that both stay calm (picked 2026-12-22).
    There is no *Over 13* band, as the overs are by the score. A free hit turns the ring of the
    ball to come purple, *FREE HIT* (`_freeHit`). *Skip* is under the card, or online the card takes its place, and who
    you are waiting for after a wicket shows in the row of the plans. The score's figures stay where they are when an over
    starts. Rows, text and the big ball grow with the phone's height (`hubGrow`, 0 on a 360 × 740 phone with three buttons,
    1 at about 412 × 915).
  - **Panel** (`PlayPanel`): between overs, one height in every view, so the cards above never move. At its top is the **over strip**
    (`_OverStrip`), the only place that shows a ball: never add a second one, as it splits the player's focus. Between
    overs it has the last over's balls on one row, under its runs and the plan the other side used (*Last over 14
    RUNS*, *They bowled ATTACK*), in a band of your side's colour. While an over runs, both plans show under the score from the first ball (the other side's is `oppPlan` in `lib/controller.dart`), as both have chosen by then, and the newest ball is the big one in the row. A four, a six
    or a wicket opens into a wide bar with its word in it, *FOUR* on blue, *SIX* on gold or *OUT* on red, glowing softly in its
    colour, and closes to a small 4, 6 or W when the next ball comes (C, picked 2026-12-22; `_bigWord`, `BallDot.word`). Say a
    result once: never repeat it in words under the ball, so a dot or a single has none. The row never moves; what comes under it is
    only what the ball itself doesn't say (A2, picked 2026-12-22; `_what`, `_words`, `_player`): the event first, then the player in
    large type, then a line. A four or a six has its batter and his score, *V Kohli 48 (30)*; a fifty *FIFTY UP*, the batter, his
    fours and sixes; three dots or a tight over its headline in teal and the bowler; a wicket the batter who is out, how the
    bowler got him in red (*Bumrah gets his man*) and *c Root b Bumrah* (`shortHow`). Never show a bowler's figures here, as they are
    in his table just below. The dashed rings of the balls to come show their number. With wides or
    no-balls the balls shrink just enough to stay on the row.
  - Below the strip: before an over, the plan cards with *Bat over 13* or *Bowl over 13* and a small *Auto* button (not online); while
    it runs, *Skip to the end of the over* (not online); online, who you are waiting for; in autoplay, *Stop autoplay* (the big ball
    shows only for a wicket). The online clock runs in the heading over the plans, with a thin bar under it, and covers
    nothing. A tap just after the view changes is ignored, so that a double tap can't press the next button.
  - **Bowling table** (`BowlingTable`): between overs, in the room left under the players, the bowlers of the side in the field, named as
    in the tables above (*J Bumrah*): today's figures as on a scorecard, overs-runs-wickets (*3-22-1*, *1.3-9-0* mid-over, `bowlFigures`), or for one yet to bowl
    the phase to come that suits him best (`bestPhase`): *Bowl now* (*Best now* for theirs) in your side's colour, or
    *Mid* or *Death* in grey (picked 2026-12-18). Then the economy in this phase and those to come, all in
    the same plain text: never highlight one (asked for 2026-12-18). When you bat it lists up to 6, *Their bowlers*, on phones
    about 880 high or more. Where they don't all fit it is *Next best*: as many as fit, 2 at least (3 on a 360 × 800 phone),
    without the bowler in the table above. They are ranked by their record in the phases to come, plus a little for each
    over left (`nextBest`). With no room for 2 there is none. The largest text
    size (`PlaySize.tall`) starts at 936, where the whole table still fits. Never list earlier overs ball by ball here.
  - When you bowl, that table is also where you choose the bowler (*Tap to bowl*, picked 2026-12-18; `toPick`): a tap brings
    him up to the bowler's table and the one he replaces goes back in the list. First those who can bowl the over, best first
    for the phase, then, greyed out with the reason, the one who has *just bowled* (always listed) and the others who can't.
    The rows are 30 to 36 high; press and hold opens the record. It is locked while the over runs (*Your bowlers*). *Change
    bowler* still opens the popup with everyone who can bowl, on every phone; on 360 × 740 it is the only way.
- *Skip to the end of the over* (`skipOver` in `lib/controller.dart`) shows the rest of the over at once, without
  banners or sounds. A wicket that needs the player's choice still stops it. There is none online, where both
  players watch the over ball by ball (taken out 2026-12-22).
- Play is white in both themes; in the light theme it has an outline and an arrow tile in your side's colour. The plan you
  picked has that colour only behind its icon, and a thin line of it round the card.
- Names, plans and buttons are in normal case (*Sharma*, *Rotate strike*, *Bat over 13*; picked 2026-12-18, `tvLabel`
  and `tvName`). Plans, buttons and titles are SemiBold (`tvTitle`); player names on plates, in the bowling table and the
  XI slots are Regular (`tvPlayerName`); large figures stay ExtraBold (`tvFigure`). Only short banners and labels stay in capitals: *YOU'RE BATTING*, *BEST NOW*, the big *FOUR*, *SIX* and
  *OUT*, and small section labels (`SmallLabel`). In tests, find
  texts with `said()` and `plate()` from `test/match_finders.dart`.
- The plan cards (in the panel, and on one row in the popups after a wicket, `StrategyCards`) say in a few words what each plan does, and
  tag the one that works best above full strength in this phase BEST NOW, one card at most (`bestOf` in `lib/widgets.dart`, from
  `planStrength`). In the powerplay no batting plan is above full strength, so none is tagged, nor any of a spinner's at the
  death.
- The bowler, openers, next batter and *New batter in* popups are one table each (picked 2026-12-18 over a card for each
  player; `lib/pick_table.dart`): a title bar in your side's colour (*Who bowls over 5?*, *Who bats next?*, *Who opens?*), the
  match in a line, then a 46-high row for each player: the short name over the bowling style or batting hand, and a column for
  the current phase and each one still to come, economy over strike rate or strike rate over average. What the figures are
  and the phases are said once, in the heading, with the current phase in lime; the figures stay plain. At the death an *All*
  column has the whole record. A bowler who has bowled shows his figures (*2-21-1*) in place of his style; the one picked has a
  tinted row. The openers say *On strike*, with the small lime bat, and *Other end*. No avatars here. A tap chooses, press and
  hold opens the record. The three era files have styles; the online set looks them up in the 2023–26 one by name, and a player with none
  shows his role.
- The lists are sorted best first for the current phase (`bowlRating` and `batRating` in `lib/engine.dart`; bowlers also by
  whom they bowl to, see Spin and pace):
  economy and strike rate for bowlers, strike rate and average for batters, each against the pool's and
  counted equally, on the engine's adjusted numbers so thin records don't jump up. The bowler from
  that end, who bowled the over before last, is preselected while he may bowl (over 1's for over 3), and otherwise the top
  one (`_refreshBowler` in `lib/controller.dart`). The openers list keeps the top two of the batting order first, since they are preselected. The
  next batter in the batting order, who comes in if the clock runs out online, says *Next in order*.
- The bowler, next batter and *New batter in* popups start with the score, the overs and the phase or, in a chase, the runs
  needed (`PickScore`). After a wicket, a row with a small red ball says who is out, how and for how many, over the batter at the
  other end (`PickWicket`). On a short phone or with large text the top of the next batter popup scrolls with the list.
- A four, a six, a wicket and a no-ball have no banner: the over strip in the panel shows them. Only news that the online
  clock ran out gets one (`ClockNews`), over the foot of the cards. A wicket has no full-screen effect either (the flying
  stumps and the shake went 2026-12-18); the next ball or the popup waits 1.5 seconds (`wicketMs`). The phone vibrates lightly. Every effect ends before the next ball (`_flashFor` and `pauseAfter` in
  `lib/controller.dart`).
- Milestones have no popup (picked 2026-12-18): they show in the panel, under the ball. Under the *FOUR* bar, at the same
  moment, comes *FIFTY UP*, *CENTURY* or *150 UP* (or the commentary's livelier words, or his own line) in lime, then the batter with his score and his fours and sixes, or *50 PARTNERSHIP* (100, 150
  and so on) with what each batter made of it, *V Kohli 29 (17)*, over the stand's runs, balls and extras. The over waits
  1.2 seconds for it (`newsMs`, `BallNews` in `lib/commentary.dart`, `standShares` in `lib/match_model.dart`). If one ball
  brings both, the batter's shows. None in autoplay or after Skip.
- A batter's milestone has a small batter under its words (picked and built 2026-12-23; `lib/cheer.dart`). For a 50 or a 150 he
  stands tall, his legs together and straight (asked for 2026-12-23, over a wide stance with bent knees; `_Pose.close`), and
  raises his bat, in 1.8 seconds (`Cheer.fifty`), no longer than the news shows at normal speed. For a 100 or a 200 he
  runs in pulling his helmet off, leaps with helmet and bat up, lands and salutes you, in 3.2 seconds (`Cheer.hundred`), and the over
  waits for it. The bat keeps one size from every side. He is as large as the room under the words allows. For both sides and
  online, but not for a partnership, in autoplay, after Skip or with animations reduced; a tap ends it (`endCheer`). The server
  adds `HUNDRED_MS` to the time of the next choice for each 100 in the balls just played: change it with `Cheer.hundred`.
- More scenes for big moments (picked and built 2026-12-23), one a ball at most, chosen by `_cheerFor` in `lib/controller.dart`
  with the times in `enum Cheer`, drawn in `lib/cheer_team.dart`. After a wicket the first of these that fits plays, and the game waits for it:
  - a hat-trick or more: three balls drop into a top hat and a rabbit comes out (3 seconds);
  - out from 90 to 99 (or 190 to 199): a balloon marked 100 comes up at the end of the line, his score jumps for it, and it floats away (2.6);
  - out for 0: the duck, below;
  - a run out (A, picked and built 2026-12-24 over a keeper taking the bails and a slow-motion close-up; `lib/cheer_field.dart`): the
    batter dives for the crease, a direct hit takes the stumps, lit red, with his bat just short, and he thumps the ground (2.8);
  - a bowler's third wicket (C, the same day, over an aeroplane run, a leap and juggling three balls): he slides on his knees
    with his arms wide and the grass flies (2.6). Only the third, not the fourth or fifth.

  A run out is never a bowler's wicket. A collapse has only its words: its falling dominoes were taken out on 2026-12-23, as was
  the team huddle that the third wicket had first. The wicket that has a side all out has no scene at
  all, not even the duck (asked for 2026-12-24; `_mayPlay` in `lib/controller.dart`), and the innings break or the result
  comes after the usual 1.5 seconds. A *MAIDEN OVER* moves the six balls of the strip into an M, joined by a
  line, and back (1.9; a W with a wicket in the over, as scorers draw it): the real balls move, so none shows twice. The rules are
  those of the milestone batter. No scene after a wicket may be longer than `duckMs`, for which the server allows.
- *Match animations* in Settings (on by default; `matchAnimations`, `AppSettings.matchScenes`) turns off all these scenes: the duck, the milestone
  batter and the others above. The words under the ball stay.
- Commentary (built 2026-12-21) shows the same way, and the over waits 1.5 seconds for it (`commentMs`). Code:
  `ballNews` in `lib/commentary.dart`. It speaks as TV commentary (picked 2026-12-21), in words after Cricinfo's live pages
  (picked 2026-12-23): a name and a short verb, bare numbers for a chase, *required rate* and wickets *in hand*. Never say
  what the game doesn't know (a yorker, an edge), nor *they* for the batting side, as *They* is the other side on this
  screen. The user's own phrases stay: *no way home* (not *no way back*), *halfway mark*, *quickfire 30*, *big over*, *gets
  his man*, *gets his revenge*. Most moments have four wordings, and one is picked by the ball (`linePick`, so it stays put
  while shown; tests set it to the first). `test/commentary_test.dart` has every one, so change it with them. A headline
  keeps to 16 characters where it can (`_head`), as longer ones shrink too much on a 360-wide phone; it shrinks alone, not
  the lines under it. A target is never shown when even a six off every ball left can't tie it (`_inReach`). One per
  ball, in this order (the first wording, then the others):
  - a batter's 50, 100 or 150: *FIFTY UP* (*RAISES THE BAT*, *HALF-CENTURY*, *BRINGS UP FIFTY*), *CENTURY* (*HUNDRED UP*,
    *GETS HIS HUNDRED*, *WHAT AN INNINGS*), *150 UP* (*150 AND COUNTING*, *REACHES 150*, *DADDY HUNDRED*);
  - in a chase: *SCORES LEVEL* (*THEY'RE LEVEL*, *ONE HIT AWAY*, *ALMOST THERE*) on the ball that levels them; *89 FROM 60*
    (*89 OFF 60*, *NEED 89 OFF 60*, *89 NEEDED OFF 60*) with 60, 30 and 12 balls left (*Required rate 8.90*; at 60, the
    score at halfway); *FINAL OVER* (*LAST OVER*, *SIX BALLS LEFT* and, with 6 or more to get, *DOWN TO THE WIRE*) only
    with under 20 to get, and then after each of its balls *9 OFF 4* (*9 NEEDED FROM 4*, *NEED 9 OFF 4* and, after a dot,
    *STILL 9 TO GET*; *9 to win, 8 to tie*); *LAST BALL* (*ONE BALL TO GO*, *DOWN TO ONE BALL*, *LAST-BALL FINISH*) only
    with 7 or fewer to get (*Six to tie*);
  - three or more boundaries in a row off the balls a batter faces: *KOHLI TEES OFF* (*ON FIRE*, *LETS RIP*, *CASHES IN*,
    without the name when it makes the line too long), then the batter; six sixes are *SIX SIXES* (*SIX OF THE BEST*, *SIX
    FROM SIX*, *ONE FOR HISTORY*). Wides between don't break the run, and it carries over the end of an over;
  - past 30 in under 15 balls: *QUICKFIRE 30* (*BLISTERING 30*, *RACES TO 30*, *OFF TO A FLYER*);
  - a good spell, at the end of a bowler's last allowed over, with 3 or more wickets of batters, all-rounders or keepers
    (`isTail`; run outs aren't his) and an economy under the innings' run rate: *SUPERB SPELL* (*WHAT A SPELL*, *TAKE A
    BOW*, *MASTERCLASS*) and his name;
  - 15 or more off an over, on its last ball: *BIG OVER* (*EXPENSIVE OVER*, *UNDER THE PUMP*, *OVER TO FORGET*), *2 sixes,
    1 four*, *18 off Bumrah's over* (not its balls, which are in the strip above);
  - two boundaries in a row: *BACK-TO-BACK* (*MORE OF THE SAME*, *TWO IN A ROW*, *AND ANOTHER*);
  - a 50 stand: *50 PARTNERSHIP* (*FIFTY STAND*, *50-RUN STAND*, *STAND WORTH 50*);
  - halfway through the overs: *HALFWAY MARK* (*HALFWAY*, *HALFWAY STAGE*, *HALFWAY THROUGH*), *82/2 after 10 overs*,
    *Run rate 8.20, heading for 164*, or in a chase what is needed (a 20-over chase has *89 FROM 60* there instead);
  - in a chase with 12 balls or more left, the required rate going past 10, 12 or 15: *RATE UP TO 12* (*RATE CLIMBING*,
    *12 AN OVER NOW*, *PRESSURE BUILDS*), *Need 70 off 35*; past 18 *NO WAY HOME* (*TOO MANY TO GET*, *ALL BUT OVER*, *NEED
    A MIRACLE*), *Required rate 18.20, seems no way home now*; each once an innings;
  - an over under 5 on its last ball, unless that is a boundary: *TIGHT OVER* (*HARD TO GET AWAY*, *KEEPS IT TIGHT*, *TIDY
    OVER*, *MISERLY OVER*, *KEEPS THEM QUIET*: six, as it comes up about 8 times a match), the bowler, *3 runs off the over*;
    with no runs *MAIDEN OVER* (*THAT'S A MAIDEN*, *A RARE MAIDEN*, *BOWLS A MAIDEN*), or always *WICKET MAIDEN* if he took
    a wicket in it. Each says *maiden*, as the balls form its M;
  - the third dot in a row in an over: *3 DOTS IN A ROW* (*TURNS THE SCREW*, *TIES THEM DOWN*, *DOTS PILING UP*) and the bowler.
    A wide, a no-ball or a wicket breaks the run.
  After a wicket the batter who is out comes first, then how the bowler got him (`_wicketNews`, picked 2026-12-22), by surname, the
  first of these that fits:
  - a hat-trick: *HAT-TRICK* (from four, *4 WICKETS IN 4*) in red over the batter, with no comment. His own wickets on his own
    legal balls in a row, across his overs; run outs don't count. One short of it: *Bumrah on a hat-trick* (*Two in two
    for…*, *…one away from a hat-trick*, *Back-to-back wickets for…*);
  - the batter hit the ball before for four or six: *Bumrah hits straight back* (*…has the last word*, *Perfect response
    from…*, *Hit for six, … strikes back*);
  - he hit this bowler for 2 or more boundaries this innings: *Bumrah gets his revenge* (*…has the last laugh*, *…wins the
    battle*, *…gets him in the end*);
  - he made 50 or more: *Bumrah gets the big one* (*Huge wicket for…*, *…ends a fine knock*, *…removes the set batter*);
  - a duck: *Bumrah sends him back for a duck* (*…strikes before he settles*, *Never got off the mark*, *Didn't trouble the
    scorers*);
  - 3 or more wickets each within 20 runs of the one before: *Collapse: 3 wickets for 15 runs* (*That's 3 gone for 15*,
    *Wickets tumbling: 3 for 15*, *Like a pack of cards: 3 for 15*);
  - his last 2 balls or more in the over were dots: *Bumrah's pressure pays off* (*…squeezes him out*, *Dot, dot, gone*,
    *The dots bring a wicket*);
  - the bowler's third wicket or more: *Bumrah strikes again* (*Another one for…*, *…has three*, *…is on a roll*), and his
    fifth always *Bumrah has a five-for*;
  - any other: *Bumrah gets his man* (*…strikes*, *…gets rid of him*, *…sends him packing*).
  A batter, all-rounder or keeper out for 0 has a duck (C, picked and built 2026-12-23; `lib/duck.dart`): under the *OUT* bar the 0 of his score swells
  into an egg, rocks and cracks, and a duck in a green helmet hops out, lands under the words and walks off in tears, dragging
  its bat; then the 0 is back. A bowler (`isTail`) out for 0 has the plain walk instead (A, built 2026-12-23): no egg, the duck
  only crosses the card under the words, in 2.6 seconds (`duckWalkMs`, `duckHatches`). For the egg the game waits 3.3 seconds for it (`duckMs`, in place of `wicketMs`), and a tap on that part of
  the card ends it (`endDuck`). Both are for any wicket on 0, also a run out, for both sides and online, but not for the last man of a side all out, in autoplay,
  after Skip or with animations reduced. The server adds `WICKET_SCENE_MS` to the time of
  the next choice after any wicket, which is `duckMs` less `wicketMs`, the longest scene there: change them together.
  A run out isn't the bowler's: the collapse, or *A mix-up costs them* (*Sharp work in the field*, *Short of his crease*, *One
  run too many*).
- **Players' own lines** (picked and built 2026-12-23; `lib/player_lines.dart`): 106 players have a comment of their own, mostly
  the nickname or celebration that fans know, such as *KING ARRIVES* for Kohli and *Boom Boom Bumrah*. In every mode, for both
  sides, about 3 or 4 a match:
  - a batter's is the headline at his 50 (`fiftyLines`), over *Fifty up: 5 fours, 1 six*. For 14 big hitters who seldom get
    there (`bigHitters`) it also comes with three boundaries in a row, whichever is first, and once an innings;
  - a bowler's is the red comment at his first wicket of the innings (`wicketLines`), before all the others. After that come
    the usual ones, with *Boom, boom, boom* at Bumrah's third unless he is on a hat-trick.

  A new one says nothing the game doesn't know, and a headline has 16 letters at most (*REMEMBER THE NAME* has 17).
  Left out on purpose: names the players don't like (*Sir Jadeja*, *the Big Show*, *Mr Cricket*, *King Babar*; Kohli asked for the
  same, and the user kept his), trademarks (*Captain Cool*, *Gabbar*), and any line for Yuvraj Singh, Gambhir and Abhishek
  Sharma, who won court orders over their names in 2026.
- On the team sheets, players show an initials avatar in team colours and a country flag.
- The scorecard, the innings break, the result and the captain's report have the match screen's look (picked 2026-12-18): a
  title bar, plain cards with thin lines, one large score (`tvScore`), short names (`ShortNames`, with the plain `StatTable`,
  in `lib/stat_table.dart`) and no emoji, tints or coloured outlines.
- The full scorecard is one tap away during a match: a tab for each side over its score, rate, target and partnership, then
  the batting and extras, the bowling and the fall of wickets, each as a table. A small lime bat marks who is on strike.
- An innings-break card shows the first-innings total against par, the top 3 batters and bowlers, *They need 171 off 120*
  and the required rate. Its button has the colour of the side you are about to be.
- The result card has a bar, green for *Match won* and grey for *Match lost* or *Match tied* (red is for wickets), both
  totals, and the result once, in lime for a win. The panel names a player of the match and up to 3 key moments (the biggest
  over, the turning wicket, then the winning hit or the best spell), throws confetti when the player wins, and shares a score
  card image. Player of the match uses impact points against the match run rate R: runs + (runs − balls × R/6), times
  1.5 past 20 balls and 2 past 30, + 5 for a 50 (10 for a 100), + 10 for a batter not out in a chase won, with 30 or more and
  scoring faster than R (his line then says *Unbeaten in the chase with 85 runs…*); plus 25 a wicket of a batter, all-rounder or keeper and 10 of a bowler (`isTail`), 5 more for each
  who came in at 1, 2 or 3 (`used`), plus (R − economy) × 5 from 2 overs, 7.5 from 3 and 10 from 4, and nothing under 2 overs, so none
  in a 5-over match (weights changed 2026-12-26; they count against a slow batter or a dear bowler too). It goes to the
  winners' best unless a loser has 1.5 times the points. His figures have the half worth more points first, and leave out
  the bat or the ball if it was worth under 5 points (or under 5 runs). Code: `lib/match_awards.dart`.
- The turning wicket (changed 2026-12-26) is the one that ended the losing side's biggest stand (20 or more), only if the
  batter out isn't a bowler, made more than 25 and scored faster than the match run rate. Otherwise it is the wicket of
  their batter with the most impact points. A wicket on the last ball of the 20 (or 5) overs never counts
  (`_turningWicket`).
- After an online match that paid, a *Club purse* card under the result shows the amount dropping into the purse while the
  balance counts up (`PurseCredit` in `lib/result_widgets.dart`). The app adds it to its own copy of the balance at once
  and fetches the club again, so the home page is right straight away.
- Under the key moments, a *Captain's report* shows a star rating out of 5 and the player's 2 best and 2 worst calls
  (one per category), and *See full report* opens a page with all of them in four groups: team selection, right
  player right time, batting plans and bowling plans. Each call gets a word, never a number of runs:
  *Masterstroke*, *Good call*, *Missed trick* or *Big mistake* (`Grade`). Messages use cricket wording and say what
  to do instead (*Rotate strike was too slow for the death overs: 14/1 in 2 overs. Go Aggressive there.*).
  - **Measuring a call:** in runs against what an over of that phase usually brings in this game, with a wicket
    worth about 7 runs. The engine scores about 18% under the grounds' real averages, so the usual over comes from
    simulated matches (`_runsPerOver`, `_wkPerOver`): measure it again if the engine's scoring changes. A
    Masterstroke or a Big mistake is worth 20 runs or more (10 in a 5-over match).
  - **Plans:** right only when the plan suits the phase and paid off; wrong only when it works at 70% or less there
    and cost runs. So Aggressive in the middle overs (85%) is never wrong for its phase. Batting slowly in an easy
    chase (6.5 an over or less) isn't wrong, nor is hitting out with the tail in at the end of the first innings.
  - **Powerplay hitters and finishers:** a powerplay hitter has a strike rate of 130 or more and an average of 25 or
    more in the powerplay; a finisher has 150 and 20 at the death; both over at least 30 balls there (`minSr`,
    `minAvg`), the same in every era. *Slow start* and *Weak finish* show only when the side scored under the usual
    in that phase, in runs and with the wickets counted, and had no such player (for the powerplay, in the top 3).
    A chase that got there has no weak finish. The PP and FIN chips in team selection use another rule (`phaseTags`).
  - *Smart bowling change* is only for a bowler brought on as a change; one whose first over in that phase was over 1
    or 2 gets *Right pick to open the bowling*. The full report lists only the groups with a call in them.
  - **Spin match-ups** (built 2026-12-26; `_matchUps`), by the two batters in at the start of each over. *Right spinner for
    the pair*: a spinner good v both got one of the two, or went for less than the usual runs, over all such overs of
    his. It shows however few runs it was worth (`Verdict.always`), and those overs count for no *Wrong time for* or
    part-timer call. *Spinner not used*: he could have bowled, the bowler list would have put him above the one who did, he
    ended with overs left, and those overs cost 5 runs or more over the usual in that phase, also with their wickets
    counted. Who may bowl an over is `bowlersFor` in `lib/engine.dart`, for the match and the report.
  - A bowler who bowled at least half his overs in his best phase isn't blamed for the rest going elsewhere (the
    quota and the no-two-in-a-row rule force that). Each player appears in at most one right call and one wrong
    call, the biggest.
  - Players' names stand out in the calls (A, picked and built 2026-12-26 over the name as a heading and a tint): the short
    name in bold and the colour of the text, in the grey sentence, for everyone in the match (`ShortNames.spans`).
  - It is worked out on the phone and stored nowhere. Code: `lib/captain_report.dart`,
    `lib/captain_report_screen.dart`.
- The player record popup (`showPlayerInfo` in `lib/widgets.dart`, opened from an avatar or name in team
  selection, matches, the market and the tournament) has the player's name plate on top: the role's icon and flag, the
  name, role, country and matches, and the price in a block. Batting, bowling or both follow by role, each a table: a row
  per phase and one overall, with SR, Avg and Runs, or Eco, SR and Wkts. The row of the player's specialist tag
  (`phaseTags`) is solid green with the bat and teal with the ball. An all-rounder fits without scrolling at 360 × 740.
- Every confirm popup (leave a match or the squad screen, lock the tournament XI, buy, sell, exchange, sign
  out, delete account, exit) and the leaderboard info popup use one design: a title band in the app bars'
  green with a gold line and icon, or red for a risky action (`lib/confirm_dialog.dart`).
- Sound effects for sixes, wickets, fifties, hundreds and the result (`lib/sounds.dart`, `assets/sounds/`).
- Settings (☰ menu, or ⋮ during a match): sound effects, vibration, reduced animations (no confetti,
  count-up or the strike bar's fade; the phone's own reduce-motion setting does the same), match animations, home animations and ball speed
  (normal or fast). Stored on the phone (`lib/settings.dart`).

## Ads

- AdMob ads, all in `lib/ads.dart` and controlled from Firebase Remote Config (`ads_*` parameters, with the app's
  defaults in `AdConfig.defaults`). A release build shows none until `ads_enabled` is true and the real ad unit
  ids are set there. Debug builds always use Google's test units. Console changes reach open apps at once.
- **By mode** (asked for 2026-12-25): Quick Play has no ads at all, and Daily Challenge only the rewarded ad for a retry.
  The result page and the full-screen ad below are for online and My Club matches (`matchAds` in `lib/controller.dart`).
- **Banner** (320 × 50, `AdBanner`): at the bottom of that result page, Play Online and the
  Transfer Market (the last two only when signed in). Never on the home page, where players tap the grass, nor
  during team selection, the toss or a match.
- **Rewarded ad:** one opens each Daily Challenge retry, on the page and the result panel (`RetryButton` in
  `lib/screens/tournament_screen.dart`): *Watch ad to retry challenge 2*. Closed early, there is no retry. Once watched,
  that retry stays open (`Tournament.retryKey`), also after leaving team selection. With ads off, or if none loads
  within 8 seconds, the retry is free, so nobody is locked out. The server doesn't check it.
- **Full-screen ad:** only on leaving a finished match of those modes (`Ads.matchLeft`), after every 2 matches and at least 3
  minutes apart. It never waits for an ad to load. No ad shows while an online clock is running.
- **Consent:** Google's form shows where the law asks for it, and Settings then has *Ad privacy choices*.
- The AdMob app ID is `admobAppId` in `android/gradle.properties` (Google's test ID until replaced). It can't come
  from Firebase. Setup steps: `ADMOB_GUIDE.md`; parameters to import: `tool/remote_config_ads.json`.

## Tech at a glance

| Part | What it is |
|---|---|
| App | Flutter (Dart), no WebView. The match engine is `lib/engine.dart` and the game state machine is `lib/controller.dart` |
| Backend | Firebase: Google sign-in, Firestore and Cloud Functions in TypeScript (`functions/src`) |
| Online engine | A server-side port of the match engine in `functions/src/cc/` |
| Game data | `assets/player_stats_*.json` (one file per era, plus the online and club set, which is the 2023–26 era) and `assets/club_catalog.json` and `assets/tournament_prices.json` (the same prices). `functions/buildOnlineDataset.js`, `functions/buildClubCatalog.js` and `functions/buildTournamentPrices.js` build the online set and the two price tables |
| Ads | Google AdMob, configured from Firebase Remote Config (`lib/ads.dart`) |
| Offline | Quick Play runs entirely on the phone. If Firebase isn't available, the online features are hidden |

## In the code, not yet in the game

- The server accepts 10-over online matches; the app offers only 20 and 5 overs.
- The server keeps points and matches played and won for each user; only the developer test screen shows
  them.
