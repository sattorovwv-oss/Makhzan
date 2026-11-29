import 'package:flutter_test/flutter_test.dart';
import 'package:makhzan/data/neural_tts.dart';

void main() {
  test('language detection', () {
    expect(detectSpeechLang('It is a truth universally acknowledged.'), SpeechLang.en);
    expect(detectSpeechLang('В начале июля, в чрезвычайно жаркое время.'), SpeechLang.ru);
    expect(detectSpeechLang('Бӯи ҷӯи Мӯлиён ояд ҳаме.'), SpeechLang.tg);
    expect(detectSpeechLang('Он сказал: «Eh bien, mon prince» и ушёл домой спать.'), SpeechLang.ru);
  });

  test('Tajik normalisation is audio-only and keeps case', () {
    expect(normalizeTajik('Бӯи ҷӯи Мӯлиён ояд ҳаме'), 'Буи джуи Мулиён ояд хаме');
    expect(normalizeTajik('Ғ Қ Ҳ Ҷ Ӯ Ӣ ғ қ ҳ ҷ ӯ ӣ'), 'Г К Х Дж У И г к х дж у и');
  });

  test('long paragraphs are split into sentence chunks', () {
    final p = List.generate(40, (i) => 'Это предложение номер $i, оно довольно длинное.').join(' ');
    final chunks = splitForSpeech(p);
    expect(chunks.length, greaterThan(1));
    expect(chunks.every((c) => c.length <= 420), isTrue);
    expect(chunks.join(' ').replaceAll(' ', ''), p.replaceAll(' ', ''));
  });
}
