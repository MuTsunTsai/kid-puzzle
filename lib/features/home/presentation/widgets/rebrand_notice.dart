import "dart:async";

import "package:flutter/foundation.dart" show kIsWeb;
import "package:flutter/material.dart";
import "package:provider/provider.dart";

import "../../../../core/analytics/analytics_service.dart";
import "../../../../core/constants/ui_strings.dart";
import "../../../../core/storage/backup_export.dart";
import "../../../../core/storage/gallery_repository.dart";
import "../../../../core/storage/settings_repository.dart";
import "../../../../core/system/interop.dart";
import "../../../../shared/widgets/click_sound.dart";

/// 品牌更名公告：蓋在首頁上的全畫面遮罩 + 卡片。
///
/// 「幼兒益智遊戲」改名「童行動動腦」、搬到新網站後，舊版每次啟動 App 時在首頁
/// 顯示一次（何時顯示由 HomePage 決定），提供三個動作：前往新網站、匯出設定
/// （新舊網站不同 origin、瀏覽器儲存不共用，要先在這裡匯出再到新站匯入）、
/// 先留在這裡玩（關閉）。三個動作都送 GA `rebrand_notice_action`。
///
/// 刻意不用 showDialog：dialog 是一個 route，會觸發 screen_view 與首頁的
/// didPopNext（首頁在那裡重新檢查教學）。
/// 匯出不經過家長區的長按門檻：匯出不會改動任何資料。
class RebrandNotice extends StatefulWidget {
	const RebrandNotice({super.key, required this.onDismiss});

	/// 按「先留在這裡玩」時呼叫（GA 事件由公告自己送）。
	final VoidCallback onDismiss;

	@override
	State<RebrandNotice> createState() => _RebrandNoticeState();
}

class _RebrandNoticeState extends State<RebrandNotice> {
	/// 深藍：AppColors.primary 的天藍配白字對比不足，公告按鈕要給家長看得清楚。
	static const Color _buttonColor = Color(0xFF0277BD);

	bool _busy = false;

