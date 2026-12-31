<div align="center">

<img src="assets/ragadl-logo.png" width="140" height="140" style="border-radius: 28px;" />

# RagaDL: Gallery Downloader

### A fast, lightweight Flutter utility for scraping, downloading, and managing image galleries via paste-link.

[![GitHub release](https://img.shields.io/github/v/release/DevSon1024/ragadl-app?label=Release&logo=github&color=blue)](https://github.com/DevSon1024/ragadl-app/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/DevSon1024/ragadl-app/total?logo=github&color=green)](https://github.com/DevSon1024/ragadl-app/releases)
[![License: MIT](https://img.shields.io/github/license/DevSon1024/ragadl-app?color=orange)](LICENSE)

</div>

---

> [!NOTE]
> **Looking for the legacy celebrity browser?** The legacy version featuring the 5,000+ celebrity directory, pre-packaged StarZone database, and latest feed browsing has been archived and is permanently preserved on the [`oldyGoldy`](https://github.com/DevSon1024/ragadl-app/tree/oldyGoldy) branch.

---

> ## Screenshots

<div align="center">
<img src="screenshots/downloaderPage.jpg" width="30%" style="margin: 4px; border-radius: 8px;" />
<img src="screenshots/downloadsPage.jpg" width="30%" style="margin: 4px; border-radius: 8px;" />
<img src="screenshots/historyPage.jpg" width="30%" style="margin: 4px; border-radius: 8px;" />
<img src="screenshots/linkHistoryPage.jpg" width="30%" style="margin: 4px; border-radius: 8px;" />
</div>

---

> ## Supported Portals

RagaDL utilizes a strategy-based scraping engine. The parser automatically cleans markup patterns and extracts source images from the supported portals:

- **Ragalahari (`ragalahari.com`, `m.ragalahari.com`)** &mdash; Accesses public gallery listings and resolves full high-resolution image sets.
- **Idlebrain (`idlebrain.com`)** &mdash; Filters out promotional layouts and strips thumbnail prefixes to retrieve clean original source files.
- **Behindwoods (`behindwoods.com`)** &mdash; Supports large cinema galleries with a batch range selector (`Start Image` to `End Image`) to crawl and download in custom slices.
- **HamaraPhotos (`hamaraphotos.com`)** &mdash; Scrapes high-resolution event and celebrity albums with noise and ad filtering.
- **TeluguOne (`teluguone.com`)** &mdash; Parses public photo albums and resolves high-definition gallery assets.
- **ImgBB (`ibb.co`)** &mdash; Extracts direct image links from shared ImgBB galleries.

---

> ## Key Features

- **Smart Paste-Link Downloader** &mdash; Paste a gallery link from any supported portal. The scraper detects the domain, crawls images via background isolates, and displays a responsive interactive preview grid.
- **Controlled Batch Downloading** &mdash; Queues downloads via background worker isolates using a connection-pooled HTTP client with support for pausing, resuming, and cancelling downloads.
- **Range-Bound Fetching** &mdash; Custom start/end range selectors for massive Behindwoods galleries, allowing efficient data usage.
- **Download Manager & Notifications** &mdash; Real-time task tracking with rich background progress notifications and cancellation controls.
- **Link History & Local Gallery** &mdash; Stores previously pasted links and downloaded albums locally with search, sorting, and an integrated recycle bin.
- **Material 3 Customization** &mdash; Sleek dark and light themes with dynamic seed-based color generation adapting across the entire UI.
- **Storage & Backup Controls** &mdash; Manage app storage, clear cache, and export/import link history and app settings.

---

> ## Architecture & Technical Highlights

- **State Management & Lifecycle** &mdash; Built on **Riverpod** for reactive, compile-safe state caching with `autoDispose` controllers to clean up memory and isolates when leaving pages.
- **Background Concurrency** &mdash; Scrapers and downloads run on dedicated **Dart Isolates** to completely offload HTML parsing and file I/O from the UI thread.
- **Connection Pooling** &mdash; Reusable singleton **Dio** client with persistent SSL handshakes and configurable timeouts.
- **Render Optimizations** &mdash; Uses `RepaintBoundary` wrappers on high-frequency scroll grids and lazy-loads zoom/gesture controllers.

---

> ## How to Run Locally

1. Make sure you have the [Flutter SDK](https://docs.flutter.dev/get-started/install) installed.
2. Clone the repository:
   ```bash
   git clone https://github.com/DevSon1024/ragadl-app.git
   cd ragadl-app
   ```
3. Install dependencies:
   ```bash
   flutter pub get
   ```
4. Run the application:
   ```bash
   flutter run
   ```

### Building APKs

```shell
flutter build apk --release --split-per-abi
```

---

> ## Editions & Build Commands

RagaDL supports two side-by-side Android editions from the same codebase:

| Edition | Flavor | Application ID | Launcher Name | Entrypoint |
| :--- | :--- | :--- | :--- | :--- |
| **Downloader** (Core) | `downloader` | `com.devson.ragadl` | `RagaDL` | `lib/main_downloader.dart` |
| **Full** (Core + Discovery) | `full` | `com.devson.ragadl.full` | `RagaDL Full` | `lib/main_full.dart` |

#### Android Run & Build
```shell
# Downloader-only edition (default)
flutter run --flavor downloader -t lib/main_downloader.dart
flutter build apk --release --flavor downloader -t lib/main_downloader.dart

# Full edition (side-by-side installable with Downloader)
flutter run --flavor full -t lib/main_full.dart
flutter build apk --release --flavor full -t lib/main_full.dart
```

#### Granular Compile-Time Feature Switches (`full` edition)
All discovery toggles default to `true` in `lib/main_full.dart` and can be disabled at build time via `--dart-define`:
- `ENABLE_CELEBRITIES=false`
- `ENABLE_LATEST_FEED=false`
- `ENABLE_GALLERY_BROWSER=false`
- `ENABLE_FAVORITES=false`
- `ENABLE_DATABASE_SYNC=false`

Example:
```shell
flutter build apk --release --flavor full -t lib/main_full.dart --dart-define=ENABLE_LATEST_FEED=false --dart-define=ENABLE_DATABASE_SYNC=false
```

#### Windows Desktop
Windows builds do not use Android `--flavor` flags; select the edition via `-t`:
```shell
flutter run -d windows -t lib/main_downloader.dart
flutter run -d windows -t lib/main_full.dart
```

---

## 💬 Feedback & Contributions

If you find a bug or want to suggest adding support for a new portal, please feel free to open a [GitHub Issue](https://github.com/DevSon1024/ragadl-app/issues).

---

## ⚖️ Legal Disclaimer

> [!IMPORTANT]
> **RagaDL** is an open-source tool developed strictly for **educational and personal archiving purposes** to showcase web scraping, concurrency controls (Isolates), and performance optimizations in Flutter.

* **No Content Hosting**: RagaDL does not host, store, or republish any copyrighted images or media. It functions solely as a neutral web-browsing utility (scraper/downloader) that retrieves media directly from public domains.
* **User Responsibility**: Any media downloaded using this application remains the exclusive property of the respective copyright holders. Users are solely responsible for compliance with copyright laws and target website terms of service.

---

## 📄 License

This project is licensed under the [MIT License](LICENSE).
