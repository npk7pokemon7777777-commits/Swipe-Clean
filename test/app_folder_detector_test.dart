import 'package:flutter_test/flutter_test.dart';
import 'package:swipeclean/domain/logic/app_folder_detector.dart';
import 'package:swipeclean/domain/models/scanned_file.dart';

void main() {
  group('AppFolderDetector.detectAppSource', () {
    test('detects WhatsApp Android 11+ scoped media paths', () {
      expect(
        AppFolderDetector.detectAppSource(
          '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images/IMG-20260301.jpg',
        ),
        AppSource.whatsappImages,
      );
      expect(
        AppFolderDetector.detectAppSource(
          '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Video/VID-20260301.mp4',
        ),
        AppSource.whatsappVideo,
      );
      expect(
        AppFolderDetector.detectAppSource(
          '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Audio/AUD-001.mp3',
        ),
        AppSource.whatsappAudio,
      );
      expect(
        AppFolderDetector.detectAppSource(
          '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Documents/invoice.pdf',
        ),
        AppSource.whatsappDocuments,
      );
      expect(
        AppFolderDetector.detectAppSource(
          '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Voice Notes/202610/PTT-20260301.opus',
        ),
        AppSource.whatsappVoiceNotes,
      );
    });

    test('detects Telegram, Instagram, Screenshots, Camera, Downloads, and Others', () {
      expect(
        AppFolderDetector.detectAppSource('/storage/emulated/0/Telegram/Telegram Video/clip.mp4'),
        AppSource.telegram,
      );
      expect(
        AppFolderDetector.detectAppSource('/storage/emulated/0/Pictures/Instagram/IMG_102.jpg'),
        AppSource.instagram,
      );
      expect(
        AppFolderDetector.detectAppSource('/storage/emulated/0/Pictures/Screenshots/Screenshot_1.png'),
        AppSource.screenshots,
      );
      expect(
        AppFolderDetector.detectAppSource('/storage/emulated/0/DCIM/Camera/PXL_20260301.jpg'),
        AppSource.camera,
      );
      expect(
        AppFolderDetector.detectAppSource('/storage/emulated/0/Download/archive.zip'),
        AppSource.downloads,
      );
      expect(
        AppFolderDetector.detectAppSource('/storage/emulated/0/Backups/notes.bin'),
        AppSource.others,
      );
    });
  });
}
