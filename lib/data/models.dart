/// Where a book comes from. Order = priority in merged lists.
enum Src { supabase, curated, gutendex, openlibrary }

/// How the reader gets the text.
///  * gutenberg — Project Gutenberg plain text by [Book.gid] (with mirrors)
///  * libru     — az.lib.ru pages ([Book.libru])
///  * epub      — EPUB file at [Book.epubUrl]
///  * txt       — plain text at [Book.txtUrl] (e.g. archive.org _djvu.txt)
///  * pdf       — only a PDF exists → opened in an external viewer
///  * web       — only a web reader exists (archive.org/details)
///  * local     — embedded pages
enum Fmt { gutenberg, libru, epub, txt, pdf, web, local, unknown }

class Book {
  final String id;
  final Src src;
  Fmt fmt;
  final int? gid;
  final List<String>? libru;
  String? epubUrl;
  String? txtUrl;
  String? pdfUrl;
  final String? iaId;
  final String? coverUrl;
  final String? webUrl;
  final String title;
  final String author;
  final String mark;
  final int year;
  final String lang; // tg / ru / en / other
  final List<String> cats;
  final String col;
  final double rating;
  final int ratings;
  final String ratingSrc; // goodreads / openlibrary / downloads / ''
  final String? translator;
  final List<int> colors;
  final int ink;
  final String orn;
  final Map<String, String> cite;
  final String kw;
  final Map<String, String> desc;
  final List<BookPage>? local;
  final bool featured;
  final bool isRare; // rare edition — Pro only

  Book({
    required this.id,
    this.src = Src.curated,
    Fmt? fmt,
    this.gid,
    this.libru,
    this.epubUrl,
    this.txtUrl,
    this.pdfUrl,
    this.iaId,
    this.coverUrl,
    this.webUrl,
    required this.title,
    required this.author,
    String? mark,
    required this.year,
    required this.lang,
    this.cats = const [],
    this.col = '',
    this.rating = 0,
    this.ratings = 0,
    this.ratingSrc = 'goodreads',
    this.translator,
    List<int>? colors,
    int? ink,
    String? orn,
    Map<String, String>? cite,
    this.kw = '',
    this.desc = const {},
    this.local,
    this.featured = false,
    this.isRare = false,
  })  : fmt = fmt ??
            (local != null
                ? Fmt.local
                : gid != null
                    ? Fmt.gutenberg
                    : libru != null
                        ? Fmt.libru
                        : epubUrl != null
                            ? Fmt.epub
                            : txtUrl != null
                                ? Fmt.txt
                                : pdfUrl != null
                                    ? Fmt.pdf
                                    : iaId != null
                                        ? Fmt.unknown
                                        : Fmt.web),
        mark = mark ?? _lastName(author),
        colors = colors ?? _palette(id).$1,
        ink = ink ?? _palette(id).$2,
        orn = orn ?? _orns[id.hashCode.abs() % _orns.length],
        cite = cite ?? {'gost': author, 'apa': author, 'mla': author};

  String descFor(String ui) => desc[ui] ?? desc['ru'] ?? desc['en'] ?? desc.values.firstOrNull ?? '';

  /// Can the in-app 3D reader show this book?
  bool get inApp => const {Fmt.gutenberg, Fmt.libru, Fmt.epub, Fmt.txt, Fmt.local, Fmt.unknown}.contains(fmt);

  String get url {
    if (webUrl != null) return webUrl!;
    if (gid != null) return 'https://www.gutenberg.org/ebooks/$gid';
    if (iaId != null) return 'https://archive.org/details/$iaId';
    if (libru != null) return 'http://az.lib.ru/${libru!.first}.shtml';
    return 'https://makhzan.app/b/$id';
  }

  String get sourceName => switch (fmt) {
        Fmt.gutenberg => 'Project Gutenberg',
        Fmt.libru => 'Lib.ru/Классика',
        Fmt.local => 'Махзан',
        _ => switch (src) {
            Src.supabase => 'Makhzan Cloud',
            Src.gutendex => 'Project Gutenberg',
            Src.openlibrary => 'Open Library · Internet Archive',
            Src.curated => 'Махзан',
          },
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'src': src.name,
        'fmt': fmt.name,
        'gid': gid,
        'libru': libru,
        'epub': epubUrl,
        'txt': txtUrl,
        'pdf': pdfUrl,
        'ia': iaId,
        'cover': coverUrl,
        'web': webUrl,
        'title': title,
        'author': author,
        'year': year,
        'lang': lang,
        'cats': cats,
        'col': col,
        'rating': rating,
        'ratings': ratings,
        'rsrc': ratingSrc,
        'desc': desc,
        'rare': isRare,
      };

