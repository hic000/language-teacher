# Dil Edinme Hocası — YOL HARİTASI (Roadmap)

> **Proje adı:** `language-teacher`
> **Tezler:** `hic000/speechmatics-academy`'den (EveryVoice Flutter app) → AI Edge "XR Language Teacher" deseni → cloud STT (Speechmatics, ücretsiz kredi) + hybrid teacher model (Gemini) + cihaz-içi UI/SRS
> **Mevcut temel:** Android-first Flutter app (EveryVoice), Speechmatics Batch STT + Gemini translation/teaching, Hive tabanlı geçmiş
> **Prensip:** Sıfırdan yazmayacağız — hazır repodan al, parçala-özetle-genişlet

---

## 1. AMAÇ VE BAŞARI KRİTERLERİ

**Kullanıcı hikayesi:**
1. Kullanıcı nesneye/menüye veya bir görüntüye bakıyor, ya da sesli/metinli soru soruyor.
2. App → Speechmatics batch transcribe → transcript.
3. Gemini "teacher" → structured JSON yanıt (çeviri + açıklama + vocabulary + example sentences + pronunciation markers).
4. TTS → kullanıcıya seslendirir (hedef dil + ana dil).
5. Vocabulary kartları → Hive'a kaydedilir → SRS (aralıklı tekrar) ile tekrarlanır.
6. History + streak + review istatistikleri.

**Başarı kriterleri:**
- Bir kişi 10 dakikalık oturumda ≥8 yeni vocabulary öğrenir (basit SM-2/Leitner).
- Tüm ses/kelime akışları Android APK'da çalışır; XR-style camera mode desteklenir.
- APK build GitHub Actions CI ile çalışır (`.github/workflows/build-apk.yml`).
- Gereksiz token/credit tüketimi olmaz — cache + batching.

---

## 2. REFERANS KAYNAKLAR

| Kaynak | Kullanım |
|--------|----------|
| `hic000/speechmatics-academy` (The fork) | **Ana temel** — EveryVoice Flutter app, API pattern'leri, `build-apk.yml` CI, Hive tabanlı geçmiş |
| `google-ai-edge/gallery` — XR Language Teacher | **Desenler** — structured output + code-switching TTS + vocabulary card + camera-aware mode |
| `speechmatics/speechmatics-academy` (upstream) | Örnek şablonlar (09 Flutter, 05 translate) — referans |

> AI Edge'i **port etmiyoruz** — yalnızca UX + akış desenleri alıyoruz.

---

## 3. REPO YAPISI

```text
language-teacher/
├── app/                          # Flutter app (EveryVoice'ten türetildi)
│   ├── lib/
│   │   ├── data/                 # speechmatics_client, gemini_translate_client, api_keys, ...
│   │   ├── screens/              # home, recording, upload, transcription, settings, history, ...
│   │   ├── state/                # provider(s)
│   │   ├── models/
│   │   ├── widgets/
│   │   ├── theme/
│   │   ├── routes.dart
│   │   ├── main.dart
│   │   └── app_config.dart
│   ├── pubspec.yaml              # paket adı: language_teacher, version 0.1.0+1
│   ├── android/                  # Android native config (com.language_teacher.app)
│   └── ios/                      # (v1'de minimum)
├── docs/
│   └── ROADMAP.md                # bu dosya
├── .github/workflows/build-apk.yml
├── .env.example
├── README.md
├── LICENSE
└── .gitignore
```

---

## 4. MİMARİ KARARLAR (Hybrid)

