import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/models.dart';
import '../data/neural_tts.dart';
import '../data/repo.dart';
import '../data/sources.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/cover.dart';
import 'sheets.dart';
import 'shared.dart';

// ---------------------------------------------------------------------------
// Book-opening route: the cover flies in and swings open in 3D.
// ---------------------------------------------------------------------------
class BookOpenRoute extends PageRouteBuilder<void> {
  final Book book;
  BookOpenRoute({required this.book})
      : super(
          transitionDuration: const Duration(milliseconds: 1400),
          reverseTransitionDuration: const Duration(milliseconds: 380),
          pageBuilder: (_, _, _) => ReaderScreen(bookId: book.id),
          transitionsBuilder: (context, anim, sec, child) {
            if (anim.status == AnimationStatus.reverse) {
              return SlideTransition(
                position: Tween(begin: const Offset(0, 1), end: Offset.zero)
                    .animate(CurvedAnimation(parent: anim, curve: Curves.easeInCubic)),
                child: child,
              );
            }
            return AnimatedBuilder(
              animation: anim,
              child: child,
              builder: (context, child) {
                final t = anim.value;
                // 0–.4: cover flies in and grows; .4–.52 slight lift; .52–1 swings open.
                final grow = Curves.easeOutCubic.transform((t / .4).clamp(0, 1));
                final open = Curves.easeInOutCubic.transform(((t - .45) / .55).clamp(0, 1));
                final scale = .46 + .54 * grow;
                final dx = (1 - grow) * .27;
                final angle = -open * 118 * math.pi / 180 - ((t > .4 && t < .52) ? (t - .4) / .12 * 4 * math.pi / 180 : 0);
                final bgA = t < .4 ? .94 : (t < .8 ? .94 * (1 - (t - .4) / .4) : 0.0);
                final size = MediaQuery.of(context).size;
                final showCover = angle > -math.pi / 2;
                return Stack(children: [
                  Opacity(opacity: (t * 3).clamp(0, 1), child: child),
                  IgnorePointer(child: Container(color: Color.fromRGBO(5, 6, 8, bgA))),
                  IgnorePointer(
                    child: Transform.translate(
                      offset: Offset(dx * size.width, 0),
                      child: Transform.scale(
                        scale: scale,
                        child: Transform(
                          alignment: Alignment.centerLeft,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, 0.0006)
                            ..rotateY(angle),
                          child: showCover
                              ? Container(
                                  decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Colors.black54, blurRadius: 40, offset: Offset(18, 0))]),
                                  child: FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: BookCover(book, width: 400, shadow: false)),
                                )
                              : Container(
                                  decoration: const BoxDecoration(
                                      gradient: LinearGradient(colors: [Color(0xFFD9CDB3), Color(0xFFEFE6D2)]))),
                        ),
                      ),
                    ),
                  ),
                ]);
              },
            );
          },
        );
}

