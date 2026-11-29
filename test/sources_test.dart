import 'package:flutter_test/flutter_test.dart';
import 'package:makhzan/data/catalog.dart';
import 'package:makhzan/data/models.dart';
import 'package:makhzan/data/parser.dart';
import 'package:makhzan/data/sources.dart';

void main() {
  test('curated catalog is well-formed', () {
    final ids = curatedBooks.map((b) => b.id).toSet();
    expect(ids.length, curatedBooks.length);
    for (final b in curatedBooks) {
      expect(b.inApp, isTrue, reason: b.id);
      expect(b.desc['ru'], isNotEmpty);
      expect(b.desc['tg'], isNotEmpty);
      expect(b.desc['en'], isNotEmpty);
    }
  });

  test('Book json round-trip keeps source info', () {
    final b = Book(id: 'ol_X', src: Src.openlibrary, iaId: 'abc', title: 'T', author: 'A', year: 1900, lang: 'en');
    final c = Book.fromJson(b.toJson());
    expect(c.iaId, 'abc');
    expect(c.fmt, Fmt.unknown);
    expect(c.src, Src.openlibrary);
  });

  test('parser splits chapters', () {
    final txt = '*** START OF X ***\n\nCHAPTER I.\n\nDown the Hole\n\n${'word ' * 300}\n\nCHAPTER II.\n\n${'more ' * 300}\n\n*** END OF X';
    final p = parseGutenberg(txt);
    expect(p.length, 2);
    expect(p.first.title, 'Down the Hole');
  });

  test('Open Library search (network)', () async {
    final l = await OpenLibrarySource.search('tolstoy', limit: 10);
    // ignore: avoid_print
    print('OL results: ${l.length}; first: ${l.isEmpty ? '-' : '${l.first.title} / ${l.first.iaId} / ${l.first.coverUrl}'}');
    expect(l, isNotEmpty);
    expect(l.every((b) => b.iaId != null && b.fmt == Fmt.unknown), isTrue);
  }, timeout: const Timeout(Duration(seconds: 40)));

  test('Gutendex never throws and gives up within ~5s', () async {
    final sw = Stopwatch()..start();
    final l = await GutendexSource.popular();
    // ignore: avoid_print
    print('Gutendex: ${l.length} books in ${sw.elapsedMilliseconds} ms');
    expect(sw.elapsedMilliseconds, lessThan(7000));
    for (final b in l) {
      expect(b.epubUrl, isNotNull);
      expect(b.coverUrl, isNotNull);
    }
  });
}
