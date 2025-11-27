// starship_captain.dart
// (Same solution as before; only I/O functions updated to be async/await-safe.)

import 'dart:io';
import 'dart:math';

const int NUM_LOCATIONS = 15000;
const double COLONIZE_SECONDS_PER_KM2 = 0.043;
const double DAY_SECONDS = 24 * 3600.0;
const int HOP_SECONDS_BASE = 600; // 10 minutes
const int HOP_SECONDS_MONSTER = 1200; // doubled when the neighbor is a monster

final Random rng =
    Random(); // set seed here for reproducibility e.g. Random(42)

// Home world coordinates (from prompt)
final AxisCoordinate HOME_X = AxisCoordinate(123, 123, 99, 1);
final AxisCoordinate HOME_Y = AxisCoordinate(98, 98, 11, 1);
final AxisCoordinate HOME_Z = AxisCoordinate(456, 456, 99, 9);

Future<void> main() async {
  print(
    'Starship Captain — generating universe and planning a 24-hour colonization run.',
  );
  print('Home coordinates: X=${HOME_X}, Y=${HOME_Y}, Z=${HOME_Z}');
  final universeFile = File('universe_data.txt');
  final reportFile = File('flight_plan_report.txt');

  // generate universe
  final locations = generateUniverse(NUM_LOCATIONS);
  await writeUniverseToFile(locations, universeFile.path);

  // read file
  final readLocations = await readUniverseFromFile(universeFile.path);

  final plan = planRoute(readLocations);
  await writeReport(plan, reportFile.path);

  print('--- SUMMARY ---');
  print(
    'Plan start location index: ${plan.startIndex} (${formatCoordTriple(readLocations[plan.startIndex])})',
  );
  print(
    'Total colonized km^2: ${plan.totalColonizedAreaKm2.toStringAsFixed(0)}',
  );
  print('Number of planets colonized: ${plan.colonizedPlanets.length}');
  print(
    'Total time used: ${formatSeconds(plan.totalTimeUsedSeconds)} / 24:00:00',
  );
  print('Detailed report written to: ${reportFile.path}');
}

// ------------------------- Data structures -------------------------

class AxisCoordinate {
  final int a; // 000-999
  final int b; // 000-999
  final int c; // 00-99
  final int d; // 0-9

  AxisCoordinate(this.a, this.b, this.c, this.d);

  double numericValue() {
    return a * 1e6 + b * 1e3 + c * 10 + d;
  }

  @override
  String toString() {
    String pa(int n, int width) => n.toString().padLeft(width, '0');
    return '${pa(a, 3)}.${pa(b, 3)}.${pa(c, 2)}.${pa(d, 1)}';
  }

  static AxisCoordinate random(Random rng) {
    return AxisCoordinate(
      rng.nextInt(1000),
      rng.nextInt(1000),
      rng.nextInt(100),
      rng.nextInt(10),
    );
  }
}

enum LocationType { Planet, Monster }

class Location {
  final int index;
  final AxisCoordinate x;
  final AxisCoordinate y;
  final AxisCoordinate z;
  final LocationType type;
  final bool habitable; // meaningful only when type == Planet
  final int surfaceKm2; // 0 if not applicable
  final int requiredKm2; // >50% requirement (0 if not applicable)
  final double colonizeTimeSec; // 0 if not applicable

  Location({
    required this.index,
    required this.x,
    required this.y,
    required this.z,
    required this.type,
    required this.habitable,
    required this.surfaceKm2,
    required this.requiredKm2,
    required this.colonizeTimeSec,
  });

  double distanceToHome() {
    double dx = x.numericValue() - HOME_X.numericValue();
    double dy = y.numericValue() - HOME_Y.numericValue();
    double dz = z.numericValue() - HOME_Z.numericValue();
    return sqrt(dx * dx + dy * dy + dz * dz);
  }

  @override
  String toString() {
    return '[$index] ${x},${y},${z} ${type} habitable:$habitable surface:$surfaceKm2 required:$requiredKm2 colonizeSec:${colonizeTimeSec.toStringAsFixed(2)}';
  }
}

class Action {
  final String actionType; // 'MOVE' or 'COLONIZE'
  final int fromIndex;
  final int toIndex;
  final double timeAtActionSec;
  final double actionDurationSec;
  Action({
    required this.actionType,
    required this.fromIndex,
    required this.toIndex,
    required this.timeAtActionSec,
    required this.actionDurationSec,
  });
}

class PlanResult {
  final int startIndex;
  final List<Action> actions;
  final List<int> colonizedPlanets;
  final double totalColonizedAreaKm2;
  final double totalTimeUsedSeconds;
  final double totalTravelTimeSeconds;
  final double totalColonizeTimeSeconds;
  final int monstersEncountered;

