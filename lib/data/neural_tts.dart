import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config.dart';

/// Neural voices offered in the reader.
class NeuralVoice {
  final String id; // short name, e.g. ru-RU-DmitryNeural
  final String locale; // ru-RU
  const NeuralVoice(this.id, this.locale);

  String get longName => 'Microsoft Server Speech Text to Speech Voice ($locale, ${id.substring(locale.length + 1)})';

  static const ruMale = NeuralVoice('ru-RU-DmitryNeural', 'ru-RU');
  static const ruFemale = NeuralVoice('ru-RU-SvetlanaNeural', 'ru-RU');
  static const enMale = NeuralVoice('en-US-AndrewNeural', 'en-US');
  static const enFemale = NeuralVoice('en-US-AriaNeural', 'en-US');
}

/// Language mode of a passage for speech.
enum SpeechLang { ru, en, tg }

final _tajik = RegExp('[ғӣқӯҳҷҒӢҚӮҲҶ]');
final _latin = RegExp('[A-Za-z]');
final _cyr = RegExp('[А-Яа-яЁё]');

/// Auto-detects the language of a passage:
///  * Tajik letters → Tajik mode (Russian voice + phonetic normalisation)
///  * mostly Latin → English
///  * otherwise → Russian
SpeechLang detectSpeechLang(String text) {
  if (_tajik.hasMatch(text)) return SpeechLang.tg;
  final lat = _latin.allMatches(text).length;
  final cyr = _cyr.allMatches(text).length;
  return lat > cyr ? SpeechLang.en : SpeechLang.ru;
}

/// Phonetic normalisation of Tajik for a Russian voice — audio only, the
/// text on screen is never changed.
String normalizeTajik(String t) {
  const m = {
    'ғ': 'г', 'Ғ': 'Г',
    'қ': 'к', 'Қ': 'К',
    'ҳ': 'х', 'Ҳ': 'Х',
    'ҷ': 'дж', 'Ҷ': 'Дж',
    'ӯ': 'у', 'Ӯ': 'У',
    'ӣ': 'и', 'Ӣ': 'И',
  };
  final sb = StringBuffer();
  for (final ch in t.split('')) {
    sb.write(m[ch] ?? ch);
  }
  return sb.toString();
}

/// Splits a paragraph into speech chunks (whole sentences, ≤ [max] chars) so
/// the first audio is ready in about a second and long paragraphs never hit
/// the service's size limit.
List<String> splitForSpeech(String text, {int max = 420}) {
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.length <= max) return text.isEmpty ? const [] : [text];
  final sentences = RegExp(r'[^.!?…;]+[.!?…;]+["»”’)]*\s*|[^.!?…;]+$').allMatches(text).map((m) => m[0]!.trim()).where((s) => s.isNotEmpty);
  final out = <String>[];
  var cur = '';
  for (var s in sentences) {
    while (s.length > max) {
      // extremely long sentence: cut at a comma / space
      var cut = s.lastIndexOf(RegExp(r'[,:—] '), max);
      if (cut < max ~/ 2) cut = s.lastIndexOf(' ', max);
      if (cut <= 0) cut = max;
      if (cur.isNotEmpty) {
        out.add(cur);
        cur = '';
      }
      out.add(s.substring(0, cut + 1).trim());
      s = s.substring(cut + 1).trim();
    }
    if (cur.isEmpty) {
      cur = s;
    } else if (cur.length + 1 + s.length <= max) {
      cur = '$cur $s';
    } else {
      out.add(cur);
      cur = s;
    }
  }
  if (cur.isNotEmpty) out.add(cur);
  return out;
}

/// Neural speech through the official Microsoft Azure Speech service, called
/// via the Supabase Edge Function `tts` (supabase/functions/tts) so the Azure
/// key never ships inside the app. Returns MP3 bytes for one chunk of text.
/// When the function is not deployed / offline, callers fall back to the
/// device TTS (flutter_tts).
class NeuralTts {
  NeuralTts._();
  static final NeuralTts instance = NeuralTts._();

  /// After a failure the service is skipped for a while (device TTS is used).
  DateTime? _downUntil;
  bool get available => _downUntil == null || DateTime.now().isAfter(_downUntil!);

  Future<Uint8List> synthesize(String text, NeuralVoice voice, {Duration timeout = const Duration(seconds: 8)}) async {
    if (!available) throw const SocketException('neural tts temporarily disabled');
    try {
      final r = await http
          .post(
            Uri.parse('${AppConfig.supabaseUrl}/functions/v1/${AppConfig.ttsFunction}'),
            headers: {
              'apikey': AppConfig.supabaseAnonKey,
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'text': text, 'voice': voice.id}),
          )
          .timeout(timeout);
      final ct = r.headers['content-type'] ?? '';
      if (r.statusCode != 200 || !ct.contains('audio') || r.bodyBytes.length < 200) {
        throw HttpException('tts ${r.statusCode} $ct');
      }
      return r.bodyBytes;
    } catch (e) {
      _downUntil = DateTime.now().add(const Duration(minutes: 2));
      rethrow;
    }
  }
}
