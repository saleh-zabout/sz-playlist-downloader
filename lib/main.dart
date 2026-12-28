import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'models/video_item.dart';
import 'services/ytdlp_service.dart';

void main() {
  runApp(const PlaylistDownloaderApp());
}

class PlaylistDownloaderApp extends StatelessWidget {
  const PlaylistDownloaderApp({super.key});

  @override
  Widget build(BuildContext context) {
    const navyBg = Color(0xFF0A1428);
    const navySurface = Color(0xFF112240);
    const navyCard = Color(0xFF162B4D);
    const accentCyan = Color(0xFF38BDF8);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'محمل قوائم تشغيل يوتيوب',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: navyBg,
        colorScheme: const ColorScheme.dark(
          primary: accentCyan,
          secondary: Color(0xFF60A5FA),
          surface: navySurface,
        ),
        cardColor: navyCard,
        useMaterial3: true,
      ),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: DownloaderHomePage(),
      ),
    );
  }
}

class DownloaderHomePage extends StatefulWidget {
  const DownloaderHomePage({super.key});

  @override
  State<DownloaderHomePage> createState() => _DownloaderHomePageState();
}

class _DownloaderHomePageState extends State<DownloaderHomePage> {
  final _urlController = TextEditingController();
  final _service = YtDlpService();

  final _qualities = const [
    'أفضل دقة متاحة',
    '2160p (4K)',
    '1440p (2K)',
    '1080p',
    '720p',
    '480p',
    '360p',
    'صوت فقط (MP3)',
  ];

  String _selectedQuality = '1080p';
  String _savePath = '';
  String _lastTriggeredUrl = '';
  bool _isRunning = false;
  String? _statusMessage;
  Process? _activeProcess;
  List<VideoItem> _items = [];

  @override
  void initState() {
    super.initState();
    final userProfile = Platform.environment['USERPROFILE'];
    if (userProfile != null && userProfile.isNotEmpty) {
      _savePath = '$userProfile\\Downloads\\YouTubePlaylists';
    }
    _urlController.addListener(_handleUrlChanged);
  }

  @override
  void dispose() {
    _activeProcess?.kill();
    _urlController.dispose();
    super.dispose();
  }

  bool _isValidYouTubePlaylistUrl(String value) {
    final text = value.trim();
    return (text.contains('youtube.com/') || text.contains('youtu.be/')) &&
        text.contains('list=');
  }

  void _handleUrlChanged() {
    final text = _urlController.text.trim();
    if (!_isRunning &&
        text != _lastTriggeredUrl &&
        _isValidYouTubePlaylistUrl(text)) {
      _lastTriggeredUrl = text;
      _startWorkflow(text);
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isNotEmpty) {
      _urlController.text = text;
    }
  }

