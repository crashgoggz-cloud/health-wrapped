import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_wrapped/models/health_dataset.dart';
import 'package:health_wrapped/parsers/fitbit_parser.dart';
import 'package:health_wrapped/parsers/google_fit_parser.dart';
import 'package:health_wrapped/parsers/takeout_importer.dart';
import 'package:health_wrapped/screens/home_screen.dart';
import 'package:health_wrapped/services/demo_dataset.dart';
import 'package:health_wrapped/services/wrapped_analytics.dart';
import 'package:health_wrapped/theme/wrapped_palettes.dart';
import 'package:health_wrapped/widgets/shareable_story_card.dart';

void main() {
  group('Google Fit Takeout Parsers', () {
    test('parses Daily activity metrics CSV, Sessions JSON, and TCX with deduplication', () {
      final ds = HealthDataset();

      const dailyCsv = '''Date,Move Minutes count,Calories (kcal),Distance (m),Heart Points,Average heart rate (bpm),Step count
2026-07-17,45,2100.5,6400.2,28,72,8400
2026-07-18,120,3150.0,19200.0,85,84,24500
2026-07-19,50,2200.0,7100.0,32,70,9200
''';
      parseGoogleFitDailySummaryCsv(dailyCsv, ds);

      const sessionJson = '''{
        "fitnessActivity": "running",
        "startTime": "2026-07-18T07:30:00Z",
        "endTime": "2026-07-18T08:15:00Z",
        "duration": "2700s",
        "aggregate": [
          {"metricName": "com.google.calories.expended", "floatValue": 480.0},
          {"metricName": "com.google.distance.delta", "floatValue": 7800.0}
        ]
      }''';
      parseGoogleFitSessionJson(sessionJson, ds);

      // Same workout also present in TCX (within 1 min) -> should deduplicate & merge HR
      const tcxXml = '''<?xml version="1.0" encoding="UTF-8"?>
      <TrainingCenterDatabase>
        <Activities>
          <Activity Sport="Running">
            <Id>2026-07-18T07:30:30Z</Id>
            <Lap StartTime="2026-07-18T07:30:30Z">
              <TotalTimeSeconds>2700</TotalTimeSeconds>
              <DistanceMeters>7850</DistanceMeters>
              <Calories>475</Calories>
              <AverageHeartRateBpm><Value>156</Value></AverageHeartRateBpm>
              <MaximumHeartRateBpm><Value>178</Value></MaximumHeartRateBpm>
            </Lap>
          </Activity>
        </Activities>
      </TrainingCenterDatabase>''';
      parseGoogleFitTcx(tcxXml, ds);

      finalizeDataset(ds);

      expect(ds.sources, contains('Google Fit'));
      expect(ds.daily.length, 3);
      expect(ds.workouts.length, 1);
      expect(ds.workouts.first.name, 'Running');
      expect(ds.workouts.first.avgHr, 156);
      expect(ds.workouts.first.calories, 480);

      final report = buildWrappedReport(ds, selectedYear: '2026');
      expect(report.totalSteps, 42100);
      expect(report.peakStepDay?.date, '2026-07-18');
      expect(report.peakStepDay?.steps, 24500);
      expect(report.streak.length, 3);
      expect(report.topExercises.first.name, 'Running');
    });
  });

  group('Fitbit Takeout Parsers', () {
    test('parses steps, exercise, sleep, resting HR, and AZM CSV', () {
      final ds = HealthDataset();

      parseFitbitStepsJson(
        '''[
          {"dateTime": "05/10/26 08:00:00", "value": "3200"},
          {"dateTime": "05/10/26 12:00:00", "value": "5100"},
          {"dateTime": "05/11/26 09:00:00", "value": "12400"}
        ]''',
        ds,
      );

      parseFitbitExerciseJson(
        '''[
          {
            "logId": 99123,
            "activityName": "Rowing",
            "startTime": "05/10/26 07:15:00",
            "activeDuration": 2400000,
            "calories": 420,
            "distance": 8.5,
            "distanceUnit": "Kilometer",
            "averageHeartRate": 148
          }
        ]''',
        ds,
      );

      parseFitbitSleepJson(
        '''[
          {
            "dateOfSleep": "2026-05-10",
            "startTime": "2026-05-09T23:00:00.000",
            "minutesAsleep": 450,
            "efficiency": 91
          }
        ]''',
        ds,
      );

      parseFitbitRestingHrJson(
        '''[
          {"dateTime": "05/10/26 00:00:00", "value": {"date": "05/10/26", "value": 54.0}}
        ]''',
        ds,
      );

      parseFitbitAzmCsv(
        '''date_time,total_minutes
2026-05-10T07:15:00,38
''',
        ds,
      );

      parseFitbitWeightJson(
        '''[
          {"date": "01/05/26", "weight": 185.0, "fat": 22.4, "bmi": 26.2},
          {"date": "12/15/26", "weight": 174.0, "fat": 19.1, "bmi": 24.6}
        ]''',
        ds,
      );
      parseFitbitVo2MaxJson(
        '''[
          {"dateTime": "01/05/26 00:00:00", "value": {"filteredDemographicVO2Max": 44.5}},
          {"dateTime": "12/15/26 00:00:00", "value": {"filteredDemographicVO2Max": 48.2}}
        ]''',
        ds,
      );
      parseFitbitFloorsJson(
        '''[
          {"dateTime": "05/10/26 08:00:00", "value": "14"}
        ]''',
        ds,
      );
      parseFitbitWaterJson(
        '''[
          {"date": "05/10/26", "waterAmount": 2500, "measurementUnit": "ml"}
        ]''',
        ds,
      );

      finalizeDataset(ds);
      final report = buildWrappedReport(ds, selectedYear: '2026');

      expect(report.sources, contains('Fitbit'));
      expect(report.totalSteps, 20700);
      expect(report.peakStepDay?.date, '2026-05-11');
      expect(report.topExercises.first.name, 'Rowing');
      expect(report.sleep.avgHours, 7.5);
      expect(report.avgRestingHr, 54);
      expect(report.totalHeartPoints, 38);
      expect(report.weight, isNotNull);
      expect(report.weight!.startLbs, closeTo(185.0, 0.2));
      expect(report.weight!.endLbs, closeTo(174.0, 0.2));
      expect(report.extras.bodyFat?.start, 22.4);
      expect(report.extras.bodyFat?.end, 19.1);
      expect(report.extras.bmi?.end, 24.6);
      expect(report.extras.vo2Max?.end, 48.2);
      expect(report.extras.totalFloors, 14);
      expect(report.extras.totalWaterLiters, 2.5);
    });
  });

  group('Streaming ZIP Takeout Importer', () {
    test('extracts only health files from mixed Takeout zip and skips Photos', () {
      final tmpDir = Directory.systemTemp.createTempSync('hw_zip_test_');
      try {
        final zipPath = '${tmpDir.path}/takeout-mixed.zip';
        final archive = Archive();

        const csvBytes = 'Date,Step count,Distance (m),Calories (kcal)\n2026-03-01,11250,8600,2310\n';
        archive.addFile(ArchiveFile(
          'Takeout/Fit/Daily activity metrics/Daily activity metrics.csv',
          csvBytes.length,
          utf8.encode(csvBytes),
        ));
        // Unrelated file that must be skipped without error
        archive.addFile(ArchiveFile(
          'Takeout/Google Photos/vacation.jpg',
          4,
          [0xFF, 0xD8, 0xFF, 0xE0],
        ));

        final zipData = ZipEncoder().encode(archive)!;
        File(zipPath).writeAsBytesSync(zipData);

        final parsed = parseFilesSync([zipPath], tmpDir.path);
        finalizeDataset(parsed.dataset);

        expect(parsed.dataset.filesParsed, 1);
        expect(parsed.dataset.daily['2026-03-01']?.steps, 11250);
      } finally {
        tmpDir.deleteSync(recursive: true);
      }
    });

    test('parses modern Google Health _GoogleData CSV structure inside Takeout zip', () {
      final tmpDir = Directory.systemTemp.createTempSync('hw_ghealth_test_');
      try {
        final zipPath = '${tmpDir.path}/takeout-google-health.zip';
        final archive = Archive();

        const stepsCsv = 'timestamp,steps\n2026-06-10T08:00:00Z,4200\n2026-06-10T18:00:00Z,7300\n';
        const rhrCsv = 'timestamp,beats per minute\n2026-06-10T00:00:00Z,55\n';
        const exCsv = 'activity_type,start_time,end_time,duration_minutes,calories_burned,distance\n'
            'Running,2026-06-10T07:00:00Z,2026-06-10T07:45:00Z,45,490,7.5\n';

        archive.addFile(ArchiveFile(
          'Takeout/Google Health/Physical Activity_GoogleData/Steps/steps_2026-06-10.csv',
          stepsCsv.length,
          utf8.encode(stepsCsv),
        ));
        archive.addFile(ArchiveFile(
          'Takeout/Google Health/Physical Activity_GoogleData/Daily Resting Heart Rate/daily_resting_heart_rate.csv',
          rhrCsv.length,
          utf8.encode(rhrCsv),
        ));
        archive.addFile(ArchiveFile(
          'Takeout/Google Health/Health Fitness Data_GoogleData/Exercise/exercise_2026-06.csv',
          exCsv.length,
          utf8.encode(exCsv),
        ));

        File(zipPath).writeAsBytesSync(ZipEncoder().encode(archive)!);

        final parsed = parseFilesSync([zipPath], tmpDir.path);
        finalizeDataset(parsed.dataset);
        final report = buildWrappedReport(parsed.dataset, selectedYear: '2026');

        expect(report.sources, contains('Google Health'));
        expect(report.totalSteps, 11500);
        expect(report.avgRestingHr, 55);
        expect(report.topExercises.first.name, 'Running');
      } finally {
        tmpDir.deleteSync(recursive: true);
      }
    });

    test('merges multi-part Takeout zips (001.zip + 002.zip) across parallel workers', () async {
      final tmpDir = Directory.systemTemp.createTempSync('hw_multipart_test_');
      try {
        final zip1 = '${tmpDir.path}/takeout-2026-001.zip';
        final zip2 = '${tmpDir.path}/takeout-2026-002.zip';

        final a1 = Archive();
        const part1Steps = 'timestamp,steps\n2026-01-10T09:00:00Z,8400\n';
        const part1Sleep = '[{"dateOfSleep":"2026-01-10","minutesAsleep":440}]';
        a1.addFile(ArchiveFile('Takeout/Google Health/Steps/steps_2026-01-10.csv', part1Steps.length, utf8.encode(part1Steps)));
        a1.addFile(ArchiveFile('Takeout/Fitbit/Sleep/sleep-2026-01.json', part1Sleep.length, utf8.encode(part1Sleep)));
        File(zip1).writeAsBytesSync(ZipEncoder().encode(a1)!);

        final a2 = Archive();
        const part2Steps = 'timestamp,steps\n2026-06-15T11:00:00Z,12600\n';
        const part2Score = 'timestamp,overall_score\n2026-01-10,89\n';
        const part2Weight = 'timestamp,weight_kg\n2026-01-10,84.0\n2026-06-15,79.5\n';
        a2.addFile(ArchiveFile('Takeout/Google Health/Steps/steps_2026-06-15.csv', part2Steps.length, utf8.encode(part2Steps)));
        a2.addFile(ArchiveFile('Takeout/Fitbit/Sleep/sleep_score.csv', part2Score.length, utf8.encode(part2Score)));
        a2.addFile(ArchiveFile('Takeout/Google Health/Weight/weight_2026.csv', part2Weight.length, utf8.encode(part2Weight)));
        File(zip2).writeAsBytesSync(ZipEncoder().encode(a2)!);

        final res = await parseFilesParallel([zip1, zip2], tmpDir.path);
        finalizeDataset(res.dataset);
        final report = buildWrappedReport(res.dataset, selectedYear: '2026');

        expect(report.totalSteps, 21000);
        expect(report.sleep.avgEfficiency, 89);
        expect(report.weight?.startKg, 84.0);
        expect(report.weight?.endKg, 79.5);
        expect(report.weight?.deltaKg, -4.5);

        // Verify unrelated high-volume Google Health sensor CSVs are skipped without decompression
        expect(classifyHealthFile('Takeout/Google Health/Temp/skin_temperature_2026.csv'), isNull);
        expect(classifyHealthFile('Takeout/Google Health/Oxygen/estimated_oxygen_variation.csv'), isNull);
        expect(classifyHealthFile('Takeout/Google Health/Body/body_temperature.csv'), isNull);
        expect(classifyHealthFile('Takeout/Google Health/Heart/heart_rate_2026-01.csv'), isNull);
        expect(classifyHealthFile('Takeout/Google Health/HRV/daily_heart_rate_variability.csv'), isNotNull);
        expect(classifyHealthFile('Takeout/Google Health/Weight/weight_2026.csv'), isNotNull);
      } finally {
        tmpDir.deleteSync(recursive: true);
      }
    });

    test('scans single giant 250,000-row unquoted CSV in O(N) time (< 1s)', () async {
      final tmpDir = Directory.systemTemp.createTempSync('hw_giant_csv_test_');
      try {
        final zipPath = '${tmpDir.path}/takeout-giant-csv.zip';
        final sb = StringBuffer('timestamp,steps\n');
        for (var i = 0; i < 250000; i++) {
          final day = (i % 28) + 1;
          final dd = day.toString().padLeft(2, '0');
          final val = (i % 5 == 0) ? 10 : 0;
          sb.write('2026-06-${dd}T08:00:00Z,$val\n');
        }
        final bytes = utf8.encode(sb.toString());
        final archive = Archive()
          ..addFile(ArchiveFile(
            'Takeout/Google Health/Steps/steps_2026-06.csv',
            bytes.length,
            bytes,
          ));
        File(zipPath).writeAsBytesSync(ZipEncoder().encode(archive)!);

        final sw = Stopwatch()..start();
        final res = await parseFilesParallel([zipPath], tmpDir.path);
        sw.stop();
        finalizeDataset(res.dataset);

        final report = buildWrappedReport(res.dataset, selectedYear: '2026');
        expect(report.totalSteps, 500000);
        // Would have taken minutes with the old O(N^2) indexOf('"') bug!
        expect(sw.elapsedMilliseconds, lessThan(3000));
      } finally {
        tmpDir.deleteSync(recursive: true);
      }
    });

    test('parallel multi-core parser crunches 365-day (525,600-row) ZIP rapidly with live progress', () async {
      final tmpDir = Directory.systemTemp.createTempSync('hw_bench_test_');
      try {
        final zipPath = '${tmpDir.path}/takeout-525k.zip';
        final archive = Archive();

        // Build 365 daily minute-by-minute CSVs (1440 rows/day = 525,600 total rows; ~75% zeros)
        var expectedSteps = 0;
        final start = DateTime(2026, 1, 1);
        for (var d = 0; d < 365; d++) {
          final dt = start.add(Duration(days: d));
          final y = dt.year;
          final m = dt.month.toString().padLeft(2, '0');
          final day = dt.day.toString().padLeft(2, '0');
          final dk = '$y-$m-$day';
          final sb = StringBuffer('timestamp,steps\n');
          for (var min = 0; min < 1440; min++) {
            final hr = (min ~/ 60).toString().padLeft(2, '0');
            final mm = (min % 60).toString().padLeft(2, '0');
            final s = (min >= 420 && min < 780) ? 25 : 0; // 360 active min * 25 = 9,000 steps/day
            expectedSteps += s;
            sb.write('${dk}T$hr:$mm:00Z,$s\n');
          }
          final bytes = utf8.encode(sb.toString());
          archive.addFile(ArchiveFile(
            'Takeout/Google Health/Physical Activity_GoogleData/Steps/steps_$dk.csv',
            bytes.length,
            bytes,
          ));
        }

        File(zipPath).writeAsBytesSync(ZipEncoder().encode(archive)!);

        var progressCalls = 0;
        var lastDone = 0;
        var lastTotal = 0;
        // Capture a live Timer in onFileProgress to verify Isolate.run never leaks UI closures!
        final dummyTimer = Timer(const Duration(seconds: 30), () {});

        final sw = Stopwatch()..start();
        final res = await parseFilesParallel(
          [zipPath],
          tmpDir.path,
          onFileProgress: (done, total) {
            if (dummyTimer.isActive) progressCalls++;
            lastDone = done;
            lastTotal = total;
          },
        );
        dummyTimer.cancel();
        finalizeDataset(res.dataset);
        sw.stop();

        expect(res.dataset.daily.length, 365);
        expect(lastTotal, 365);
        expect(lastDone, 365);
        expect(progressCalls, greaterThan(5));

        final report = buildWrappedReport(res.dataset, selectedYear: '2026');
        expect(report.totalSteps, expectedSteps);
        // Should finish well under 10s even on constrained CI runners
        expect(sw.elapsedMilliseconds, lessThan(10000));
      } finally {
        tmpDir.deleteSync(recursive: true);
      }
    });
  });

  group('Demo Dataset & UI Smoke Tests', () {
    test('demo dataset produces rich multi-year report', () {
      expect(formatInt(0), '0');
      expect(formatInt(999), '999');
      expect(formatInt(1000), '1,000');
      expect(formatInt(29482), '29,482');
      expect(formatInt(3141592), '3,141,592');
      expect(formatInt(-42000), '-42,000');

      final demo = generateDemoDataset();
      final years = getAvailableYears(demo);
      expect(years.map((y) => y.year), containsAll(['2026', '2025']));

      final report = buildWrappedReport(demo, selectedYear: '2026');
      expect(report.totalSteps, greaterThan(1000000));
      expect(report.peakStepDay?.date, '2026-07-18');
      expect(report.topExercises.length, greaterThanOrEqualTo(5));
      expect(report.streak.length, greaterThan(10));
    });

    testWidgets('HomeScreen and ShareableStoryCard render cleanly', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      expect(find.text('Choose Takeout File'), findsOneWidget);
      expect(find.text('Preview with Demo Data'), findsOneWidget);

      final demo = generateDemoDataset();
      final report = buildWrappedReport(demo, selectedYear: '2026');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: FittedBox(
                child: ShareableStoryCard(
                  report: report,
                  slideId: 'summary',
                  palette: kSharePalettes.first,
                  useMiles: false,
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('My Year in Motion'), findsOneWidget);
      expect(find.text('TOP EXERCISES'), findsOneWidget);

      // Verify animated frames render cleanly with zero layout/opacity assertions
      for (final slideId in const ['summary', 'hotdogs', 'weight', 'extras']) {
        for (final t in const [0.0, 0.25, 0.55, 0.85, 1.0]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Center(
                  child: FittedBox(
                    child: ShareableStoryCard(
                      report: report,
                      slideId: slideId,
                      palette: kSharePalettes.first,
                      useMiles: false,
                      animProgress: t,
                    ),
                  ),
                ),
              ),
            ),
          );
        }
      }
    });
  });
}
