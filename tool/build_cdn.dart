// Pre-parses the built-in catalog into ready-to-read JSON for the CDN
// (served by jsDelivr from this GitHub repo). Run:
//   dart run tool/build_cdn.dart
// Output: cdn/books/<id>.json  — the same format the app stores offline.
import 'dart:convert';
import 'dart:io';

import 'package:makhzan/data/libru.dart';
import 'package:makhzan/data/parser.dart';

/// id → source (gutenberg id as int, or list of az.lib.ru paths).
const sources = <String, Object>{
  'crime': ['d/dostoewskij_f_m/text_0060'],
  'karamazov': ['d/dostoewskij_f_m/text_0100', 'd/dostoewskij_f_m/text_0110', 'd/dostoewskij_f_m/text_0120', 'd/dostoewskij_f_m/text_0130'],
  'idiot': ['d/dostoewskij_f_m/text_0070'],
  'underground': ['d/dostoewskij_f_m/text_0290'],
  'white_nights': ['d/dostoewskij_f_m/text_0230'],
  'anna': ['t/tolstoj_lew_nikolaewich/text_0080'],
  'war_peace': ['t/tolstoj_lew_nikolaewich/text_0040', 't/tolstoj_lew_nikolaewich/text_0050', 't/tolstoj_lew_nikolaewich/text_0060', 't/tolstoj_lew_nikolaewich/text_0070'],
  'ivan_ilyich': ['t/tolstoj_lew_nikolaewich/text_0136'],
  'onegin': ['p/pushkin_a_s/text_0170'],
  'captain_daughter': ['p/pushkin_a_s/text_0430'],
  'dead_souls': ['g/gogolx_n_w/text_0140'],
  'overcoat': ['g/gogolx_n_w/text_0120'],
  'hero': ['l/lermontow_m_j/text_0410'],
  'fathers_sons': ['t/turgenew_i_s/text_0040'],
  'lady_dog': ['c/chehow_a_p/text_1899_dama_s_sobachkoy'],
  'cherry': ['c/chehow_a_p/text_0150'],
  'rubaiyat': 246,
  'shahnameh': 10315,
  'gulistan': 13060,
  'masnavi': 61724,
  'pride': 1342,
  'gatsby': 64317,
  'jane_eyre': 1260,
  'frankenstein': 84,
  'dorian': 174,
  'wuthering': 768,
  'little_women': 514,
  'monte_cristo': 1184,
  'miserables': 135,
  'sherlock': 1661,
  'dracula': 345,
  'alice': 11,
  'treasure': 120,
  'metamorphosis': 5200,
  'meditations': 2680,
  'art_of_war': 132,
  'prince': 1232,
  'zarathustra': 1998,
};

Future<List<int>> get(String url) async {
  for (var attempt = 0; attempt < 3; attempt++) {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 30);
    try {
      final req = await c.getUrl(Uri.parse(url));
      req.headers.set('User-Agent', 'Makhzan-cdn-builder/1.0');
      final res = await req.close();
      if (res.statusCode == 200) {
        final b = <int>[];
        await for (final ch in res.timeout(const Duration(seconds: 25))) {
          b.addAll(ch);
        }
        return b;
      }
      stderr.writeln('  HTTP ${res.statusCode} $url');
    } catch (e) {
      stderr.writeln('  retry $attempt $url: $e');
    } finally {
      c.close(force: true);
    }
  }
  throw Exception('failed $url');
}

Future<void> main(List<String> args) async {
  final out = Directory('cdn/books')..createSync(recursive: true);
  final only = args.toSet();
  for (final e in sources.entries) {
    if (only.isNotEmpty && !only.contains(e.key)) continue;
    final f = File('${out.path}/${e.key}.json');
    if (f.existsSync() && only.isEmpty) {
      stdout.writeln('skip ${e.key}');
      continue;
    }
    try {
      String plain;
      if (e.value is int) {
        final id = e.value as int;
        final local = File('cdn_src/${e.key}.txt');
        List<int> bytes;
        if (local.existsSync()) {
          bytes = local.readAsBytesSync();
        } else {
          bytes = await _firstOf([
            'https://www.gutenberg.org/cache/epub/$id/pg$id.txt',
            'https://gutenberg.pglaf.org/cache/epub/$id/pg$id.txt',
            'https://aleph.pglaf.org/cache/epub/$id/pg$id.txt',
            'https://mirror.csclub.uwaterloo.ca/gutenberg/${'$id'.length == 1 ? '0' : '$id'.substring(0, '$id'.length - 1).split('').join('/')}/$id/$id-0.txt',
          ]);
        }
        plain = utf8.decode(bytes, allowMalformed: true);
      } else {
        final parts = <String>[];
        final list = e.value as List<String>;
        for (var i = 0; i < list.length; i++) {
          final p = list[i];
          final local = File('cdn_src/${e.key}_$i.html');
          if (local.existsSync()) {
            parts.add(libruToPlain(decodeCp1251(local.readAsBytesSync())));
            continue;
          }
          parts.add(libruToPlain(decodeCp1251(await get('http://az.lib.ru/$p.shtml').timeout(const Duration(minutes: 4)))));
        }
        plain = parts.join('\n\n');
      }
      final pages = parseGutenberg(plain);
      if (pages.length < 2) throw Exception('only ${pages.length} pages');
      f.writeAsStringSync(jsonEncode(pages.map((p) => p.toJson()).toList()));
      stdout.writeln('ok ${e.key}: ${pages.length} pages, ${(f.lengthSync() / 1024).round()} KB');
    } catch (err) {
      stdout.writeln('FAIL ${e.key}: $err');
    }
  }
}

Future<List<int>> _firstOf(List<String> urls) async {
  Object? last;
  for (final u in urls) {
    try {
      return await get(u).timeout(const Duration(minutes: 6));
    } catch (e) {
      last = e;
    }
  }
  throw Exception('all mirrors failed: $last');
}