| Bileşen | v1 (cloud) | v2 (opsiyonel, tekrar kullanılabilir mimari) |
|---------|------------|------------------------------------------------|
| STT (sesli soru) | **Speechmatics Batch** (ücretsiz kredi, mevcut client) | On-device ML Kit ASR (Android-native, Faz 6) |
| Çeviri / Teach / Vocabulary | **Gemini** (flash/flash-lite, structured output) | LiteRT-LM + Gemma (AI Edge deseni) |
| TTS (cevap okumak) | Speechmatics TTS veya sistem TTS fallback | ML Kit / on-device TTS (Android-native) |
| Görsel "ne bu?" | Gemini Vision (model Settings'ten seçilir) | On-device multimodal (Faz 6) |
| Vocabulary DB | Hive + SRS | aynı |
| UI | Flutter (Android-first) | aynı |

---

## 5. PHASE 0 — TEMEL İZOLASYON

**Hedef:** Fork'u temizleyip, kendi reposunu kurup, GitHub Actions CI ile APK build etmek.

- [x] **0.1 / 0.2** `hic000/speechmatics-academy` klonlandı, `origin` → `upstream` olarak ayrıldı, Flutter uygulaması `app/` altına taşındı (`language_teacher`, `com.language_teacher.app`)
- [x] **0.3** Academy Python/JS örnekleri ve gereksiz CI dosyaları temizlendi (`basics/`, `integrations/`, `use-cases/`, `guides/`, `community/`, `logos/`)
- [x] **0.4** `.github/workflows/build-apk.yml` `app/` dizinine göre güncellendi (`flutter analyze`, `flutter test`, `flutter build apk --release`, artifact: `language-teacher.apk`)
- [x] **0.5** `app/pubspec.yaml` (`language_teacher`, `0.1.0+1`) güncellendi ve kullanılmayan `cupertino_icons` kaldırıldı
- [x] **0.6** `.env.example` eklendi (`SPEECHMATICS_API_KEY`, `SM_API_KEY`, `GEMINI_API_KEY`)
- [x] **0.7** `README.md` (TR/EN) ve `docs/ROADMAP.md` yazıldı
- [x] **0.8** Yeni GitHub reposuna (`hic000/language-teacher`) push edilmesi
- [x] **0.9** GitHub Actions `Build Flutter APK` workflow'unun CI'da başarıyla geçmesi

---

## 6. PHASE 1 — TEACHER MODE (Tamamlanan + Kalanlar)

**Hedef:** "Teacher" ekranı canlı — record/text → transcribe → Gemini teacher → structured JSON → vocabulary cards

- [x] `lib/models/vocabulary_card.dart` + `lib/models/teacher_response.dart`
- [x] `lib/state/teacher_state.dart` (metin sorusu + Speechmatics sesli soru akışı)
- [x] `lib/screens/teacher_screen.dart` (dil seçimi, mikrofonla sesli soru, inline Gemini key girişi)
- [x] `lib/data/teacher_service.dart` (Gemini structured JSON)
- [x] `lib/widgets/vocabulary_card_widget.dart`
- [x] TTS playback (sistem TTS / Speechmatics TTS)
- [x] Canlı sesli soru: Speechmatics Realtime WebSocket + kısmi (partial) transkript, kesintide Batch kayda geri dönüş

---

## 7. PHASE 2 — VOCABULARY BANK + SRS

**Hedef:** Kartlar → kelime bankası + review ekranı → Leitner SRS (`vocabulary`, `study_stats` Hive box'ları)

- [x] `lib/state/vocabulary_store.dart` (`vocabulary` box + Leitner 0–5 seviyeleri)
- [x] `lib/state/study_stats_store.dart` (`study_stats` box — günlük seri, bugün tekrar/öğrenilen)
- [x] `lib/screens/vocabulary_bank_screen.dart` (arama, filtreleme, silme/geri al, istatistikler)
- [x] `lib/screens/review_screen.dart` (flashcard oturumu, bilmediklerini tekrar et)

| Seviye | Gecikme |
|--------|---------|
| 0 | 5 dakika |
| 1 | 1 gün |
| 2 | 3 gün |
| 3 | 7 gün |
| 4 | 14 gün |
| 5 | 30 gün (mastered) |

---

## 8. PHASE 3 — XR-STYLE CAMERA MODE (5-8 gün)

- [x] `camera` paketi + Gemini Vision (model Settings'ten seçilir)
- [x] Akış: Kamera aç → Nesne/menü çek → "What is that?" (sesli/yazılı) → Gemini Vision structured output → TTS + vocabulary kartı

---

## 9. PHASE 4 — REVIEW + OPTİMİZASYON + KULLANIM (3-5 gün)

- [x] Hata yönetimi & çevrimdışı için anlaşılır mesaj
- [x] Streak / daily goal
- [x] History export/share
- [x] Teacher oturumlarının geçmişe yazılması (History → Teacher sekmesi gibi görünür)

---

## 10. PHASE 5 — CI & RELEASE (3-4 gün)

- [x] `flutter analyze` zero warnings
- [x] `flutter test` (birim testleri CI'da çalışıyor)
- [x] GitHub Actions ile otomatik APK + SHA-256 artifact

---

## 11. AÇIK KARARLAR

1. **Hedef / ana dil çifti:** ✅ Teacher ekranından 56 dil arasından seçilir ve cihazda kalıcı saklanır (varsayılan Türkçe → İngilizce)
2. **iOS desteği:** v1 Android-only (önerilen)
3. **Offline kapsamı:** v1 cloud-first + Hive cache, offline SRS
4. **On-device ML Kit ASR:** v1 sonrası (Faz 6)