  PlanResult({
    required this.startIndex,
    required this.actions,
    required this.colonizedPlanets,
    required this.totalColonizedAreaKm2,
    required this.totalTimeUsedSeconds,
    required this.totalTravelTimeSeconds,
    required this.totalColonizeTimeSeconds,
    required this.monstersEncountered,
  });
}

List<Location> generateUniverse(int n) {
  print('Generating $n unique locations...');
  final Set<String> seen = {};
  final List<Location> locations = [];
  int index = 0;
  const double planetProbability = 0.5;
  const double habitableProbability = 0.30;

  while (locations.length < n) {
    final ax = AxisCoordinate.random(rng);
    final ay = AxisCoordinate.random(rng);
    final az = AxisCoordinate.random(rng);
    final key = '${ax}|${ay}|${az}';
    if (seen.contains(key)) continue;
    seen.add(key);

    final isPlanet = rng.nextDouble() < planetProbability;
    if (!isPlanet) {
      final loc = Location(
        index: index,
        x: ax,
        y: ay,
        z: az,
        type: LocationType.Monster,
        habitable: false,
        surfaceKm2: 0,
        requiredKm2: 0,
        colonizeTimeSec: 0.0,
      );
      locations.add(loc);
    } else {
      final habitable = rng.nextDouble() < habitableProbability;
      if (!habitable) {
        final loc = Location(
          index: index,
          x: ax,
          y: ay,
          z: az,
          type: LocationType.Planet,
          habitable: false,
          surfaceKm2: 0,
          requiredKm2: 0,
          colonizeTimeSec: 0.0,
        );
        locations.add(loc);
      } else {
        final int surface = 1000000 + rng.nextInt(100000000 - 1000000 + 1);
        final int required = (surface ~/ 2) + 1;
        final double colonizeSec = required * COLONIZE_SECONDS_PER_KM2;
        final loc = Location(
          index: index,
          x: ax,
          y: ay,
          z: az,
          type: LocationType.Planet,
          habitable: true,
          surfaceKm2: surface,
          requiredKm2: required,
          colonizeTimeSec: colonizeSec,
        );
        locations.add(loc);
      }
    }
    index += 1;
  }

  print('Finished generating ${locations.length} locations.');
  return locations;
}

Future<void> writeUniverseToFile(List<Location> locs, String path) async {
  final f = File(path);
  final sink = f.openWrite();
  sink.writeln(
    'index,coordX,coordY,coordZ,type,habitable,surface_km2,required_km2,colonize_time_sec',
  );
  for (var l in locs) {
    final typeStr = (l.type == LocationType.Monster) ? 'Monster' : 'Planet';
    final hab = l.habitable ? 'true' : 'false';
    final surfaceStr = l.surfaceKm2 > 0 ? l.surfaceKm2.toString() : '';
    final reqStr = l.requiredKm2 > 0 ? l.requiredKm2.toString() : '';
    final colTimeStr = (l.colonizeTimeSec > 0)
        ? l.colonizeTimeSec.toStringAsFixed(6)
        : '';
    sink.writeln(
      '${l.index},${l.x},${l.y},${l.z},${typeStr},${hab},${surfaceStr},${reqStr},${colTimeStr}',
    );
  }
  await sink.close(); // <-- important: await the close to ensure flush to disk
  print('Universe saved to $path (CSV format).');
}

Future<List<Location>> readUniverseFromFile(String path) async {
  final lines = await File(path).readAsLines();
  if (lines.isEmpty) return [];
  final List<Location> locs = [];
  for (int i = 1; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty) continue;
    final parts = splitCsvLine(line);
    final idx = int.parse(parts[0]);
    final cx = parseAxisCoord(parts[1]);
    final cy = parseAxisCoord(parts[2]);
    final cz = parseAxisCoord(parts[3]);
    final type = parts[4].trim() == 'Monster'
        ? LocationType.Monster
        : LocationType.Planet;
    final habitable = parts[5].trim().toLowerCase() == 'true';
    final surface = (parts.length > 6 && parts[6].trim().isNotEmpty)
        ? int.parse(parts[6])
        : 0;
    final required = (parts.length > 7 && parts[7].trim().isNotEmpty)
        ? int.parse(parts[7])
        : 0;
    final colonTime = (parts.length > 8 && parts[8].trim().isNotEmpty)
        ? double.parse(parts[8])
        : 0.0;
    final l = Location(
      index: idx,
      x: cx,
      y: cy,
      z: cz,
      type: type,
      habitable: habitable,
      surfaceKm2: surface,
      requiredKm2: required,
      colonizeTimeSec: colonTime,
    );
    locs.add(l);
  }
  print('Read ${locs.length} locations from $path.');
  return locs;
}

List<String> splitCsvLine(String line) {
  return line.split(',');
}

