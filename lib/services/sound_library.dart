import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// A sound pack the app can download on demand rather than ship in every
/// install: a soundfont too large to bundle, hosted as a file of a GitHub
/// release of the project.
///
/// Everything needed to fetch it, check it and credit its author lives here,
/// so the download card and the credits list never drift apart.
class SoundLibraryItem {
  /// Stable identifier, used for the card's state.
  final String id;

  /// Name shown to the player. Not localized: it is a product name.
  final String title;

  /// Name of the downloaded file, as it lands among the loaded soundfonts.
  final String fileName;

  /// Other names the same file is known by: a copy the player imported by
  /// hand before the download existed counts as installed.
  final List<String> otherFileNames;

  /// Where to download it from.
  final String url;

  /// Expected SHA-256 of the whole file, lowercase hex. A download that does
  /// not match is thrown away.
  final String sha256;

  /// Expected size in bytes, for the progress bar and a first sanity check.
  final int sizeBytes;

  /// Who made it, as the licence requires them to be credited.
  final String author;

  /// Short licence name, e.g. "CC BY 4.0".
  final String licenseName;

  /// The licence's text.
  final String licenseUrl;

  /// Where the author published it.
  final String sourceUrl;

  const SoundLibraryItem({
    required this.id,
    required this.title,
    required this.fileName,
    this.otherFileNames = const [],
    required this.url,
    required this.sha256,
    required this.sizeBytes,
    required this.author,
    required this.licenseName,
    required this.licenseUrl,
    required this.sourceUrl,
  });

  /// Whether one of [loadedPaths] (absolute paths of the loaded soundfonts)
  /// is this item, matched by file name.
  bool isInstalledIn(Iterable<String> loadedPaths) =>
      installedPathIn(loadedPaths) != null;

  /// The one of [loadedPaths] that is this item, or null.
  String? installedPathIn(Iterable<String> loadedPaths) {
    for (final path in loadedPaths) {
      final name = path.split(RegExp(r'[/\\]')).last;
      if (name == fileName || otherFileNames.contains(name)) return path;
    }
    return null;
  }
}

/// A steel-string acoustic guitar (Yamaha FG460s), multi-sampled string by
/// string with four velocity layers, plus recorded slides, finger and pick
/// noises that Riff can play in place of its synthesized ones.
///
/// Published on Polyphone under CC BY 4.0; redistributed unmodified.
const SoundLibraryItem kFg460sFolkGuitar = SoundLibraryItem(
  id: 'fg460s',
  title: 'Yamaha FG460s folk guitar',
  fileName: 'Studio_FG460s_II_Pro_Guitar_Pack.sf2',
  otherFileNames: ['Studio FG460s II Pro Guitar Pack.sf2'],
  url: 'https://github.com/yakari/grooveforge/releases/download/'
      'sounds-fg460s-v1/Studio_FG460s_II_Pro_Guitar_Pack.sf2',
  sha256: 'bea4a5b48f5315dafebe2a496981966ed6eebd090da323adbace578ed47dabc0',
  sizeBytes: 30343952,
  author: 'Mitrofanis George Gemitros',
  licenseName: 'CC BY 4.0',
  licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
  sourceUrl: 'https://www.polyphone.io/en/soundfonts/guitars/'
      '247-studio-fg460s-ii-pro-guitar-pack',
);

/// A Spanish classical guitar recorded note by note (one velocity layer),
/// which Riff's classical guitar plays in HD mode.
///
/// From the FreePats project, CC0 (public domain); hosted unmodified, as the
/// .sf2 taken out of its .7z archive.
const SoundLibraryItem kFreePatsClassicalGuitar = SoundLibraryItem(
  id: 'freepats-classical',
  title: 'FreePats Spanish classical guitar',
  fileName: 'SpanishClassicalGuitar-20190618.sf2',
  url: 'https://github.com/yakari/grooveforge/releases/download/'
      'sounds-freepats-classical-v1/SpanishClassicalGuitar-20190618.sf2',
  sha256: '0d4c08ea8c1c8924b3829084b0c8778f6d6b906f331e44fde51bc159f76b03b9',
  sizeBytes: 19822546,
  author: 'Roberto (FreePats project)',
  licenseName: 'CC0 1.0',
  licenseUrl: 'https://creativecommons.org/publicdomain/zero/1.0/',
  sourceUrl: 'https://freepats.zenvoid.org/Guitar/acoustic-guitar.html',
);

