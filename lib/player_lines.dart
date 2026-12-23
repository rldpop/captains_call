// Comments for one player alone, in place of the usual ones of commentary.dart (picked 2026-12-23): at a batter's 50 and
// at a bowler's first wicket of an innings. Most are the nicknames and celebrations that fans know, the rest play on the
// name. The keys are the names in the game's data, which are the same in every era.
//
// For a new one: 16 letters at most in a headline, as longer ones shrink on a small phone, and nothing the game doesn't
// know (a yorker, a shot). Left out on purpose: names the players have said they don't like (Sir Jadeja, the Big Show, Mr
// Cricket, King Babar), trademarks (Captain Cool, Gabbar, other people's brands), and any line for Yuvraj Singh, G Gambhir
// and Abhishek Sharma, who won court orders in 2026 over the use of their names. Kohli has asked fans not to call him King
// either; the user kept his line knowing that.

/// The headline at a batter's 50, in place of FIFTY UP and the like.
const fiftyLines = {
  // India
  'V Kohli': 'KING ARRIVES',
  'RG Sharma': 'HITMAN ON TARGET',
  'MS Dhoni': 'MAHI MAGIC',
  'SA Yadav': 'SKY IS THE LIMIT',
  'HH Pandya': 'KUNG FU PANDYA',
  'SV Samson': 'SANJU SPECIAL',
  'SS Iyer': 'SARPANCH SAAB', // village head, Punjab's fans' name for him
  'Shubman Gill': 'PRINCE ARRIVES',
  'YBK Jaiswal': 'JAISBALL',
  'Tilak Varma': 'TILAK TIME',
  'RK Singh': 'ROCKET RINKU',
  'Ishan Kishan': 'POCKET DYNAMITE',
  'S Dhawan': 'SHIKHAR ON TOP', // shikhar means peak
  'RR Pant': 'PANTASTIC',
  'KL Rahul': 'KLASSY RAHUL',
  'RA Jadeja': 'SWORD DANCE', // what he does with his bat at a fifty
  'V Sehwag': 'NAWAB ARRIVES', // the Nawab of Najafgarh
  'SK Raina': 'CHINNA THALA', // little leader, Chennai's fans' name for him
  // England
  'JC Buttler': 'JOS THE BOSS',
  'HC Brook': 'BROOK IN FLOW',
  'PD Salt': 'WORTH HIS SALT',
  'KP Pietersen': 'VINTAGE KP',
  'EJG Morgan': 'MORGS IN CHARGE',
  'AD Hales': 'HALES STORM',
  'BA Stokes': 'STOKES THE FIRE',
  // Australia
  'TM Head': 'TRAVIS HEADACHE', // Ravi Shastri's joke
  'GJ Maxwell': 'MAXIMUM MAXI',
  'DA Warner': "WON'T BOW DOWN", // his Pushpa celebration
  'MR Marsh': 'BISON CHARGES IN',
  'AJ Finch': 'FINCH TAKES OFF',
  'SR Watson': 'WATTO POWER',
  'MEK Hussey': 'HUSSEY HUSTLES',
  'AC Gilchrist': 'GILLY LETS FLY',
  'RT Ponting': 'VINTAGE PUNTER',
  // South Africa
  'DA Miller': 'KILLER MILLER',
  'D Brevis': 'BABY AB ARRIVES',
  'AB de Villiers': 'MR 360',
  'F du Plessis': 'FAF-TASTIC',
  'H Klaasen': 'TOUCH OF KLAASEN',
  // West Indies
  'CH Gayle': 'UNIVERSE BOSS',
  'DJ Bravo': 'CHAMPION BRAVO',
  'AD Russell': 'DRE RUSS SHOW',
  'N Pooran': 'NICKY P SHOW',
  'R Powell': 'ROVMAN POWER',
  'SD Hope': 'NEVER LOSE HOPE',
  'KA Pollard': 'POLLARD POWER',
  'DJG Sammy': 'SAMMY ALL SMILES',
  'CR Brathwaite': 'REMEMBER THE NAME', // Ian Bishop at the 2016 final, worth its 17 letters
  // New Zealand
  'BB McCullum': 'BAZ BLASTS OFF',
  'MJ Guptill': 'GUPPY GOES BIG',
  'KS Williamson': 'COOL AS KANE',
  'GD Phillips': 'PHILLIPS FLIES',
  'FH Allen': 'FINN-TASTIC',
  // Pakistan
  'Babar Azam': 'BAAR BAAR BABAR', // again and again
  'Saim Ayub': 'SUPER SAIM',
  'Shahid Afridi': 'BOOM BOOM AFRIDI',
  'Mohammad Hafeez': 'PROFESSOR HAFEEZ',
  'Shoaib Malik': 'EVERGREEN MALIK',
  'Abdul Razzaq': 'BANG BANG RAZZAQ',
  // Sri Lanka
  'TM Dilshan': 'MR DILSCOOP',
  'ST Jayasuriya': 'MATARA MAULER',
  // Bangladesh
  'Shakib Al Hasan': 'SHAKIB ROARS',
  'Mahmudullah': 'SILENT KILLER',
  'Mushfiqur Rahim': 'MR DEPENDABLE',
};