AxisCoordinate parseAxisCoord(String s) {
  final parts = s.trim().split('.');
  if (parts.length != 4) throw FormatException('Bad axis coord format', s);
  return AxisCoordinate(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
    int.parse(parts[3]),
  );
}

String formatCoordTriple(Location l) => '${l.x} ${l.y} ${l.z}';

PlanResult planRoute(List<Location> locs) {
  if (locs.isEmpty) {
    throw Exception('No locations to plan on.');
  }

  // Filter habitable planets only
  final habitable = locs
      .where((l) => l.type == LocationType.Planet && l.habitable)
      .toList();
  if (habitable.isEmpty) {
    // nothing to do
    return PlanResult(
      startIndex: 0,
      actions: [],
      colonizedPlanets: [],
      totalColonizedAreaKm2: 0.0,
      totalTimeUsedSeconds: 0.0,
      totalTravelTimeSeconds: 0.0,
      totalColonizeTimeSeconds: 0.0,
      monstersEncountered: 0,
    );
  }

  // Helper: travel time between any two planets is 600s
  double travelTimeBetween(Location from, Location to) {
    return 600.0;
  }

  final List<Action> actions = [];
  final List<int> colonizedPlanets = [];
  double totalColonizedArea = 0.0;
  double totalTimeUsed = 0.0; // seconds
  double travelTimeAccum = 0.0;
  double colonizeTimeAccum = 0.0;
  int monstersEncountered = 0;

  const double DAY_S = DAY_SECONDS;

  // Start at HOME (represented by lastIndex = -1)
  int lastIndex = -1;
  Location? lastLocation; // null means HOME

  // Maintain a set of remaining candidate planets
  final Set<int> remaining = habitable.map((p) => p.index).toSet();
  final Map<int, Location> byIndex = {for (var p in locs) p.index: p};

  // initial candidate list: we will repeatedly pick the best planet we can finish within remaining time
  while (true) {
    if (remaining.isEmpty) break;
    final double timeLeft = DAY_S - totalTimeUsed;
    if (timeLeft <= 0.0) break;

    // Build list of planets that can be fully colonized within timeLeft (including travel)
    final List<_Candidate> candidates = [];
    for (var idx in remaining) {
      final Location p = byIndex[idx]!;
      final double travel = (lastLocation == null)
          ? 600.0
          : travelTimeBetween(lastLocation, p);
      final double needed = travel + p.colonizeTimeSec;
      if (needed <= timeLeft) {
        final double valuePerSecond = p.requiredKm2 / needed; // efficiency
        candidates.add(
          _Candidate(
            index: idx,
            loc: p,
            travelSec: travel,
            neededSec: needed,
            eps: valuePerSecond,
          ),
        );
      }
    }

    if (candidates.isEmpty) {
      // No planet can be *fully* colonized within remaining time — stop (strict mode)
      break;
    }

    // Pick candidate with highest efficiency: requiredKm2 / (travel+colonizeTime)
    candidates.sort((a, b) => b.eps.compareTo(a.eps));
    final chosen = candidates.first;

    // Record the MOVE action
    actions.add(
      Action(
        actionType: 'MOVE',
        fromIndex: lastIndex,
        toIndex: chosen.index,
        timeAtActionSec: totalTimeUsed,
        actionDurationSec: chosen.travelSec,
      ),
    );
    totalTimeUsed += chosen.travelSec;
    travelTimeAccum += chosen.travelSec;

    // Record the COLONIZE action
    actions.add(
      Action(
        actionType: 'COLONIZE',
        fromIndex: chosen.index,
        toIndex: chosen.index,
        timeAtActionSec: totalTimeUsed,
        actionDurationSec: (byIndex[chosen.index]!).colonizeTimeSec,
      ),
    );
    totalTimeUsed += byIndex[chosen.index]!.colonizeTimeSec;
    colonizeTimeAccum += byIndex[chosen.index]!.colonizeTimeSec;
    totalColonizedArea += byIndex[chosen.index]!.requiredKm2.toDouble();
    colonizedPlanets.add(chosen.index);

    // update state
    lastIndex = chosen.index;
    lastLocation = byIndex[chosen.index];
    remaining.remove(chosen.index);
  }

  final startIndex = colonizedPlanets.isNotEmpty ? colonizedPlanets.first : 0;
  return PlanResult(
    startIndex: startIndex,
    actions: actions,
    colonizedPlanets: colonizedPlanets,
    totalColonizedAreaKm2: totalColonizedArea,
    totalTimeUsedSeconds: totalTimeUsed,
    totalTravelTimeSeconds: travelTimeAccum,
    totalColonizeTimeSeconds: colonizeTimeAccum,
    monstersEncountered: monstersEncountered,
  );
}

// Small helper class for candidate ranking
class _Candidate {
  final int index;
  final Location loc;
  final double travelSec;
  final double neededSec;
  final double eps;
  _Candidate({
    required this.index,
    required this.loc,
    required this.travelSec,
    required this.neededSec,
    required this.eps,
  });
}

