import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import '../models/video_item.dart';

class YtDlpService {
  String get _binDir => p.join(p.dirname(Platform.resolvedExecutable), 'tools');

  String get _ytDlpPath {
    final bundled = p.join(_binDir, 'yt-dlp.exe');
    return File(bundled).existsSync() ? bundled : 'yt-dlp';
  }

  String get _ffmpegDir {
    final bundled = p.join(_binDir, 'ffmpeg.exe');
    return File(bundled).existsSync() ? _binDir : '';
  }

  Future<List<VideoItem>> fetchPlaylistItems(String url) async {
    final result = await Process.run(
      _ytDlpPath,
      [
        '--flat-playlist',
        '--print',
        '%(playlist_index)s|||%(id)s|||%(title)s',
        url,
      ],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );

    if (result.exitCode != 0) {
      throw Exception('تعذر قراءة قائمة التشغيل: ${result.stderr}');
    }

    final lines = const LineSplitter().convert(result.stdout.toString());
    final items = <VideoItem>[];

    for (var i = 0; i < lines.length; i++) {
      final parts = lines[i].split('|||');
      if (parts.length < 3) continue;
      final parsedIndex = int.tryParse(parts[0].trim()) ?? (i + 1);
      items.add(
        VideoItem(
          index: parsedIndex,
          id: parts[1].trim(),
          title: parts[2].trim(),
        ),
      );
    }
    return items;
  }

  String _formatSelector(String quality) {
    switch (quality) {
      case '2160p (4K)':
        return 'bestvideo[height<=2160]+bestaudio/best[height<=2160]';
      case '1440p (2K)':
        return 'bestvideo[height<=1440]+bestaudio/best[height<=1440]';
      case '1080p':
        return 'bestvideo[height<=1080]+bestaudio/best[height<=1080]';
      case '720p':
        return 'bestvideo[height<=720]+bestaudio/best[height<=720]';
      case '480p':
        return 'bestvideo[height<=480]+bestaudio/best[height<=480]';
      case '360p':
        return 'bestvideo[height<=360]+bestaudio/best[height<=360]';
      case 'صوت فقط (MP3)':
        return 'bestaudio/best';
      default:
        return 'bestvideo+bestaudio/best';
    }
  }

  Future<Process> startPlaylistDownload({
    required String url,
    required String outputDir,
    required String quality,
    required void Function(int index, double progress, String speed, String eta)
    onProgress,
    required void Function(int index, DownloadStatus status) onStatus,
  }) async {
    final isAudioOnly = quality == 'صوت فقط (MP3)';
    final args = <String>[
      '--yes-playlist',
      '--newline',
      '--ignore-errors',
      '--no-warnings',
      '--progress-template',
      'download:PROG|%(info.playlist_index)s|%(progress._percent_str)s|%(progress._speed_str)s|%(progress._eta_str)s',
      '-o',
      p.join(outputDir, '%(playlist_index)02d - %(title)s.%(ext)s'),
      '-f',
      _formatSelector(quality),
    ];

    if (_ffmpegDir.isNotEmpty) {
      args.addAll(['--ffmpeg-location', _ffmpegDir]);
    }

    if (isAudioOnly) {
      args.addAll(['-x', '--audio-format', 'mp3']);
    } else {
      args.addAll(['--merge-output-format', 'mp4']);
    }

    args.add(url);

    final process = await Process.start(_ytDlpPath, args);
    int? activeIndex;

    process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
          if (line.startsWith('PROG|')) {
            final parts = line.split('|');
            if (parts.length >= 5) {
              final idx = int.tryParse(parts[1].trim());
              final percentText = parts[2].replaceAll('%', '').trim();
              final percent = (double.tryParse(percentText) ?? 0.0).clamp(
                0.0,
                100.0,
              );
              if (idx != null) {
                if (activeIndex != null && activeIndex != idx) {
                  onStatus(activeIndex!, DownloadStatus.completed);
                }
                activeIndex = idx;
                onStatus(idx, DownloadStatus.downloading);
                onProgress(
                  idx,
                  percent / 100.0,
                  parts[3].trim(),
                  parts[4].trim(),
                );
              }
            }
          } else if (line.contains('[Merger]') && activeIndex != null) {
            onStatus(activeIndex!, DownloadStatus.merging);
          }
        });

    process.exitCode.then((code) {
      if (activeIndex != null) {
        onStatus(
          activeIndex!,
          code == 0 ? DownloadStatus.completed : DownloadStatus.failed,
        );
      }
    });

    return process;
  }
}