  Future<void> _pickFolder() async {
    final selected = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'اختر مجلد حفظ الفيديوهات',
    );
    if (selected != null) {
      setState(() => _savePath = selected);
    }
  }

  Future<void> _startWorkflow(String url) async {
    if (_savePath.isEmpty) {
      setState(() => _statusMessage = 'اختر مجلد الحفظ أولاً.');
      return;
    }

    Directory(_savePath).createSync(recursive: true);

    setState(() {
      _isRunning = true;
      _statusMessage = 'جاري جلب حلقات قائمة التشغيل...';
      _items = [];
    });

    try {
      final fetched = await _service.fetchPlaylistItems(url);
      if (!mounted) return;
      setState(() {
        _items = fetched;
        _statusMessage = 'تم العثور على ${fetched.length} حلقة، بدأ التحميل...';
      });

      _activeProcess = await _service.startPlaylistDownload(
        url: url,
        outputDir: _savePath,
        quality: _selectedQuality,
        onProgress: (index, progress, speed, eta) {
          if (!mounted) return;
          setState(() {
            final item = _items.where((e) => e.index == index).firstOrNull;
            if (item != null) {
              item.progress = progress;
              item.speed = speed;
              item.eta = eta;
            }
          });
        },
        onStatus: (index, status) {
          if (!mounted) return;
          setState(() {
            final item = _items.where((e) => e.index == index).firstOrNull;
            if (item != null) {
              item.status = status;
              if (status == DownloadStatus.completed) {
                item.progress = 1.0;
              }
            }
          });
        },
      );

      await _activeProcess!.exitCode;
      if (!mounted) return;
      setState(() {
        _isRunning = false;
        _statusMessage = 'انتهت عملية التحميل.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isRunning = false;
        _statusMessage = e.toString();
      });
    }
  }

  void _stopDownload() {
    _activeProcess?.kill();
    setState(() {
      _isRunning = false;
      _statusMessage = 'تم إيقاف التحميل.';
    });
  }

  String _statusLabel(DownloadStatus status) {
    switch (status) {
      case DownloadStatus.waiting:
        return 'في الانتظار';
      case DownloadStatus.downloading:
        return 'جاري التحميل';
      case DownloadStatus.merging:
        return 'جاري دمج الصوت والفيديو';
      case DownloadStatus.completed:
        return 'مكتمل';
      case DownloadStatus.failed:
        return 'فشل';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D1B36),
        title: const Text('محمل قوائم تشغيل يوتيوب'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF112240),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF1E3A5F)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _urlController,
                          decoration: const InputDecoration(
                            labelText:
                                'الصق رابط قائمة التشغيل هنا ليبدأ التحميل تلقائياً',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.playlist_play),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        onPressed: _pasteFromClipboard,
                        icon: const Icon(Icons.content_paste),
                        label: const Text('لصق'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: InkWell(
                          onTap: _isRunning ? null : _pickFolder,
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'مكان حفظ الفيديوهات',
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.folder_open),
                            ),
                            child: Text(
                              _savePath.isEmpty
                                  ? 'اضغط لاختيار المجلد'
                                  : _savePath,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _selectedQuality,
                          decoration: const InputDecoration(
                            labelText: 'الدقة',
                            border: OutlineInputBorder(),
                          ),
                          items: _qualities
                              .map(
                                (q) =>
                                    DropdownMenuItem(value: q, child: Text(q)),
                              )
                              .toList(),
                          onChanged: _isRunning
                              ? null
                              : (val) {
                                  if (val != null) {
                                    setState(() => _selectedQuality = val);
                                  }
                                },
                        ),
                      ),
                      const SizedBox(width: 12),
                      if (_isRunning)
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFDC2626),
                          ),
                          onPressed: _stopDownload,
                          icon: const Icon(Icons.stop),
                          label: const Text('إيقاف'),
                        )
                      else
                        FilledButton.icon(
                          onPressed: () {
                            final url = _urlController.text.trim();
                            if (url.isNotEmpty) {
                              _lastTriggeredUrl = url;
                              _startWorkflow(url);
                            }
                          },
                          icon: const Icon(Icons.download),
                          label: const Text('تحميل'),
                        ),
                    ],
                  ),
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        _statusMessage!,
                        style: const TextStyle(color: Color(0xFF93C5FD)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _items.isEmpty
                  ? const Center(
                      child: Text(
                        'لا توجد حلقات حالياً — اختر المجلد والدقة ثم الصق رابط القائمة.',
                        style: TextStyle(color: Color(0xFF94A3B8)),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final item = _items[i];
                        final percent = (item.progress * 100).toStringAsFixed(
                          1,
                        );
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF162B4D),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFF233F6B)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${item.index}. ${item.title}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _statusLabel(item.status),
                                    style: const TextStyle(
                                      color: Color(0xFF7DD3FC),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: item.progress,
                                  minHeight: 8,
                                  backgroundColor: const Color(0xFF0A1428),
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                        Color(0xFF38BDF8),
                                      ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('$percent%'),
                                  if (item.speed.isNotEmpty)
                                    Text(
                                      'السرعة: ${item.speed}  |  المتبقي: ${item.eta}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFFCBD5E1),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
