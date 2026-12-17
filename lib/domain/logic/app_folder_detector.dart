import '../models/scanned_file.dart';

class AppFolderDetector {
  static const _documentExts = {
    'pdf',
    'doc',
    'docx',
    'xls',
    'xlsx',
    'ppt',
    'pptx',
    'txt',
    'csv',
    'rtf',
    'odt',
    'ods',
    'md',
    'epub',
  };

  static AppSource detectAppSource(String rawPath) {
    final normalized = rawPath.replaceAll('\\', '/').toLowerCase();

    // WhatsApp (legacy /WhatsApp/Media/... and Android 11+ /Android/media/com.whatsapp/WhatsApp/Media/...)
    if (normalized.contains('whatsapp')) {
      if (normalized.contains('voice notes')) {
        return AppSource.whatsappVoiceNotes;
      }
      if (normalized.contains('whatsapp video') || normalized.contains('/video/')) {
        return AppSource.whatsappVideo;
      }
      if (normalized.contains('whatsapp audio') || normalized.contains('/audio/')) {
        return AppSource.whatsappAudio;
      }
      if (normalized.contains('whatsapp documents') || normalized.contains('/documents/')) {
        return AppSource.whatsappDocuments;
      }
      if (normalized.contains('whatsapp images') ||
          normalized.contains('/images/') ||
          normalized.contains('statuses')) {
        return AppSource.whatsappImages;
      }
      return AppSource.whatsappDocuments;
    }

    // Telegram
    if (normalized.contains('/telegram/') || normalized.contains('org.telegram.messenger')) {
      return AppSource.telegram;
    }

    // Instagram
    if (normalized.contains('/instagram/') || normalized.contains('com.instagram.android')) {
      return AppSource.instagram;
    }

    // Screenshots
    if (normalized.contains('/screenshots/') ||
        normalized.contains('/dcim/screenshots') ||
        normalized.contains('/pictures/screenshots')) {
      return AppSource.screenshots;
    }

    // Camera
    if (normalized.contains('/dcim/camera') ||
        normalized.contains('/dcim/opencamera') ||
        normalized.contains('/dcim/100andro')) {
      return AppSource.camera;
    }

    // Downloads
    if (normalized.contains('/download/') || normalized.contains('/downloads/')) {
      return AppSource.downloads;
    }

    return AppSource.others;
  }

  static MediaCategory classifyCategory({
    required String path,
    required String mimeType,
    int? mediaStoreType,
  }) {
    final mime = mimeType.toLowerCase();
    final lowerPath = path.toLowerCase();
    final dotIdx = lowerPath.lastIndexOf('.');
    final ext = dotIdx >= 0 ? lowerPath.substring(dotIdx + 1) : '';

    if (mediaStoreType == 1 || mime.startsWith('image/')) {
      return MediaCategory.photos;
    }
    if (mediaStoreType == 3 || mime.startsWith('video/')) {
      return MediaCategory.videos;
    }
    if (mediaStoreType == 2 || mime.startsWith('audio/')) {
      return MediaCategory.audio;
    }

    if (_documentExts.contains(ext) ||
        mime.contains('pdf') ||
        mime.contains('msword') ||
        mime.contains('officedocument') ||
        mime.startsWith('text/')) {
      return MediaCategory.documents;
    }

    if (lowerPath.contains('/download/') || lowerPath.contains('/downloads/')) {
      return MediaCategory.downloads;
    }

    return MediaCategory.others;
  }
}
