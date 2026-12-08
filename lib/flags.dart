import 'package:flutter/material.dart';

/// A country offered in the vs System country filter.
class FilterCountry {
  final String name; // as in the player data (Cricsheet team name)
  final String code; // short label
  final String? flagCode; // flagcdn.com code; null = drawn badge (West Indies has no national flag)
  const FilterCountry(this.name, this.code, this.flagCode);
}

const filterCountries = [
  FilterCountry('India', 'IND', 'in'),
  FilterCountry('Australia', 'AUS', 'au'),
  FilterCountry('England', 'ENG', 'gb-eng'),
  FilterCountry('Pakistan', 'PAK', 'pk'),
  FilterCountry('South Africa', 'SA', 'za'),
  FilterCountry('New Zealand', 'NZ', 'nz'),
  FilterCountry('Sri Lanka', 'SL', 'lk'),
  FilterCountry('West Indies', 'WI', null),
  FilterCountry('Bangladesh', 'BAN', 'bd'),
  FilterCountry('Afghanistan', 'AFG', 'af'),
];

/// The filter country with this name (as in the player data), or null.
FilterCountry? countryByName(String name) {
  for (final c in filterCountries) {
    if (c.name == name) return c;
  }
  return null;
}

/// A country's flag image (3:2), with a coloured code badge while loading, offline, or for West Indies.
class CountryFlag extends StatelessWidget {
  final FilterCountry country;
  final double width;
  const CountryFlag(this.country, {super.key, this.width = 30});

  @override
  Widget build(BuildContext context) {
    final h = width * 2 / 3;
    final badge = _Badge(country.code, width, h);
    final fc = country.flagCode;
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(
        width: width,
        height: h,
        child: fc == null
            ? badge
            : Image.network(
                'https://flagcdn.com/w80/$fc.png',
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                loadingBuilder: (_, child, prog) => prog == null ? child : badge,
                errorBuilder: (_, __, ___) => badge,
              ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String code;
  final double w, h;
  const _Badge(this.code, this.w, this.h);
  @override
  Widget build(BuildContext context) => Container(
        width: w,
        height: h,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFF7B1E3A), Color(0xFF5A1229)]),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(code,
                style: const TextStyle(color: Color(0xFFF4C542), fontWeight: FontWeight.w900, fontSize: 11)),
          ),
        ),
      );
}
