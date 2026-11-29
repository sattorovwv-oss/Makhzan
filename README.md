# Махзан — Makhzan

Flutter-приложение: библиотека лучших и редких книг на тоҷикӣ, русском и English.

- 3D-читалка (открытие книги, перелистывание), темы Тёмная / Сепия / Светлая, закладки, цитаты, озвучка
- Каталог: Supabase (редкие книги) + классика Project Gutenberg и Lib.ru + Gutendex + Open Library / Internet Archive
- Вход через Google (Supabase Auth), профиль `profiles`, Pro-подписка (Google Play Billing)

## Сборка
APK собирается автоматически через GitHub Actions (вкладка **Actions** → *Build APK*) при каждом push в `main`.
Готовый файл — во вкладке **Releases** или в артефакте `makhzan-apk`.

Локально: `flutter pub get && flutter build apk --release`

## Настройка бэкенда
- `supabase/schema.sql` — таблицы и RLS
- `supabase/functions/tts` — нейроозвучка (ElevenLabs + кэш в Storage `tts-cache`):
  `supabase secrets set ELEVENLABS_API_KEY=...` и `supabase functions deploy tts --no-verify-jwt`
