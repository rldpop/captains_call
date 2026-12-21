import 'models.dart';

/// The featured stadiums: one per country, in display order. `key` is a lower-case substring of the venue name in the
/// data, and `name` the short name shown.
class FeaturedStadium {
  final String country, key, name;

  /// Whether the player can pick it. Daily Challenge uses all of them (STADIUM_KEYS on the server).
  final bool offered;
  const FeaturedStadium(this.country, this.key, this.name, {this.offered = true});
}

const List<FeaturedStadium> featuredStadiums = [
  FeaturedStadium('India', 'wankhede', 'Wankhede'),
  FeaturedStadium('Australia', 'perth stadium', 'Perth', offered: false),
  FeaturedStadium('England', "lord's", 'Lord’s'),
  FeaturedStadium('New Zealand', 'mount maunganui', 'Bay Oval'),
  FeaturedStadium('South Africa', 'kingsmead', 'Kingsmead', offered: false),
  FeaturedStadium('Pakistan', 'gaddafi', 'Gaddafi'),
];

FeaturedStadium? featuredFor(Venue v) {
  final n = v.name.toLowerCase();
  for (final f in featuredStadiums) {
    if (n.contains(f.key)) return f;
  }
  return null;
}

/// The featured stadiums with par and innings averages combined across every era,
/// weighted by matches played, so each stadium has one figure in all eras.
List<Venue> combinedFeaturedVenues(List<List<Venue>> eraVenues) {
  final out = <Venue>[];
  for (final f in featuredStadiums) {
    String? name;
    double m = 0, par = 0, first = 0, second = 0, fm = 0, sm = 0;
    for (final venues in eraVenues) {
      for (final v in venues) {
        if (!v.name.toLowerCase().contains(f.key)) continue;
        name ??= v.name;
        final w = v.matches > 0 ? v.matches : 1.0;
        m += w;
        par += v.par * w;
        if (v.avgFirst > 0) {
          first += v.avgFirst * w;
          fm += w;
        }
        if (v.avgSecond > 0) {
          second += v.avgSecond * w;
          sm += w;
        }
      }
    }
    if (name == null) continue;
    out.add(Venue(name, par / m,
        avgFirst: fm > 0 ? first / fm : 0, avgSecond: sm > 0 ? second / sm : 0, matches: m));
  }
  return out;
}

/// Indexes within [venues] of the stadiums the player can pick, in display order
/// (all venues if there are none, so the choice is never empty).
List<int> offeredVenueIndices(List<Venue> venues) {
  final out = <int>[];
  for (final f in featuredStadiums) {
    if (!f.offered) continue;
    final i = venues.indexWhere((v) => v.name.toLowerCase().contains(f.key));
    if (i >= 0) out.add(i);
  }
  return out.isEmpty ? [for (var i = 0; i < venues.length; i++) i] : out;
}

/// [picked] if the player can pick that stadium, else the first one offered.
int offeredGround(List<Venue> venues, int picked) {
  final shown = offeredVenueIndices(venues);
  return shown.contains(picked) ? picked : (shown.isEmpty ? 0 : shown.first);
}

/// What a ground suits, with the key of its icon: a high average score the bat, a low one the ball.
(String word, String icon) groundSuits(Venue v, double leaguePar) => v.par >= leaguePar + 6
    ? ('Batting', 'bat')
    : (v.par <= leaguePar - 6 ? ('Bowling', 'bowl') : ('Balanced', 'ar'));

/// The average first-innings score there (par when there is no history).
int groundAverage(Venue v) => (v.avgFirst > 0 ? v.avgFirst : v.par).round();
