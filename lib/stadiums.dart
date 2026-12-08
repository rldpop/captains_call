import 'models.dart';

/// The stadiums offered in the picker: one per country, in display order.
/// `key` is a lower-case substring of the venue name in the data.
class FeaturedStadium {
  final String country, key, image;
  const FeaturedStadium(this.country, this.key, this.image);
}

const _wm = 'https://upload.wikimedia.org/wikipedia/commons/thumb';

const List<FeaturedStadium> featuredStadiums = [
  FeaturedStadium('India', 'wankhede', '$_wm/6/6e/Wankhede_ICC_WCF.jpg/500px-Wankhede_ICC_WCF.jpg'),
  FeaturedStadium('Australia', 'perth stadium', '$_wm/0/05/WBBL_07_Final_%2801%29.jpg/500px-WBBL_07_Final_%2801%29.jpg'),
  FeaturedStadium("England", "lord's",
      '$_wm/7/77/Lords-Cricket-Ground-Pavilion-06-08-2017.jpg/500px-Lords-Cricket-Ground-Pavilion-06-08-2017.jpg'),
  FeaturedStadium('New Zealand', 'mount maunganui', '$_wm/e/ec/Bay_Oval_2024.jpg/500px-Bay_Oval_2024.jpg'),
  FeaturedStadium('South Africa', 'kingsmead', '$_wm/c/c8/Kingsmead_Panorama.JPG/500px-Kingsmead_Panorama.JPG'),
  FeaturedStadium('Pakistan', 'gaddafi',
      '$_wm/6/68/Gaddafi_Stadium_during_PSL_2026.jpg/330px-Gaddafi_Stadium_during_PSL_2026.jpg'),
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

/// Indexes of the featured stadiums within [venues], in display order
/// (all venues if none are featured, so the picker is never empty).
List<int> featuredVenueIndices(List<Venue> venues) {
  final out = <int>[];
  for (final f in featuredStadiums) {
    final i = venues.indexWhere((v) => v.name.toLowerCase().contains(f.key));
    if (i >= 0) out.add(i);
  }
  return out.isEmpty ? [for (var i = 0; i < venues.length; i++) i] : out;
}
