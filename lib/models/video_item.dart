enum DownloadStatus { waiting, downloading, merging, completed, failed }

class VideoItem {
  final int index;
  final String id;
  final String title;
  double progress; // من 0.0 إلى 1.0
  String speed;
  String eta;
  DownloadStatus status;

  VideoItem({
    required this.index,
    required this.id,
    required this.title,
    this.progress = 0.0,
    this.speed = '',
    this.eta = '',
    this.status = DownloadStatus.waiting,
  });
}