/// Every pack the sound library offers, in display order.
const List<SoundLibraryItem> kSoundLibrary = [
  kFg460sFolkGuitar,
  kFreePatsClassicalGuitar,
];

/// Why a download failed, so the card can say what to do about it.
enum SoundLibraryFailure {
  /// No connection, a timeout, or the server answered with an error.
  network,

  /// The file arrived, but not the one expected (size or SHA-256): it was
  /// deleted.
  corrupted,
}

/// A failed download, with its [reason].
class SoundLibraryException implements Exception {
  final SoundLibraryFailure reason;
  final String detail;
  const SoundLibraryException(this.reason, this.detail);

  @override
  String toString() => 'SoundLibraryException(${reason.name}): $detail';
}

/// Downloads a [SoundLibraryItem] into [targetDir], checking its size and
/// SHA-256 as it streams in. Reports progress through [onProgress] (bytes
/// received, bytes expected). Returns the checked file.
///
/// The file is written as `<name>.part` and renamed only once checked, so a
/// download cut short never leaves a file that looks complete. Redirects are
/// followed: GitHub serves release files from another host.
///
/// [client] is injectable for tests; one is created and closed otherwise.
Future<File> downloadSoundLibraryItem(
  SoundLibraryItem item,
  Directory targetDir, {
  void Function(int received, int total)? onProgress,
  HttpClient? client,
}) async {
  final http = client ?? HttpClient();
  final part = File('${targetDir.path}${Platform.pathSeparator}${item.fileName}.part');
  try {
    final response = await _get(http, item.url);
    await _streamToFile(response, part, item, onProgress);
    final target = File('${targetDir.path}${Platform.pathSeparator}${item.fileName}');
    return await part.rename(target.path);
  } on SoundLibraryException {
    await _deleteQuietly(part);
    rethrow;
  } on IOException catch (e) {
    await _deleteQuietly(part);
    throw SoundLibraryException(SoundLibraryFailure.network, '$e');
  } finally {
    if (client == null) http.close();
  }
}

/// Opens [url], failing on anything but a 200.
Future<HttpClientResponse> _get(HttpClient http, String url) async {
  final request = await http.getUrl(Uri.parse(url));
  final response = await request.close();
  if (response.statusCode != HttpStatus.ok) {
    await response.drain<void>();
    throw SoundLibraryException(
        SoundLibraryFailure.network, 'HTTP ${response.statusCode}');
  }
  return response;
}

/// Writes [response] to [part], hashing it on the way, and checks its size
/// and SHA-256 against [item].
Future<void> _streamToFile(
  HttpClientResponse response,
  File part,
  SoundLibraryItem item,
  void Function(int received, int total)? onProgress,
) async {
  final digest = _DigestSink();
  final hasher = sha256.startChunkedConversion(digest);
  final sink = part.openWrite();
  var received = 0;
  try {
    await for (final chunk in response) {
      received += chunk.length;
      // A server sending more than expected is not sending this file.
      if (received > item.sizeBytes) {
        throw const SoundLibraryException(
            SoundLibraryFailure.corrupted, 'larger than expected');
      }
      hasher.add(chunk);
      sink.add(chunk);
      onProgress?.call(received, item.sizeBytes);
    }
  } finally {
    await sink.close();
  }
  hasher.close();
  if (received != item.sizeBytes) {
    throw SoundLibraryException(
        SoundLibraryFailure.corrupted, 'got $received of ${item.sizeBytes} bytes');
  }
  if (digest.value.toString() != item.sha256) {
    throw const SoundLibraryException(
        SoundLibraryFailure.corrupted, 'SHA-256 mismatch');
  }
}

Future<void> _deleteQuietly(File f) async {
  try {
    if (await f.exists()) await f.delete();
  } on IOException {
    // Nothing more to do: the next attempt overwrites it.
  }
}

/// Receives the single [Digest] a chunked SHA-256 conversion produces.
class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
