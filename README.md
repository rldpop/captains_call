# Captain’s Call — native Flutter app

A native (no WebView) Flutter port of the single-file HTML game. All game logic
(pricing, matchup model, ball simulation, squad auto-fill, AI opponent, autoplay)
is plain Dart; the UI is Flutter widgets.

## Run

    cd captains_call
    flutter create --platforms=android,ios .   # generates android/ and ios/ (keeps lib/, pubspec.yaml, assets/)
    rm -f test/widget_test.dart                # the template test references a counter app
    flutter pub get
    flutter run

## Layout

    assets/player_stats_*.json T20I player + venue data, a file per era and one for online play
    lib/models.dart            JSON models
    lib/engine.dart            pricing, matchup/outcome model, squad auto-fill, validation
    lib/match_model.dart       innings / over / scorecard state
    lib/controller.dart        state machine: lobby → squad → toss → game, over simulation, AI, autoplay
    lib/*_screen.dart          lobby, squad auction, game, scorecard

## Changelog (synced with Captains_Call (5).html)

- Balance: batter pricing (SR-weighted, top price ₹20 Cr), SR/avg weights 2/1, wicket scale .6, boundary scale 1.6, strategy-plan strength ×0.5.
- Batting order is now by total runs.
- Lobby: horizontal stadium cards (par, 1st/2nd-innings averages, Batting/Balanced/Bowling tag).
- Squad: new header (Cr purse pill, 11-segment bar, Keeper x/1 and Bowlers x/5 pills), role chips, price-sorted pool, drag-to-reorder XI (plus tap-to-swap), player record popups (ⓘ), back-button confirm instead of Close.
- Game: role banner, strategy cards, bowler picker with PP/Mid/Death Eco/Avg/SR cards, batter cards, opener picker (strike / non-strike), toss result popup, highlighted striker.
- Refined light theme.