  factory Book.fromJson(Map<String, dynamic> j) => Book(
        id: j['id'],
        src: Src.values.firstWhere((e) => e.name == j['src'], orElse: () => Src.openlibrary),
        fmt: Fmt.values.firstWhere((e) => e.name == j['fmt'], orElse: () => Fmt.unknown),
        gid: j['gid'],
        libru: (j['libru'] as List?)?.cast<String>(),
        epubUrl: j['epub'],
        txtUrl: j['txt'],
        pdfUrl: j['pdf'],
        iaId: j['ia'],
        coverUrl: j['cover'],
        webUrl: j['web'],
        title: j['title'] ?? '',
        author: j['author'] ?? '',
        year: j['year'] ?? 0,
        lang: j['lang'] ?? 'en',
        cats: (j['cats'] as List?)?.cast<String>() ?? const [],
        col: j['col'] ?? '',
        rating: (j['rating'] ?? 0).toDouble(),
        ratings: j['ratings'] ?? 0,
        ratingSrc: j['rsrc'] ?? '',
        desc: (j['desc'] as Map?)?.cast<String, String>() ?? const {},
        isRare: j['rare'] == true,
      );
}

const _orns = ['mihrab', 'lines', 'sun', 'dome', 'diamond', 'compass', 'star', 'laurel'];

const _palettes = <(List<int>, int)>[
  ([0xFF4B1D20, 0xFF260D10], 0xFFE2AC55),
  ([0xFF1D2B45, 0xFF0D1526], 0xFF9DB7E0),
  ([0xFF173D35, 0xFF0A201B], 0xFF8FD3B6),
  ([0xFF4A3413, 0xFF251A07], 0xFFE8C06A),
  ([0xFF45192D, 0xFF230A16], 0xFFE79AB8),
  ([0xFF123445, 0xFF081B26], 0xFF85C8E6),
  ([0xFF2F2050, 0xFF170E2C], 0xFFC4A8F0),
  ([0xFF3A3517, 0xFF1D1A09], 0xFFD9CF86),
];

(List<int>, int) _palette(String id) => _palettes[id.hashCode.abs() % _palettes.length];

String _lastName(String a) {
  final first = a.split(RegExp(r'[,;]')).first.trim();
  final parts = first.split(RegExp(r'\s+'));
  return parts.isEmpty ? first : parts.last;
}

/// One reader page = one chapter (or a slice of a long chapter).
class BookPage {
  final String kick;
  final String title;
  final List<Block> blocks;
  const BookPage({required this.kick, required this.title, required this.blocks});

  Map<String, dynamic> toJson() => {'k': kick, 't': title, 'b': blocks.map((e) => e.toJson()).toList()};
  factory BookPage.fromJson(Map<String, dynamic> j) => BookPage(
        kick: j['k'] ?? '',
        title: j['t'] ?? '',
        blocks: (j['b'] as List).map((e) => Block.fromJson(e)).toList(),
      );

  String get plain => blocks.map((b) => b.text).join(' ');
}

/// A paragraph of prose, or a verse block (lines kept).
class Block {
  final String? p;
  final List<String>? v;
  const Block.prose(String this.p) : v = null;
  const Block.verse(List<String> this.v) : p = null;

  bool get isVerse => v != null;
  String get text => p ?? v!.join(' ');
  String get speakText => p ?? v!.join(', ');

  Map<String, dynamic> toJson() => p != null ? {'p': p} : {'v': v};
  factory Block.fromJson(Map<String, dynamic> j) =>
      j['p'] != null ? Block.prose(j['p']) : Block.verse(List<String>.from(j['v']));
}

class Highlight {
  final String id;
  final String bid;
  final int page;
  final String text;
  String color;
  String note;
  final int ts;
  Highlight({
    required this.id,
    required this.bid,
    required this.page,
    required this.text,
    required this.color,
    required this.note,
    required this.ts,
  });
  Map<String, dynamic> toJson() =>
      {'id': id, 'bid': bid, 'page': page, 'text': text, 'color': color, 'note': note, 'ts': ts};
  factory Highlight.fromJson(Map<String, dynamic> j) => Highlight(
        id: j['id'],
        bid: j['bid'],
        page: j['page'],
        text: j['text'],
        color: j['color'] ?? 'amber',
        note: j['note'] ?? '',
        ts: j['ts'] ?? 0,
      );
}