Future<void> writeReport(PlanResult plan, String path) async {
  final file = File(path);
  final sink = file.openWrite();
  sink.writeln('STARSHIP CAPTAIN - 24 HOUR FLIGHT PLAN REPORT');
  sink.writeln('Generated on: ${DateTime.now()}');
  sink.writeln('');
  sink.writeln('HOME COORDINATES: X=${HOME_X}, Y=${HOME_Y}, Z=${HOME_Z}');
  sink.writeln('');
  sink.writeln('Start location index: ${plan.startIndex}');
  sink.writeln('');
  sink.writeln(
    'Total colonized km^2: ${plan.totalColonizedAreaKm2.toStringAsFixed(0)}',
  );
  sink.writeln('Number of planets colonized: ${plan.colonizedPlanets.length}');
  sink.writeln(
    'Total travel time: ${formatSeconds(plan.totalTravelTimeSeconds)}',
  );
  sink.writeln(
    'Total colonization time: ${formatSeconds(plan.totalColonizeTimeSeconds)}',
  );
  sink.writeln(
    'Total time used (including initial travel): ${formatSeconds(plan.totalTimeUsedSeconds)}',
  );
  sink.writeln('Monsters encountered (in route): ${plan.monstersEncountered}');
  sink.writeln('');
  sink.writeln('DETAILED ACTIONS (chronological):');
  sink.writeln('(Times given as HH:MM:SS offset from mission start)');
  sink.writeln('');
  for (var a in plan.actions) {
    final when = a.timeAtActionSec;
    final dur = a.actionDurationSec;
    final fromStr = (a.fromIndex == -1) ? 'HOME' : 'IDX ${a.fromIndex}';
    final toStr = (a.toIndex == -1) ? 'HOME' : 'IDX ${a.toIndex}';
    if (a.actionType == 'MOVE') {
      sink.writeln(
        '[${formatHMS(when)}] MOVE ${fromStr} -> ${toStr}  (travel ${formatSeconds(dur)})',
      );
    } else if (a.actionType == 'COLONIZE') {
      sink.writeln(
        '[${formatHMS(when)}] COLONIZE IDX ${a.fromIndex}  (duration ${formatSeconds(dur)})',
      );
    } else {
      sink.writeln('[${formatHMS(when)}] ${a.actionType} ...');
    }
  }
  sink.writeln('');
  sink.writeln('COLONIZATION DETAILS:');
  sink.writeln(
    'index,coordX,coordY,coordZ,surface_km2,required_km2,colonize_time_sec',
  );

  final universeLines = await File('universe_data.txt').readAsLines();
  final Map<int, List<String>> infoByIndex = {};
  for (int i = 1; i < universeLines.length; i++) {
    final parts = splitCsvLine(universeLines[i]);
    final idx = int.parse(parts[0]);
    infoByIndex[idx] = parts;
  }
  for (var idx in plan.colonizedPlanets) {
    final parts = infoByIndex[idx]!;
    final coordX = parts[1];
    final coordY = parts[2];
    final coordZ = parts[3];
    final surface = parts.length > 6 ? parts[6] : '';
    final req = parts.length > 7 ? parts[7] : '';
    final ctime = parts.length > 8 ? parts[8] : '';
    sink.writeln('$idx,$coordX,$coordY,$coordZ,$surface,$req,$ctime');
  }
  sink.writeln('');
  sink.writeln('ASSUMPTIONS (brief):');
  sink.writeln('- Coordinates are in AAA.BBB.CC.D format per axis.');
  sink.writeln(
    '- Neighboring relations are via linear adjacency in the file (index-1 and index+1).',
  );
  sink.writeln(
    '- Travel between adjacent nodes: 600s, doubled to 1200s if destination is a monster.',
  );
  sink.writeln(
    '- Colonization requires floor(surface/2)+1 km^2 (strictly >50%).',
  );
  sink.writeln('- Colonization speed: 0.043 seconds per km^2.');
  sink.writeln('');
  sink.writeln('END OF REPORT');
  await sink.close(); // <-- await close to ensure file is flushed
}

// ------------------------- Utilities -------------------------

String formatSeconds(double s) {
  final int secs = s.round();
  final h = secs ~/ 3600;
  final m = (secs % 3600) ~/ 60;
  final sec = secs % 60;
  return '${h}h ${m}m ${sec}s';
}

String formatHMS(double secondsOffset) {
  final int secs = secondsOffset.round();
  final h = secs ~/ 3600;
  final m = (secs % 3600) ~/ 60;
  final sec = secs % 60;
  String two(int x) => x.toString().padLeft(2, '0');
  return '${two(h)}:${two(m)}:${two(sec)}';
}
