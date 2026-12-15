# Dialogen — Aplikasi Mobile

Aplikasi Android permainan kuis multiplayer real-time untuk bahasa daerah Indonesia: Jawa, Sunda, Minangkabau, Bali, dan Bugis.

Backend: [dialogen-backend](https://github.com/faridardynugroho-cloud/dialogen-backend)

## Tentang

Pemain membuat atau masuk ke ruangan dengan kode, berkumpul di lobby, lalu menjawab soal pilihan ganda bahasa daerah dalam waktu terbatas. Peringkat berubah langsung selama permainan. Tidak perlu membuat akun.

Dikerjakan sendiri, dari desain antarmuka, logika permainan, sampai efek suara dan animasi.

## Fitur

- Buat ruangan atau gabung dengan kode, tanpa registrasi
- Pilihan bahasa, batas waktu per soal, dan jumlah pemain
- Lobby dengan chat real-time dan daftar pemain
- Kick pemain oleh host
- Soal tersinkron di semua perangkat
- Animasi perubahan peringkat dan skor akhir
- Efek suara dan musik latar dengan kontrol siklus hidup aplikasi
- Penyambungan ulang otomatis bila koneksi terputus
- Halaman pengaturan dengan tautan kebijakan privasi, syarat, dan feedback
- Iklan lewat Google AdMob (banner, native, dan interstitial)

## Struktur Kode

```
lib/
├── config/      alamat server dan kunci aplikasi
├── screens/     home, create room, join room, lobby, game, final score, settings
├── services/    API, WebSocket, chat, audio, UUID, iklan
├── widgets/     chat dan widget iklan
└── utils/       tema dan router
```

**Catatan teknis**
- `WebSocketService` berupa singleton dengan `connect()` yang idempoten. Koneksi tetap hidup saat pindah layar (Lobby, Game, Final Score) dan membagikan event lewat broadcast stream.
- Keep-alive berkala dan penjadwalan ulang koneksi menjaga ruangan tetap sinkron saat sinyal tidak stabil.
- `AudioService` menangani musik latar dan efek suara, termasuk jeda otomatis saat aplikasi masuk latar belakang.
- Model data bersama (`quiz_models.dart`) menjadi kontrak antara layar game dan skor akhir.

## Teknologi

Flutter, Dart, `web_socket_channel`, `http`, `just_audio`, `shared_preferences`, `google_mobile_ads`

## Menjalankan Project

Kebutuhan: Flutter SDK (Dart ^3.11) dan backend yang sudah berjalan.

```bash
git clone https://github.com/faridardynugroho-cloud/dialogen_frontend.git
cd dialogen_frontend
flutter pub get
```

Atur alamat server di `lib/config/app_config.dart`:

```dart
static const String websiteUrl = 'http://<alamat-server>';
static const String wsHost = '<alamat-server>';
static const String reverbAppKey = '<REVERB_APP_KEY>';
```

Untuk emulator Android yang menjalankan backend di komputer lokal, pakai `10.0.2.2`.

```bash
flutter run
```

Build rilis:

```bash
flutter build appbundle
```

## Tampilan

<!-- Simpan screenshot di docs/screenshots/, lalu hapus tanda komentar ini
<img src="docs/screenshots/home.png" width="200"> <img src="docs/screenshots/lobby.png" width="200"> <img src="docs/screenshots/game.png" width="200"> <img src="docs/screenshots/skor.png" width="200">
-->

## Rencana Pengembangan

- Chat suara antar pemain
- Konfigurasi alamat server lewat `--dart-define`, bukan hardcode
- Koneksi terenkripsi (HTTPS dan WSS)

## Kontak

[ISI nama lengkap] — [ISI email] — [ISI LinkedIn]