// ---------------------------------------------------------------------------
// Reader
// ---------------------------------------------------------------------------
class ReaderScreen extends StatefulWidget {
  final String bookId;
  const ReaderScreen({super.key, required this.bookId});
  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> with TickerProviderStateMixin, WidgetsBindingObserver {
  late final Book book = CatalogService.instance.byId(widget.bookId)!;
  List<BookPage>? chapters;
  bool partial = false; // only the first chapters are here, the rest is loading
  int? knownTotal; // total chapters when known before the full text arrives
  Object? error;
  double? loadP;

  // page flip
  late final AnimationController flip = AnimationController(vsync: this, duration: const Duration(milliseconds: 720));
  int? _fromPage; // page shown on the leaf
  bool _flipNext = true;
  double _dragStartX = 0;
  bool _dragging = false;
  double _oldOffset = 0;
  ScrollController _scroll = ScrollController();

  // selection
  String _sel = '';
  int _selKey = 0;

  // read aloud: neural voices (Azure via Supabase) with device TTS fallback
  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<ProcessingState>? _playerSub;
  bool ttsOn = false, ttsPaused = false;
  int ttsIdx = 0; // paragraph being read (0 = chapter title)
  double ttsRate = 1;
  List<(int, String)> _units = []; // (paragraph, sentence chunk)
  int _unit = 0;
  int _ttsGen = 0; // invalidates stale async callbacks
  bool _usingDevice = false; // current chunk is read by flutter_tts
  final Map<String, Future<File?>> _audio = {};
  final Map<int, GlobalKey> _blockKeys = {};

  Timer? _timer;
  bool _resumed = true;
  final List<TapGestureRecognizer> _recognizers = [];

  int get total => (partial ? math.max(knownTotal ?? 0, chapters?.length ?? 0) : (chapters?.length ?? 0)) + 1; // + title page

  /// Chapter shown on reader page [p] (null while it is still loading).
  BookPage? _ch(int p) => (chapters != null && p >= 1 && p - 1 < chapters!.length) ? chapters![p - 1] : null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_resumed && mounted && chapters != null) AppScope.read(context).addReadingTime(1 / 6);
    });
    _tts.setCompletionHandler(() {
      if (ttsOn && !ttsPaused && _usingDevice) _speakUnit(_unit + 1);
    });
    _tts.setErrorHandler((_) {
      if (!mounted || !_usingDevice) return;
      setState(() => ttsOn = false);
      toast(context, AppScope.read(context).t('ttsNA'), icon: Icons.info_outline_rounded);
    });
    _playerSub = _player.processingStateStream.listen((st) {
      if (st == ProcessingState.completed && ttsOn && !ttsPaused && !_usingDevice) _speakUnit(_unit + 1);
    });
    flip.addStatusListener((st) {
      if (st == AnimationStatus.completed || st == AnimationStatus.dismissed) {
        if (_fromPage != null) setState(() => _fromPage = null);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _resumed = state == AppLifecycleState.resumed;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _ttsGen++;
    _tts.stop();
    _playerSub?.cancel();
    _player.dispose();
    flip.dispose();
    _scroll.dispose();
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      error = null;
      loadP = null;
    });
    // 1) First chapters right away (tiny file) → the book opens instantly.
    BookRepo.instance.head(book).then((h) {
      if (h == null || !mounted || (chapters != null && !partial)) return;
      setState(() {
        chapters = h.pages;
        partial = true;
        knownTotal = h.total;
      });
      final s = AppScope.read(context);
      s.setPage(book.id, s.curPage(book.id).clamp(0, total - 1), total);
    });
    // 2) The whole book in the background.
    try {
      final pages = await BookRepo.instance.load(book, onProgress: (p) {
        if (mounted && chapters == null) setState(() => loadP = p);
      });
      if (!mounted) return;
      final s = AppScope.read(context);
      final cur = s.curPage(book.id).clamp(0, pages.length);
      s.setPage(book.id, cur, pages.length + 1);
      setState(() {
        chapters = pages;
        partial = false;
        knownTotal = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (partial && e is! ExternalOnly) {
        // Keep reading the first chapters; the rest failed (offline).
        setState(() {
          partial = false;
          knownTotal = null;
        });
        toast(context, AppScope.read(context).t('dlFail'), icon: Icons.wifi_off_rounded);
        return;
      }
      if (e is ExternalOnly) {
        Navigator.of(context).pop();
        openExternal(context, e.url);
        return;
      }
      setState(() => error = e);
    }
  }

  // ---------------------------------------------------------------- pages
  int get page => AppScope.read(context).curPage(book.id).clamp(0, total - 1);

  void _goto(int p, {bool fromTts = false, bool animate = true}) {
    final s = AppScope.read(context);
    p = p.clamp(0, total - 1);
    final cur = page;
    if (p == cur) return;
    HapticFeedback.lightImpact();
    _oldOffset = _scroll.hasClients ? _scroll.offset : 0;
    _fromPage = cur;
    _flipNext = p > cur;
    s.setPage(book.id, p, total);
    final old = _scroll;
    _scroll = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    _blockKeys.clear();
    if (ttsOn && !fromTts) _restartTtsForPage();
    if (animate) {
      flip.duration = Duration(milliseconds: _flipNext ? 720 : 620);
      flip.forward(from: 0);
    } else {
      _fromPage = null;
    }
    setState(() {});
  }

  void _onDragStart(DragStartDetails d) {
    if (flip.isAnimating || _sel.isNotEmpty) return;
    _dragStartX = d.globalPosition.dx;
    _dragging = true;
  }

  void _onDragUpdate(DragUpdateDetails d) {
    if (!_dragging) return;
    final w = MediaQuery.of(context).size.width;
    final dx = d.globalPosition.dx - _dragStartX;
    if (_fromPage == null && dx.abs() > 12) {
      final target = dx < 0 ? page + 1 : page - 1;
      if (target < 0 || target >= total) {
        _dragging = false;
        return;
      }
      _oldOffset = _scroll.hasClients ? _scroll.offset : 0;
      _fromPage = page;
      _flipNext = dx < 0;
      AppScope.read(context).setPage(book.id, target, total);
      final old = _scroll;
      _scroll = ScrollController();
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      _blockKeys.clear();
      flip.value = 0;
      setState(() {});
    }
    if (_fromPage != null) flip.value = (dx.abs() / (w * .9)).clamp(0, 1);
  }

  void _onDragEnd(DragEndDetails d) {
    if (!_dragging) return;
    _dragging = false;
    if (_fromPage == null) return;
    final v = d.velocity.pixelsPerSecond.dx.abs();
    if (flip.value > .3 || v > 600) {
      flip.duration = const Duration(milliseconds: 420);
      flip.forward();
      HapticFeedback.lightImpact();
      if (ttsOn) _restartTtsForPage();
    } else {
      // cancel: go back
      final back = _fromPage!;
      flip.duration = const Duration(milliseconds: 300);
      flip.reverse().then((_) {
        if (!mounted) return;
        AppScope.read(context).setPage(book.id, back, total);
        _scroll.dispose();
        _scroll = ScrollController(initialScrollOffset: _oldOffset);
        setState(() => _fromPage = null);
      });
    }
  }

  // ---------------------------------------------------------------- tts
  List<String> _ttsBlocks(int p) {
    if (p == 0) return ['${book.author}. ${book.title}.'];
    final ch = _ch(p);
    if (ch == null) return const [];
    return [ch.title, ...ch.blocks.map((b) => b.speakText)];
  }

  bool get _male => AppScope.read(context).rd.voice != 'f';

  void _buildUnits(int p) {
    final blocks = _ttsBlocks(p);
    _units = [
      for (var i = 0; i < blocks.length; i++)
        for (final c in splitForSpeech(blocks[i])) (i, c),
    ];
  }

  /// Voice + text actually sent to the speech engine for one chunk.
  (NeuralVoice, String, SpeechLang) _voiceFor(String text) {
    final lang = detectSpeechLang(text);
    final voice = lang == SpeechLang.en
        ? (_male ? NeuralVoice.enMale : NeuralVoice.enFemale)
        : (_male ? NeuralVoice.ruMale : NeuralVoice.ruFemale);
    return (voice, lang == SpeechLang.tg ? normalizeTajik(text) : text, lang);
  }

  /// Neural audio for unit [u] of page [p] (cached; null → use device TTS).
  Future<File?> _audioFor(int p, int u) {
    if (u >= _units.length) return Future.value(null);
    final (voice, text, _) = _voiceFor(_units[u].$2);
    final key = '$p|$u|${voice.id}';
    return _audio[key] ??= () async {
      try {
        final bytes = await NeuralTts.instance.synthesize(text, voice);
        final f = File('${(await getTemporaryDirectory()).path}/tts_${book.id.hashCode.abs()}_${key.hashCode.abs()}.mp3');
        await f.writeAsBytes(bytes, flush: true);
        return f;
      } catch (e) {
        debugPrint('Neural TTS unavailable, device voice used: $e');
        return null;
      }
    }();
  }

  Future<void> _startTts() async {
    _buildUnits(page);
    setState(() {
      ttsOn = true;
      ttsPaused = false;
    });
    _speakUnit(0);
  }

  void _restartTtsForPage() {
    _buildUnits(page);
    _unit = 0;
    ttsIdx = 0;
    if (!ttsPaused) _speakUnit(0);
  }

  Future<void> _speakUnit(int u) async {
    if (!mounted || chapters == null || !ttsOn) return;
    final gen = ++_ttsGen;
    await _player.stop();
    await _tts.stop();
    if (u >= _units.length) {
      if (page < total - 1) {
        _goto(page + 1, fromTts: true);
        _buildUnits(page);
        Future.delayed(const Duration(milliseconds: 450), () {
          if (gen == _ttsGen && ttsOn && !ttsPaused) _speakUnit(0);
        });
      } else {
        _stopTts();
      }
      return;
    }
    _unit = u;
    final para = _units[u].$1;
    if (para != ttsIdx || u == 0) {
      setState(() => ttsIdx = para);
      final key = _blockKeys[para - 1];
      if (key?.currentContext != null) {
        Scrollable.ensureVisible(key!.currentContext!, alignment: .3, duration: const Duration(milliseconds: 400));
      }
    }
    final p = page;
    final file = await _audioFor(p, u);
    // Pre-fetch the next chunks while this one plays → no pauses.
    _audioFor(p, u + 1);
    _audioFor(p, u + 2);
    if (gen != _ttsGen || !ttsOn || ttsPaused || !mounted) return;
    if (file != null) {
      _usingDevice = false;
      try {
        await _player.setFilePath(file.path);
        await _player.setSpeed(ttsRate);
        if (gen == _ttsGen && ttsOn && !ttsPaused) _player.play();
        if (mounted) setState(() {});
        return;
      } catch (e) {
        debugPrint('Audio playback failed: $e');
      }
    }
    // Fallback: device voice (flutter_tts).
    _usingDevice = true;
    if (mounted) setState(() {});
    final (_, text, lang) = _voiceFor(_units[u].$2);
    try {
      final want = lang == SpeechLang.en ? 'en-US' : 'ru-RU';
      final ok = await _tts.isLanguageAvailable(want);
      await _tts.setLanguage(ok == true ? want : 'en-US');
      await _tts.setSpeechRate(.5 * ttsRate);
      if (gen == _ttsGen && ttsOn && !ttsPaused) await _tts.speak(text);
    } catch (_) {
      if (mounted) toast(context, AppScope.read(context).t('ttsNA'), icon: Icons.info_outline_rounded);
      _stopTts();
    }
  }

  void _pauseTts() {
    _ttsGen++;
    _player.pause();
    _tts.stop();
    setState(() => ttsPaused = true);
  }

  void _resumeTts() {
    setState(() => ttsPaused = false);
    if (!_usingDevice && _player.processingState == ProcessingState.ready) {
      _ttsGen++;
      _player.play();
    } else {
      _speakUnit(_unit);
    }
  }

  /// Jump to the previous / next paragraph.
  void _skipParagraph(int dir) {
    if (_units.isEmpty) return;
    final target = (ttsIdx + dir).clamp(0, 1 << 20);
    final i = _units.indexWhere((x) => x.$1 >= target);
    ttsPaused = false;
    if (dir > 0 && i < 0) {
      _speakUnit(_units.length); // → next page
    } else {
      _speakUnit(i < 0 ? 0 : i);
    }
  }

  Future<void> _setRate(double r) async {
    setState(() => ttsRate = r);
    await _player.setSpeed(r);
    if (_usingDevice && ttsOn && !ttsPaused) {
      await _tts.setSpeechRate(.5 * r);
      _speakUnit(_unit);
    }
  }

  void _setVoice(String v) {
    final s = AppScope.read(context);
    if (s.rd.voice == v) return;
    s.rd.voice = v;
    s.save();
    _audio.clear();
    if (ttsOn && !ttsPaused) _speakUnit(_unit);
  }

  void _stopTts() {
    _ttsGen++;
    _player.stop();
    _tts.stop();
    if (mounted) setState(() => ttsOn = false);
  }

  // ---------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final rp = ReaderPal.all[s.rd.theme] ?? ReaderPal.all['oled']!;
    final overlay = rp.light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: rp.bg),
      child: Scaffold(
        backgroundColor: rp.bg,
        body: SafeArea(
          child: chapters == null ? _loading(s, rp) : _reader(s, rp),
        ),
      ),
    );
  }

  Widget _loading(AppState s, ReaderPal rp) {
    return Column(children: [
      _topBar(s, rp, showActions: false),
      Expanded(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              BookCover(book, width: 120),
              const SizedBox(height: 28),
              if (error == null) ...[
                SizedBox(
                  width: 180,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                        value: loadP != null && loadP! >= 0 ? loadP : null, minHeight: 4, color: kAmber, backgroundColor: rp.line),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                    loadP == null
                        ? s.t('loading')
                        : loadP! >= 0
                            ? '${s.t('loading')} ${(loadP! * 100).round()}%'
                            : '${s.t('loading')} ${fmtBytes((-loadP!).round(), s.ui)}',
                    style: sans(size: 13, color: rp.muted)),
              ] else ...[
                Icon(Icons.wifi_off_rounded, color: rp.muted, size: 28),
                const SizedBox(height: 10),
                Text(s.t('dlFail'), textAlign: TextAlign.center, style: sans(size: 14, color: rp.text)),
                const SizedBox(height: 16),
                Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
                  Btn(s.t('retry'), icon: Icons.refresh_rounded, small: true, onTap: _load),
                  if (book.iaId != null || book.webUrl != null)
                    Btn(s.t('readOnline'), icon: Icons.public_rounded, small: true, kind: BtnKind.ghost, onTap: () => openExternal(context, book.url)),
                ]),
              ],
            ]),
          ),
        ),
      ),
    ]);
  }

  Widget _topBar(AppState s, ReaderPal rp, {bool showActions = true}) {
    final p = chapters == null ? 0 : page;
    final marked = (s.bm[book.id] ?? const []).contains(p);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
      child: Row(children: [
        TextButton.icon(
          onPressed: () => Navigator.of(context).pop(),
          icon: Icon(Icons.chevron_left_rounded, color: rp.text, size: 20),
          label: Text(s.t('close'), style: sans(size: 14, w: FontWeight.w500, color: rp.text)),
          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
        ),
        Expanded(
          child: Column(children: [
            Text(book.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 13, w: FontWeight.w600, color: rp.text)),
            if (chapters != null)
              Text(s.t('pageOf', [p + 1, total]), style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: rp.muted)),
          ]),
        ),
        if (showActions) ...[
          IconButton(
            tooltip: s.t('contents'),
            onPressed: () => showTocSheet(context, book, chapters!, (i) => _goto(i)),
            icon: Icon(Icons.format_list_bulleted_rounded, color: rp.text, size: 21),
          ),
          IconButton(
            tooltip: s.t('bookmarks'),
            onPressed: () {
              final on = s.toggleBm(book.id, p);
              toast(context, on ? s.t('bmAdd') : s.t('bmRemove'), icon: Icons.bookmark_rounded);
            },
            icon: Icon(marked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded, color: marked ? kAmber : rp.text, size: 21),
          ),
        ] else
          const SizedBox(width: 96),
      ]),
    );
  }

  Widget _reader(AppState s, ReaderPal rp) {
    final p = page;
    final mins = _minsLeft(p);
    return Column(children: [
      _topBar(s, rp),
      Container(
        height: 2,
        color: rp.line,
        alignment: Alignment.centerLeft,
        child: AnimatedFractionallySizedBox(
          duration: const Duration(milliseconds: 350),
          widthFactor: (p + 1) / total,
          child: Container(color: kAmber),
        ),
      ),
      Expanded(
        child: GestureDetector(
          onHorizontalDragStart: _onDragStart,
          onHorizontalDragUpdate: _onDragUpdate,
          onHorizontalDragEnd: _onDragEnd,
          child: ClipRect(
            child: AnimatedBuilder(
              animation: flip,
              builder: (context, _) => _flipStack(s, rp, p),
            ),
          ),
        ),
      ),
      if (ttsOn) _ttsBar(s, rp, p),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: BoxDecoration(color: rp.bg, border: Border(top: BorderSide(color: rp.line))),
        child: Column(children: [
          Row(children: [
            _tool(rp, onTap: () => showAppearanceSheet(context), child: Text('Aa', style: serif(size: 15, color: rp.text))),
            const SizedBox(width: 8),
            _tool(rp,
                on: ttsOn,
                onTap: () => ttsOn ? _stopTts() : _startTts(),
                child: Row(children: [
                  Icon(Icons.headphones_rounded, size: 17, color: ttsOn ? const Color(0xFF17130A) : rp.text),
                  const SizedBox(width: 6),
                  Text(s.t('listen'), style: sans(size: 13, w: FontWeight.w600, color: ttsOn ? const Color(0xFF17130A) : rp.text)),
                ])),
            const Spacer(),
            Icon(Icons.schedule_rounded, size: 14, color: rp.muted),
            const SizedBox(width: 5),
            Text(s.t('minLeft', [mins]), style: sans(size: 12, color: rp.muted)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            _navBtn(rp, Icons.chevron_left_rounded, p > 0 ? () => _goto(p - 1) : null),
            Expanded(
              child: SliderTheme(
                data: SliderThemeData(
                  trackHeight: 4,
                  activeTrackColor: kAmber,
                  inactiveTrackColor: rp.line,
                  thumbColor: kAmber,
                  overlayShape: SliderComponentShape.noOverlay,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                ),
                child: Slider(
                  min: 0,
                  max: math.max(1, total - 1).toDouble(),
                  value: p.toDouble(),
                  onChanged: (v) => _goto(v.round(), animate: false),
                ),
              ),
            ),
            SizedBox(
              width: 46,
              child: Text('${p + 1}/$total',
                  textAlign: TextAlign.center, style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: rp.muted)),
            ),
            GestureDetector(
              onTap: p < total - 1 ? () => _goto(p + 1) : null,
              child: Opacity(
                opacity: p < total - 1 ? 1 : .35,
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(color: kAmber, borderRadius: BorderRadius.circular(11)),
                  child: Row(children: [
                    Text(s.t('next'), style: sans(size: 13, w: FontWeight.w600, color: const Color(0xFF17130A))),
                    const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFF17130A)),
                  ]),
                ),
              ),
            ),
          ]),
        ]),
      ),
    ]);
  }

  Widget _tool(ReaderPal rp, {required Widget child, VoidCallback? onTap, bool on = false}) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: on ? kAmber : rp.surface, borderRadius: BorderRadius.circular(10)),
          child: child,
        ),
      );

  Widget _navBtn(ReaderPal rp, IconData ic, VoidCallback? onTap) => GestureDetector(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? .35 : 1,
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(11), border: Border.all(color: rp.line)),
            child: Icon(ic, size: 18, color: rp.text),
          ),
        ),
      );

  int _minsLeft(int from) {
    var w = 0;
    for (var i = math.max(1, from); i <= (chapters?.length ?? 0); i++) {
      w += RegExp(r'\S+').allMatches(chapters![i - 1].plain).length;
    }
    if (partial && knownTotal != null && chapters!.isNotEmpty) {
      w = (w * knownTotal! / chapters!.length).round(); // estimate for the part still loading
    }
    return math.max(1, (w / 180).round());
  }

  /// Current page + (while flipping) a 3D leaf rotating around the spine.
  Widget _flipStack(AppState s, ReaderPal rp, int p) {
    final from = _fromPage;
    if (from == null) return _pageView(s, rp, p, _scroll, interactive: true);
    final t = flip.value;
    final shade = math.sin(t * math.pi); // 0 → 1 → 0
    if (_flipNext) {
      // leaf = old page turning away to the left, new page underneath
      final angle = -t * math.pi;
      return Stack(children: [
        _pageView(s, rp, p, _scroll, interactive: false),
        IgnorePointer(child: Container(color: Colors.black.withValues(alpha: .38 * shade))),
        if (angle > -math.pi / 2)
          Transform(
            alignment: Alignment.centerLeft,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0009)
              ..rotateY(angle),
            child: Stack(children: [
              Container(
                decoration: BoxDecoration(boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .35), blurRadius: 28, offset: const Offset(6, 0))]),
                child: _pageView(s, rp, from, ScrollController(initialScrollOffset: _oldOffset), interactive: false),
              ),
              IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [Colors.transparent, Colors.black.withValues(alpha: .28 * t * 2)], stops: const [.35, 1]),
                  ),
                ),
              ),
            ]),
          )
        else
          Transform(
            alignment: Alignment.centerLeft,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0009)
              ..rotateY(angle + math.pi),
            child: Container(decoration: BoxDecoration(gradient: LinearGradient(colors: [rp.surface, rp.bg]))),
          ),
      ]);
    }
    // previous: the new page swings back in from the left over the old one
    final angle = -(1 - t) * (100 * math.pi / 180);
    return Stack(children: [
      _pageView(s, rp, from, ScrollController(initialScrollOffset: _oldOffset), interactive: false),
      IgnorePointer(
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [Colors.black.withValues(alpha: .38 * shade), Colors.transparent], stops: const [0, .75]),
          ),
        ),
      ),
      Transform(
        alignment: Alignment.centerLeft,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0009)
          ..rotateY(angle),
        child: Stack(children: [
          Container(
            decoration: BoxDecoration(boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .35), blurRadius: 28, offset: const Offset(6, 0))]),
            child: _pageView(s, rp, p, _scroll, interactive: false),
          ),
          IgnorePointer(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [Colors.transparent, Colors.black.withValues(alpha: .28 * (1 - t))], stops: const [.35, 1]),
              ),
            ),
          ),
        ]),
      ),
    ]);
  }

  Widget _pageView(AppState s, ReaderPal rp, int p, ScrollController sc, {required bool interactive}) {
    final content = p == 0 ? _titlePage(s, rp) : _chapter(s, rp, p, interactive);
    return Container(
      color: rp.bg,
      child: SingleChildScrollView(
        controller: sc,
        physics: interactive ? const BouncingScrollPhysics() : const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 30),
        child: content,
      ),
    );
  }

  Widget _titlePage(AppState s, ReaderPal rp) {
    final h = MediaQuery.of(context).size.height * .62;
    return Container(
      constraints: BoxConstraints(minHeight: h),
      padding: const EdgeInsets.fromLTRB(16, 40, 16, 22),
      decoration: BoxDecoration(border: Border.all(color: rp.line), borderRadius: BorderRadius.circular(4)),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(border: Border.all(color: rp.line)),
        child: Column(children: [
          const SizedBox(height: 24),
          SizedBox(width: 60, height: 60, child: CustomPaint(painter: OrnamentPainter(book.orn, const Color(0xFFD9A441)))),
          const SizedBox(height: 22),
          Text(book.author.toUpperCase(), textAlign: TextAlign.center, style: sans(size: 12, color: rp.muted, spacing: 2.8)),
          const SizedBox(height: 14),
          Text(book.title, textAlign: TextAlign.center, style: serif(size: 28, w: FontWeight.w700, color: rp.text, height: 1.2)),
          const SizedBox(height: 18),
          Container(width: 60, height: 1, color: rp.text.withValues(alpha: .4)),
          if (book.year != 0) ...[
            const SizedBox(height: 16),
            Text(book.year > 0 ? '${book.year}' : '${-book.year} BC',
                style: TextStyle(fontFamily: 'monospace', fontSize: 14, color: rp.text, letterSpacing: 2.8)),
          ],
          if (book.translator != null) ...[
            const SizedBox(height: 12),
            Text(s.t('translatorV', [book.translator!]), textAlign: TextAlign.center, style: sans(size: 12, color: rp.muted)),
          ],
          SizedBox(height: h * .25),
          Text(s.t('archiveName').toUpperCase(), textAlign: TextAlign.center, style: sans(size: 11, color: rp.muted, spacing: 1.3)),
          const SizedBox(height: 5),
          Text(book.sourceName, style: TextStyle(fontFamily: 'monospace', fontSize: 10.5, color: rp.muted)),
        ]),
      ),
    );
  }

  TextStyle _textStyle(AppState s, ReaderPal rp) {
    final st = s.rd.font == 'sans'
        ? sans(size: s.rd.size.toDouble(), color: rp.text, height: s.rd.lh)
        : serif(size: s.rd.size.toDouble(), w: FontWeight.w400, color: rp.text, height: s.rd.lh);
    return st;
  }

  Widget _chapter(AppState s, ReaderPal rp, int p, bool interactive) {
    final ch = _ch(p);
    if (ch == null) {
      // This chapter is still downloading (the book opened from its first chapters).
      return SizedBox(
        height: MediaQuery.of(context).size.height * .5,
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5, color: kAmber)),
            const SizedBox(height: 14),
            Text(s.t('loading'), style: sans(size: 13, color: rp.muted)),
          ]),
        ),
      );
    }
    final hls = s.hl.where((h) => h.bid == book.id && h.page == p).toList();
    final ts = _textStyle(s, rp);
    final justify = s.rd.align == 'justify';
    if (interactive) {
      for (final r in _recognizers) {
        r.dispose();
      }
      _recognizers.clear();
    }
    final blocks = <Widget>[];
    for (var i = 0; i < ch.blocks.length; i++) {
      final b = ch.blocks[i];
      final speaking = interactive && ttsOn && ttsIdx == i + 1;
      final key = interactive ? (_blockKeys[i] ??= GlobalKey()) : null;
      Widget w;
      if (b.isVerse) {
        w = Column(children: [
          for (final (li, line) in b.v!.indexed)
            Text.rich(_spans(line, hls, interactive),
                textAlign: TextAlign.center, style: li == 0 ? ts : ts.copyWith(color: rp.text.withValues(alpha: .88))),
        ]);
      } else {
        w = Text.rich(
          TextSpan(children: [const TextSpan(text: ' '), _spans(b.p!, hls, interactive)]),
          textAlign: justify ? TextAlign.justify : TextAlign.left,
          style: ts,
        );
      }
      blocks.add(AnimatedContainer(
        key: key,
        duration: const Duration(milliseconds: 300),
        margin: EdgeInsets.only(bottom: s.rd.size * (b.isVerse ? 1.05 : .9)),
        decoration: BoxDecoration(
          color: speaking ? kAmber.withValues(alpha: .16) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          boxShadow: speaking ? [BoxShadow(color: kAmber.withValues(alpha: .16), spreadRadius: 6)] : null,
        ),
        child: w,
      ));
    }
    final isLast = p == total - 1;
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: Text(ch.kick.toUpperCase(),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 10.5, w: FontWeight.w600, color: rp.muted, spacing: 1.7)),
        ),
        Text(langName(book.lang).toUpperCase(), style: sans(size: 10.5, w: FontWeight.w600, color: rp.muted, spacing: 1.7)),
      ]),
      Container(
        margin: const EdgeInsets.only(top: 10, bottom: 18),
        padding: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: rp.line))),
        child: Text(ch.title,
            style: (s.rd.font == 'sans' ? sans(size: s.rd.size * 1.25, w: FontWeight.w700) : serif(size: s.rd.size * 1.25, w: FontWeight.w700))
                .copyWith(color: rp.text, height: 1.25)),
      ),
      ...blocks,
      if (isLast) ...[
        const SizedBox(height: 20),
        Center(child: SizedBox(width: 44, height: 44, child: CustomPaint(painter: OrnamentPainter(book.orn, const Color(0xFFD9A441))))),
        const SizedBox(height: 10),
        Center(child: Text(s.t('endBook'), style: serif(size: 16, style: FontStyle.italic, color: rp.muted))),
      ],
    ]);
    if (!interactive) return body;
    return SelectionArea(
      key: ValueKey('sel$_selKey$p'),
      onSelectionChanged: (c) => _sel = (c?.plainText ?? '').replaceAll(RegExp(r'\s+'), ' ').trim(),
      contextMenuBuilder: (context, st) {
        final sel = _sel;
        return AdaptiveTextSelectionToolbar.buttonItems(
          anchors: st.contextMenuAnchors,
          buttonItems: [
            for (final c in kHighlight.keys)
              ContextMenuButtonItem(
                label: '● ${{'amber': '1', 'rose': '2', 'teal': '3'}[c]}',
                onPressed: () {
                  st.hideToolbar();
                  _addHighlight(sel, c, p);
                },
              ),
            ContextMenuButtonItem(
              label: s.t('note'),
              onPressed: () {
                st.hideToolbar();
                _clearSel();
                showNoteSheet(context, bid: book.id, page: p, text: _clip(sel));
              },
            ),
            ContextMenuButtonItem(
              label: s.t('copy'),
              onPressed: () {
                st.hideToolbar();
                Clipboard.setData(ClipboardData(text: '${q1(s, sel)} — ${book.author}, ${q1(s, book.title)}'));
                _clearSel();
                toast(context, s.t('copied'), icon: Icons.copy_rounded);
              },
            ),
            ContextMenuButtonItem(
              label: s.t('share'),
              onPressed: () {
                st.hideToolbar();
                _clearSel();
                SharePlus.instance.share(ShareParams(text: '${q1(s, sel)} — ${book.author}, ${q1(s, book.title)}'));
              },
            ),
          ],
        );
      },
      child: body,
    );
  }

  String _clip(String t) => t.length > 600 ? t.substring(0, 600) : t;

  void _clearSel() => setState(() {
        _sel = '';
        _selKey++;
      });

  void _addHighlight(String text, String color, int p) {
    final s = AppScope.read(context);
    if (text.length < 2) return;
    s.hl.add(Highlight(
      id: 'h${DateTime.now().millisecondsSinceEpoch}',
      bid: book.id,
      page: p,
      text: _clip(text),
      color: color,
      note: '',
      ts: DateTime.now().millisecondsSinceEpoch,
    ));
    s.save();
    _clearSel();
    toast(context, s.t('hlSaved'), icon: Icons.border_color_rounded);
  }

  /// Text with saved highlights painted in (first occurrence of each).
  InlineSpan _spans(String text, List<Highlight> hls, bool interactive) {
    final ranges = <(int, int, Highlight)>[];
    for (final h in hls) {
      final i = text.indexOf(h.text);
      if (i >= 0) ranges.add((i, i + h.text.length, h));
    }
    if (ranges.isEmpty) return TextSpan(text: text);
    ranges.sort((a, b) => a.$1.compareTo(b.$1));
    final out = <InlineSpan>[];
    var pos = 0;
    for (final r in ranges) {
      if (r.$1 < pos) continue;
      out.add(TextSpan(text: text.substring(pos, r.$1)));
      TapGestureRecognizer? rec;
      if (interactive) {
        rec = TapGestureRecognizer()
          ..onTap = () => showNoteSheet(context, bid: book.id, page: r.$3.page, text: r.$3.text, existing: r.$3);
        _recognizers.add(rec);
      }
      out.add(TextSpan(
        text: text.substring(r.$1, r.$2),
        recognizer: rec,
        style: TextStyle(
          backgroundColor: (kHighlight[r.$3.color] ?? kAmber).withValues(alpha: .34),
          decoration: r.$3.note.isNotEmpty ? TextDecoration.underline : null,
          decorationStyle: TextDecorationStyle.dotted,
        ),
      ));
      pos = r.$2;
    }
    out.add(TextSpan(text: text.substring(pos)));
    return TextSpan(children: out);
  }

  Widget _ttsBar(AppState s, ReaderPal rp, int p) {
    final cnt = _ttsBlocks(p).length;
    Widget round(IconData ic, VoidCallback onTap, {bool big = false}) => GestureDetector(
          onTap: onTap,
          child: Container(
            width: big ? 44 : 36,
            height: big ? 44 : 36,
            decoration: BoxDecoration(color: big ? kAmber : rp.bg, shape: BoxShape.circle, border: big ? null : Border.all(color: rp.line)),
            child: Icon(ic, size: big ? 24 : 20, color: big ? const Color(0xFF17130A) : rp.text),
          ),
        );
    Widget chip(String label, bool on, VoidCallback onTap) => GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? kAmber : rp.bg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: on ? kAmber : rp.line),
            ),
            child: Text(label, style: sans(size: 12, w: FontWeight.w600, color: on ? const Color(0xFF17130A) : rp.text)),
          ),
        );
    final voice = s.rd.voice == 'f' ? 'f' : 'm';
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(color: rp.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: rp.line)),
      child: Column(children: [
        Row(children: [
          round(Icons.skip_previous_rounded, () => _skipParagraph(-1)),
          const SizedBox(width: 8),
          round(ttsPaused ? Icons.play_arrow_rounded : Icons.pause_rounded, () => ttsPaused ? _resumeTts() : _pauseTts(), big: true),
          const SizedBox(width: 8),
          round(Icons.skip_next_rounded, () => _skipParagraph(1)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text(s.t('readingAloud'),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 13, w: FontWeight.w600, color: rp.text)),
                ),
                if (!ttsPaused) const Padding(padding: EdgeInsets.only(left: 8), child: _Wave()),
              ]),
              Text('${s.t('paragraph')} ${math.min(ttsIdx + 1, cnt)} / $cnt · ${_usingDevice ? s.t('voiceDevice') : s.t('voiceNeural')}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 11, color: rp.muted)),
            ]),
          ),
          IconButton(onPressed: _stopTts, icon: Icon(Icons.close_rounded, size: 18, color: rp.text)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          chip(s.t('voiceMale'), voice == 'm', () => _setVoice('m')),
          const SizedBox(width: 6),
          chip(s.t('voiceFemale'), voice == 'f', () => _setVoice('f')),
          const Spacer(),
          for (final r in const [0.8, 1.0, 1.2, 1.5]) ...[
            chip('${r}x'.replaceAll('.0x', '.0x'), ttsRate == r, () => _setRate(r)),
            if (r != 1.5) const SizedBox(width: 4),
          ],
        ]),
      ]),
    );
  }
}

class _Wave extends StatefulWidget {
  const _Wave();
  @override
  State<_Wave> createState() => _WaveState();
}

class _WaveState extends State<_Wave> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: c,
        builder: (_, _) => Row(children: [
          for (var i = 0; i < 4; i++)
            Container(
              width: 2.5,
              height: 12 * (.3 + .7 * (.5 + .5 * math.sin((c.value - i * .15) * math.pi * 2)).abs()),
              margin: const EdgeInsets.only(right: 2),
              decoration: BoxDecoration(color: kAmber, borderRadius: BorderRadius.circular(2)),
            ),
        ]),
      );
}