/// Big hitters, who seldom get to 50: their headline also comes with three boundaries in a row, whichever is first.
const bigHitters = {
  'MS Dhoni',
  'HH Pandya',
  'RK Singh',
  'GJ Maxwell',
  'DA Miller',
  'AD Russell',
  'N Pooran',
  'R Powell',
  'KA Pollard',
  'DJG Sammy',
  'CR Brathwaite',
  'FH Allen',
  'Shahid Afridi',
  'Abdul Razzaq',
};

/// The comment at a bowler's first wicket of an innings, in place of "Zampa gets his man" and the others.
const wicketLines = {
  // India
  'JJ Bumrah': 'Boom Boom Bumrah',
  'HH Pandya': 'Kung Fu Pandya strikes',
  'AR Patel': 'Bapu gets his man', // Dhoni's name for him
  'Arshdeep Singh': 'Singh is king',
  'CV Varun': 'The Varun mystery deepens',
  'Kuldeep Yadav': 'Kuldeep casts his spell',
  'Washington Sundar': 'Simply Sundar', // sundar means beautiful
  'RA Jadeja': 'Jaddu ka jaadu', // Jaddu's magic
  'R Ashwin': 'Ashwin did his homework',
  'YS Chahal': 'Checkmate, says Chahal', // a junior chess champion
  'SN Thakur': 'Lord Shardul strikes',
  'B Kumar': 'The Swing King strikes',
  'Harbhajan Singh': 'Bhajji gets his man',
  'Z Khan': 'Zak attack',
  'A Nehra': 'Nehra ji strikes',
  // England
  'JC Archer': 'Archer hits the target',
  'LS Livingstone': 'Livingstone, I presume',
  'JM Anderson': 'The Burnley Express arrives',
  'GP Swann': 'Swanny strikes',
  // Australia
  'PJ Cummins': 'A pat on the back for Cummins',
  'MA Starc': 'The Starc reality',
  'JR Hazlewood': 'Hoff gets his man',
  'B Lee': 'Binga strikes',
  'SW Tait': 'Wild Thing strikes',
  // South Africa
  'KA Maharaj': 'Make way for the Maharaj',
  'DW Steyn': 'The Steyn gun fires',
  'Imran Tahir': 'Tahir is off and running', // his celebration, as are Shamsi's shoe and Cottrell's salute
  'T Shamsi': "Shamsi's on the shoe phone",
  // West Indies
  'AD Russell': 'Dre Russ strikes',
  'DJ Bravo': 'Cue the Champion dance',
  'SP Narine': 'Not even a smile from Narine', // he never celebrates
  'SS Cottrell': 'Cue the Cottrell salute',
  // New Zealand
  'TA Boult': 'Boult from the blue',
  'TG Southee': 'It all goes Southee',
  // Pakistan
  'Shaheen Shah Afridi': 'The Eagle has landed',
  'Haris Rauf': 'Mr 150 strikes',
  'Shahid Afridi': 'Lala strikes a pose',
  'Mohammad Hafeez': 'A lesson from the Professor',
  'Shoaib Akhtar': 'The Rawalpindi Express arrives',
  'Saeed Ajmal': 'Magic from the Magician',
  'Umar Gul': 'Guldozer strikes',
  'Hasan Ali': 'Hasan Ali starts the generator', // his celebration
  // Sri Lanka
  'M Theekshana': 'Theekshana draws his bow', // his celebration
  'SL Malinga': 'Slinga Malinga strikes',
  'M Muralitharan': 'Murali magic',
  'BAW Mendis': 'Mendis, the mystery man',
  // Bangladesh
  'Mustafizur Rahman': 'The Fizz goes pop',
  'Mashrafe Mortaza': 'The Narail Express arrives',
};

/// The comment at his third wicket of an innings.
const thirdWicketLines = {'JJ Bumrah': 'Boom, boom, boom'};
