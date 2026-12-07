# Language Teacher (`language-teacher`)

> **TR:** Speechmatics Batch STT + Gemini Teacher + Hive tabanlı aralıklı tekrar (SRS) ile Android-öncelikli dil öğrenme uygulaması. `hic000/speechmatics-academy` (EveryVoice) Flutter uygulamasından izole edilerek geliştirilmektedir.
>
> **EN:** Android-first language learning Flutter app powered by Speechmatics Batch STT, Gemini structured teaching, and Hive-backed Spaced Repetition (SRS). Isolated from the EveryVoice Flutter app in `hic000/speechmatics-academy`.

---

## Mimari & Özellikler / Architecture & Features

- **Speech-to-Text (STT):** Speechmatics Batch API (`app/lib/data/speechmatics_client.dart`) + Realtime WebSocket (`app/lib/data/realtime_stt_io.dart`) for live voice questions
- **Translation & Teacher Engine:** Gemini API (`app/lib/data/gemini_translate_client.dart`, Faz 1'de structured JSON `teacher_service.dart` ile genişletilecek)
- **Local Persistence:** Hive CE (`hive_ce` / `hive_ce_flutter`) + `flutter_secure_storage` ile API anahtarı saklama
- **CI/CD (GitHub Actions):** Her `main` push/PR veya manuel tetiklemede `.github/workflows/build-apk.yml` üzerinden `flutter analyze`, `flutter test` ve release APK (`language-teacher.apk`) üretilir.

Detaylı yol haritası için: [docs/ROADMAP.md](docs/ROADMAP.md)

---

## Proje Yapısı / Repository Structure

```text
language-teacher/
├── app/                          # Flutter uygulaması (Android-first)
│   ├── lib/                      # Dart kaynak kodları
│   ├── test/                     # Birim testleri ve fixture'lar
│   ├── android/                  # Android yapılandırması (com.language_teacher.app)
│   └── pubspec.yaml              # Paket: language_teacher (0.1.0+1)
├── docs/
│   └── ROADMAP.md                # Faz 0–5 geliştirme yol haritası
├── .github/workflows/
│   └── build-apk.yml             # GitHub Actions: analyze, test & release APK
├── .env.example                  # Örnek ortam değişkenleri
├── LICENSE                       # MIT
└── README.md
```

---

## Kurulum & APK Build / Setup & APK Build

### 1) GitHub Actions ile APK Alma (Yerel Flutter Kurulumu Gerektirmez)

1. Bu repoyu GitHub'a pushlayın.
2. GitHub'da **Actions → Build Flutter APK** iş akışını açın (her `main` push'unda otomatik çalışır veya **Run workflow** ile manuel başlatılabilir).
3. İş akışı tamamlandığında **Artifacts** bölümünden `language-teacher-apk` (`language-teacher.apk`) dosyasını indirin.

### 2) API Anahtarları / API Keys

Uygulama cihazda `.env` dosyası okumaz. Anahtarları iki yoldan verebilirsiniz:
- **Önerilen:** Uygulama içinde **Settings → API Access** ekranından girin (`flutter_secure_storage` ile cihazda saklanır).
- **Build-time:** `--dart-define=SM_API_KEY=...` ile derleyin.

Örnek anahtar listesi için [.env.example](.env.example) dosyasına bakın.

### 3) Yerel Geliştirme (Opsiyonel / Local Development)

> Yerel geliştirme için Flutter 3.44+ / Dart 3.12+ gerekir (bkz. `app/pubspec.lock`).
> Windows'ta APK derlemesi için proje yolunda ASCII dışı karakter olmamalıdır (`flutter build apk` AOT adımı `Masaüstü` gibi yollarda başarısız olur) — ASCII bir junction/worktree kullanın.
> On Windows, keep the project path ASCII-only for APK builds (the AOT step fails under paths like `Masaüstü`) — use an ASCII junction/worktree.

```bash
cd app
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

---

## Lisans / License

[MIT](LICENSE)
