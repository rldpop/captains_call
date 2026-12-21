// The System's team names: after a star in its XI or after the era.
// functions/src/cc/tournamentRules.ts has the same rules for the Daily Challenge; keep the two the same.
import 'dart:math';

/// Era names, by index of `eras` in controller.dart (ERA_TEAM_NAMES on the server).
const eraTeamNames = [
  ['Class of 2007', 'Class of 2010', 'Class of 2012', 'The 2007 Originals', 'All Stars XI', 'World XI'],
  ['Class of 2016', 'Class of 2019', 'Class of 2021', "Power Hitters '21",'All Stars XI', 'World XI'],
  ['Class of 2023', 'Class of 2024', 'Class of 2025', 'All Stars XI', 'World XI'],
];

/// The only players a team is named after, and what they are called (STAR_NAMES on the server), as the user
/// chose them (2026-12-21). Where two players share a surname, only the famous one.
const starNames = {
  'MS Dhoni': 'Dhoni',
  'SL Malinga': 'Malinga',
  'DJ Bravo': 'Bravo',
  'MEK Hussey': 'Hussey',
  'BB McCullum': 'McCullum',
  'DA Miller': 'Miller',
  'Shahid Afridi': 'Afridi',
  'SA Yadav': 'Surya',
  'AB de Villiers': 'AB',
  'V Kohli': 'Virat',
  'RG Sharma': 'Rohit',
  'JC Buttler': 'Buttler',
  'DJG Sammy': 'Sammy',
  'EJG Morgan': 'Morgan',
  'CH Gayle': 'Gayle',
  'DA Warner': 'Warner',
  'TM Dilshan': 'Dilshan',
  'SR Watson': 'Watson',
  'SP Narine': 'Narine',
  'KP Pietersen': 'Pietersen',
  'Mohammad Hafeez': 'Hafeez',
  'Babar Azam': 'Babar',
  'GJ Maxwell': 'Maxwell',
  'MJ Guptill': 'Guptill',
  'KS Williamson': 'Kane',
  'GD Phillips': 'Phillips',
  'Shakib Al Hasan': 'Shakib',
  'SS Iyer': 'Iyer',
  'HH Pandya': 'Hardik',
  'Shoaib Malik': 'Malik',
  'SD Hope': 'Hope',
  'HC Brook': 'Brook',
  'SV Samson': 'Sanju',
};

/// A team named after its captain: "Dhoni's XI", "Team Dhoni" or "Dhoni Eleven".
String captainTeamName(String captain, Random rnd) {
  final n = starNames[captain] ?? captain;
  final forms = ["$n${n.endsWith('s') ? "'" : "'s"} XI", 'Team $n', '$n Eleven'];
  return forms[rnd.nextInt(forms.length)];
}

/// An era name for era [era] (the latest if out of range).
String eraTeamName(int era, Random rnd) {
  final pool = eraTeamNames[era.clamp(0, eraTeamNames.length - 1)];
  return pool[rnd.nextInt(pool.length)];
}

/// The System's name for [xi]: after the most-capped of the [starNames] players in it ([matchesOf], T20Is in
/// the era), or an era name when it has none of them or when [eraName].
String systemTeamName(List<String> xi, double Function(String) matchesOf, int era, Random rnd, {bool eraName = false}) {
  final stars = [for (final n in xi) if (starNames.containsKey(n)) n]..sort((a, b) {
      final c = matchesOf(b).compareTo(matchesOf(a));
      return c != 0 ? c : a.compareTo(b);
    });
  if (eraName || stars.isEmpty) return eraTeamName(era, rnd);
  return captainTeamName(stars.first, rnd);
}