	@override
	Widget build(BuildContext context) {
		// 手機橫向高度只有 360 上下：整體縮小一號、「先留在這裡玩」併進按鈕列，
		// 且只有文字區可捲動，按鈕固定在卡片底部、不會被擠到看不到的地方。
		final bool compact = MediaQuery.sizeOf(context).height < 480;
		final double buttonFont = compact ? 18 : 22;
		final EdgeInsets buttonPadding = EdgeInsets.symmetric(
				horizontal: compact ? 20 : 28, vertical: compact ? 10 : 16);
		final double iconSize = compact ? 22 : 26;

		final Widget stayButton = TextButton(
			onPressed: ClickSound.wrap(context, _stay),
			style: TextButton.styleFrom(
				foregroundColor: Colors.black54,
				textStyle: const TextStyle(fontSize: 16),
			),
			child: const Text(RebrandStrings.stayHere),
		);

		return Positioned.fill(
			child: ColoredBox(
				color: Colors.black54,
				child: SafeArea(
					child: Center(
						child: Padding(
							padding: EdgeInsets.all(compact ? 12 : 16),
							child: ConstrainedBox(
								constraints: const BoxConstraints(maxWidth: 760),
								child: Material(
									color: Colors.white,
									elevation: 12,
									borderRadius: BorderRadius.circular(24),
									clipBehavior: Clip.antiAlias,
									child: Padding(
										padding: compact
												? const EdgeInsets.fromLTRB(24, 14, 24, 10)
												: const EdgeInsets.fromLTRB(32, 24, 32, 16),
										child: Column(
											mainAxisSize: MainAxisSize.min,
											crossAxisAlignment: CrossAxisAlignment.stretch,
											children: <Widget>[
												Flexible(
													child: SingleChildScrollView(
														child: Column(
															crossAxisAlignment: CrossAxisAlignment.stretch,
															children: <Widget>[
																Text(
																	RebrandStrings.title,
																	textAlign: TextAlign.center,
																	style: TextStyle(
																		fontSize: compact ? 24 : 30,
																		fontWeight: FontWeight.bold,
																		color: _buttonColor,
																	),
																),
																SizedBox(height: compact ? 8 : 16),
																Text(
																	RebrandStrings.body,
																	style: TextStyle(
																		fontSize: compact ? 17 : 20,
																		height: compact ? 1.4 : 1.5,
																		color: Colors.black87,
																	),
																),
																const SizedBox(height: 6),
																SelectableText(
																	RebrandStrings.newSiteUrl,
																	textAlign: TextAlign.center,
																	style: TextStyle(
																		fontSize: compact ? 14 : 16,
																		color: Colors.black54,
																	),
																),
															],
														),
													),
												),
												SizedBox(height: compact ? 10 : 16),
												Wrap(
													alignment: WrapAlignment.center,
													crossAxisAlignment: WrapCrossAlignment.center,
													spacing: 16,
													runSpacing: 8,
													children: <Widget>[
														ElevatedButton.icon(
															onPressed: ClickSound.wrap(context, _goToNewSite),
															icon: Icon(Icons.open_in_new, size: iconSize),
															label: const Text(RebrandStrings.goToNewSite),
															style: ElevatedButton.styleFrom(
																backgroundColor: _buttonColor,
																foregroundColor: Colors.white,
																padding: buttonPadding,
																textStyle: TextStyle(
																	fontSize: buttonFont,
																	fontWeight: FontWeight.bold,
																),
																shape: const StadiumBorder(),
															),
														),
														OutlinedButton.icon(
															onPressed: _busy
																	? null
																	: ClickSound.wrap(context, _export),
															icon: _busy
																	? SizedBox(
																			width: iconSize - 4,
																			height: iconSize - 4,
																			child: const CircularProgressIndicator(
																					strokeWidth: 3),
																		)
																	: Icon(Icons.file_upload_outlined, size: iconSize),
															label: const Text(RebrandStrings.exportSettings),
															style: OutlinedButton.styleFrom(
																foregroundColor: _buttonColor,
																side: const BorderSide(color: _buttonColor, width: 2),
																padding: buttonPadding,
																textStyle: TextStyle(
																	fontSize: buttonFont,
																	fontWeight: FontWeight.bold,
																),
																shape: const StadiumBorder(),
															),
														),
														if (compact) stayButton,
													],
												),
												if (!compact) ...<Widget>[
													const SizedBox(height: 4),
													Center(child: stayButton),
												],
											],
										),
									),
								),
							),
						),
					),
				),
			),
		);
	}

	void _stay() {
		unawaited(AnalyticsService.instance
				.logRebrandNoticeAction(AnalyticsService.rebrandStay));
		widget.onDismiss();
	}

	Future<void> _goToNewSite() async {
		// Web 是同分頁換頁，頁面一卸載事件就可能還沒送出：先等 logEvent 交出去，
		// 再多留一點時間給 gtag 送出（上限 0.5 秒，GA 故障也不會卡住使用者）。
		try {
			await AnalyticsService.instance
					.logRebrandNoticeAction(AnalyticsService.rebrandGoNewSite)
					.timeout(const Duration(milliseconds: 500));
		} catch (_) {}
		if (kIsWeb) await Future<void>.delayed(const Duration(milliseconds: 300));
		navigateToUrl(RebrandStrings.newSiteUrl);
	}

	/// 匯出流程與家長區設定備份頁相同（[exportBackupToFile]），提示字串也沿用。
	Future<void> _export() async {
		final SettingsRepository settings = context.read<SettingsRepository>();
		final GalleryRepository gallery = context.read<GalleryRepository>();
		final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
		setState(() => _busy = true);
		String msg;
		String result;
		try {
			final bool ok = await exportBackupToFile(
				settings: settings,
				gallery: gallery,
			);
			msg = ok ? ParentStrings.backupExportDone : ParentStrings.backupCancelled;
			result = ok ? AnalyticsService.exportSuccess : AnalyticsService.exportCancelled;
		} catch (e) {
			msg = "${ParentStrings.backupExportFailed}$e";
			result = AnalyticsService.exportFailed;
		} finally {
			if (mounted) setState(() => _busy = false);
		}
		unawaited(AnalyticsService.instance.logRebrandNoticeAction(
			AnalyticsService.rebrandExport,
			exportResult: result,
		));
		messenger.showSnackBar(
			SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
		);
	}
}
