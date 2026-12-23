import 'package:flutter/widgets.dart';

/// How long a status phrase stays on the roadmap bar.
///
/// The plan calls these toasts and does not record a measured duration.
/// Two seconds keeps the phrase readable without leaving it up for the
/// rest of the phase. `试玩中` is not part of this and is never replaced.
const detailStatusPhraseHold = Duration(seconds: 2);
const detailFinalTenSecondsPhrase = '最后10秒';
const detailNetworkOfflineNoticeText = '网络异常,台面信息获取失败';

/// Shared charcoal background used by the video camera controls.
const detailStatusNoticeBackgroundColor = Color(0xCC333333);

/// Red used for status phrases other than `开始押注` and `等待发牌`.
const detailStatusPhraseColor = Color(0xFFE02020);

/// Green used only for `开始押注`.
const detailStatusStartPhraseColor = Color(0xFF3DDC6A);

/// Green measured on `下注成功` in LONGHU_detail.mp4 at 94.0s.
/// `成功取消下注` uses the same green on the Baccarat recording at 00:28.
const detailBetSuccessPhraseColor = Color(0xFF25BD55);

/// 续投 refusals on the 2026-11-25 10:26 recording.
///
/// Both sit on the same roadmap band as the status phrases, in white, and
/// stay up for about three seconds. `开始押注` and `下注成功` keep their colors.
const alreadyBetRepeatNotice = '您已投注，不能续投';
const noPreviousBetNotice = '没有上一局的投注信息';
const detailRepeatNoticeColor = Color(0xFFFFFFFF);
const detailRepeatNoticeHold = Duration(seconds: 3);

bool detailRepeatNotice(String? phrase) =>
    phrase == alreadyBetRepeatNotice || phrase == noPreviousBetNotice;

Color detailStatusPhraseInk(String? phrase) {
  if (detailRepeatNotice(phrase)) return detailRepeatNoticeColor;
  if (phrase == '开始押注') return detailStatusStartPhraseColor;
  if (phrase == '等待发牌') return detailRepeatNoticeColor;
  if (phrase == '下注成功' || phrase == '成功取消下注') {
    return detailBetSuccessPhraseColor;
  }
  return detailStatusPhraseColor;
}

/// Phrases for the committed HTTP clock and later live transitions.
///
/// The first successful HTTP commit presents the current status. A later
/// reload of that same phase, and a repeated socket event, do not present
/// it again. The betting countdown presents `最后10秒` once when it reaches
/// ten seconds.
class DetailStatusPhrases {
  String? _status;
  int? _roundId;
  bool _seen = false;
  bool _announcedTen = false;

  /// [seconds] is the committed clock. Status and seconds are read together.
  String? onHttp({required String status, required int seconds, int? roundId}) {
    final roundChanged =
        _seen && roundId != null && _roundId != null && roundId != _roundId;
    if (roundId != null) _roundId = roundId;
    if (!_seen) {
      _seen = true;
      return _present(status, seconds);
    }
    if (roundChanged && status == 'betting') {
      return _present(status, seconds);
    }
    if (status == _status) return null;
    return _present(status, seconds);
  }

  /// [awaitingCountdown] is true while this betting round has been armed
  /// and its first countdown tick has not arrived yet. Another `betting`
  /// event in that window is a repeat. A `betting` event after the
  /// countdown has started is the next round.
  String? onStatus(String status, {required bool awaitingCountdown}) {
    if (_seen && status == _status) {
      if (status == 'betting' && !awaitingCountdown) {
        _announcedTen = false;
        return '开始押注';
      }
      return null;
    }
    _seen = true;
    return _present(status, null);
  }

  String? onTimer({required String status, required int seconds}) {
    if (status != 'betting' || seconds != 10 || _announcedTen) return null;
    _announcedTen = true;
    return detailFinalTenSecondsPhrase;
  }

  /// A null [seconds] is a live status event. Betting then says `开始押注`
  /// because the countdown tick has not been applied yet. Zero seconds on
  /// a committed clock adds no phrase.
  String? _present(String status, int? seconds) {
    _status = status;
    if (status == 'betting') {
      _announcedTen = false;
      if (seconds == 0) return null;
      if (seconds == 10) {
        _announcedTen = true;
        return detailFinalTenSecondsPhrase;
      }
      return '开始押注';
    }
    if (status == 'dealing') return '停止下注';
    if (status == 'finished' || status == 'active') return '等待发牌';
    if (status.isEmpty) return null;
    return status;
  }
}

/// Trial accounts keep this stamp for the whole visit.
String? detailRoadStamp({required bool trial}) => trial ? '试玩中' : null;

/// Shared sizing metrics for [DetailStatusNoticeBand] derived from the
/// roadmap board width.
class DetailStatusNoticeMetrics {
  const DetailStatusNoticeMetrics({
    required this.width,
    required this.fontSize,
    required this.horizontalPadding,
    required this.verticalPadding,
  });

  final double width;
  final double fontSize;
  final double horizontalPadding;
  final double verticalPadding;
}

/// Shared horizontal fade-gradient status notice band matching the detail
/// roadmap overlay.
class DetailStatusNoticeBand extends StatelessWidget {
  const DetailStatusNoticeBand({
    super.key,
    required this.text,
    this.metrics,
    this.fontSize,
    this.horizontalPadding,
    this.verticalPadding,
  });

  final String text;
  final DetailStatusNoticeMetrics? metrics;
  final double? fontSize;
  final double? horizontalPadding;
  final double? verticalPadding;

  @override
  Widget build(BuildContext context) {
    final resolvedFontSize =
        metrics?.fontSize ??
        fontSize ??
        (MediaQuery.sizeOf(context).shortestSide * 0.07).clamp(18.0, 32.0);
    final hPad =
        metrics?.horizontalPadding ??
        horizontalPadding ??
        resolvedFontSize * 0.8;
    final vPad =
        metrics?.verticalPadding ?? verticalPadding ?? resolvedFontSize * 0.35;

    Widget band = Padding(
      padding: EdgeInsets.symmetric(horizontal: hPad),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            stops: [0.0, 0.22, 0.50, 0.78, 1.0],
            colors: [
              Color(0x26262626),
              Color(0x991E1E1E),
              Color(0xB31A1A1A),
              Color(0x991E1E1E),
              Color(0x26262626),
            ],
          ),
          borderRadius: BorderRadius.circular(6),
        ),
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: vPad),
            child: Text(
              text,
              textAlign: TextAlign.center,
              softWrap: true,
              style: TextStyle(
                color: detailStatusPhraseInk(text),
                fontSize: resolvedFontSize,
                fontWeight: FontWeight.w700,
                height: 1.1,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      ),
    );

    final targetWidth = metrics?.width;
    if (targetWidth != null) {
      band = ConstrainedBox(
        constraints: BoxConstraints(maxWidth: targetWidth),
        child: band,
      );
    }

    return band;
  }
}
