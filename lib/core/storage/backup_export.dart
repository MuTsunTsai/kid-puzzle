import "dart:typed_data";

import "package:package_info_plus/package_info_plus.dart";

import "backup_io.dart";
import "backup_service.dart";
import "gallery_repository.dart";
import "settings_repository.dart";

/// 匯出備份並存檔（打包 .kpb → 存檔 / 觸發下載）。
///
/// 家長區的設定備份頁與首頁的品牌更名公告共用這一套流程。
/// 回傳 true 表示已存檔、false 表示使用者取消；失敗時丟例外，由呼叫端顯示提示。
Future<bool> exportBackupToFile({
	required SettingsRepository settings,
	required GalleryRepository gallery,
}) async {
	// 版本字串取自 pubspec.yaml 的 version（build 時寫進 app）
	final PackageInfo info = await PackageInfo.fromPlatform();
	final Uint8List bytes = await BackupService.exportBackup(
		settings: settings,
		gallery: gallery,
		appVersion: "${info.version}+${info.buildNumber}",
	);
	final DateTime now = DateTime.now();
	final String stamp = "${now.year.toString().padLeft(4, '0')}"
			"${now.month.toString().padLeft(2, '0')}"
			"${now.day.toString().padLeft(2, '0')}-"
			"${now.hour.toString().padLeft(2, '0')}"
			"${now.minute.toString().padLeft(2, '0')}";
	final String filename = "kid-puzzle-backup-$stamp.kpb";
	return saveBackupFile(
		suggestedFileName: filename,
		bytes: bytes,
	);
}
