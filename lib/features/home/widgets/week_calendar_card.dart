import 'package:flutter/material.dart';
import 'package:glucomi/design_system/tokens/app_tokens.dart';
import 'package:glucomi/features/home/widgets/calendar_day.dart';

/// 홈 가로 캘린더 (MO-HOME-010 5번)
///
/// - [1] 선택한 일자를 'YYYY년 M월 D일(요일)' 로 표시
/// - [2] 전체보기 → COM-POP-10
/// - [3] 날짜 가로 스크롤 (오늘이 오른쪽 끝)
/// - [4] 날짜를 고르면 그 날짜가 오른쪽 끝으로 오도록 자동 배치
class WeekCalendarCard extends StatefulWidget {
  const WeekCalendarCard({
    super.key,
    required this.selected,
    this.today,
    this.scores = const {},
    this.onTapAll,
    this.onSelect,
  });

  /// 홈에서 보고 있는 날짜
  final DateTime selected;

  /// 오늘 (없으면 현재 시각) — 오늘 이후 날짜는 만들지 않음
  final DateTime? today;

  /// 날짜별 혈당 점수 (자정 기준 날짜 키, 없으면 '-')
  final Map<DateTime, int> scores;
  final VoidCallback? onTapAll;
  final ValueChanged<DateTime>? onSelect;

  /// 가로로 넘겨 볼 수 있는 지난 날짜 수
  static const int pastDays = 90;
  static const int visibleDays = 7;

  @override
  State<WeekCalendarCard> createState() => _WeekCalendarCardState();
}

class _WeekCalendarCardState extends State<WeekCalendarCard> {
  static const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

  ScrollController? _controller;
  double _extent = 0;

  DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
  DateTime get _today => _day(widget.today ?? DateTime.now());
  DateTime get _selected => _day(widget.selected);

  /// 오늘에서 며칠 전인지 (리스트는 reverse 라 0 = 오늘 = 오른쪽 끝)
  int _indexOf(DateTime date) =>
      _today.difference(_day(date)).inDays.clamp(0, WeekCalendarCard.pastDays);

  @override
  void didUpdateWidget(covariant WeekCalendarCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!DateUtils.isSameDay(oldWidget.selected, widget.selected)) {
      final controller = _controller;
      if (controller != null && controller.hasClients && _extent > 0) {
        controller.animateTo(
          _indexOf(widget.selected) * _extent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.spacing4,
        vertical: 13,
      ),
      decoration: BoxDecoration(
        color: AppColors.gray0,
        borderRadius: BorderRadius.circular(AppRadius.radiusLg),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 23,
            child: Row(
              children: [
                Text(
                  '${selected.year}년 ${selected.month}월 ${selected.day}일'
                  '(${_weekdays[selected.weekday - 1]})',
                  style: AppTypography.bodyMdM.copyWith(
                    color: const Color(0xFF2F2F2F),
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: widget.onTapAll,
                  behavior: HitTestBehavior.opaque,
                  child: Text(
                    '전체보기',
                    style: AppTypography.btnSm.copyWith(
                      color: AppColors.foregroundQuaternary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 48,
            child: LayoutBuilder(
              builder: (context, constraints) {
                _extent = constraints.maxWidth / WeekCalendarCard.visibleDays;
                _controller ??= ScrollController(
                  initialScrollOffset: _indexOf(selected) * _extent,
                );
                return ListView.builder(
                  key: const ValueKey('week-calendar-list'),
                  controller: _controller,
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  itemExtent: _extent,
                  itemCount: WeekCalendarCard.pastDays + 1,
                  itemBuilder: (context, index) {
                    final date = _today.subtract(Duration(days: index));
                    final isSelected = date == selected;
                    return CalendarDayCell(
                      key: ValueKey('week-calendar-${date.month}-${date.day}'),
                      label: index == 0 ? 'TODAY' : '${date.day}',
                      labelStyle: AppTypography.bodySmR.copyWith(
                        color: isSelected
                            ? AppColors.foregroundPrimary
                            : AppColors.neutralsEmphasis,
                        fontWeight: isSelected ? FontWeight.w700 : null,
                      ),
                      score: widget.scores[date],
                      onTap: widget.onSelect == null || isSelected
                          ? null
                          : () => widget.onSelect!(date),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
