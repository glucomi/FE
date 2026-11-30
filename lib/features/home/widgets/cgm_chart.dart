import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:glucomi/design_system/tokens/app_tokens.dart';
import 'package:glucomi/features/home/home_models.dart';

/// 홈 CGM 그래프
///
/// - 한 손가락 드래그: 좌우 이동
/// - 두 손가락 핀치: 확대/축소 (1~6시간)
/// - 탭: 가장 가까운 혈당값 선택 → 말풍선 표시
/// - 이동/확대 중에는 선택 해제
/// - 기록 아이콘 탭: [onTapRecord] (오늘의 기록에서 해당 항목으로 이동)
/// - 말풍선 '+' 탭: [onAddRecordAt] (그 시각으로 멀티탭 열기)
class CgmChart extends StatefulWidget {
  const CgmChart({
    super.key,
    required this.points,
    this.records = const [],
    this.targetMin = 70,
    this.targetMax = 140,
    this.now,
    this.onInteractionChanged,
    this.onTapRecord,
    this.onAddRecordAt,
  });

  final List<CgmPoint> points;

  /// 그래프 위 기록 아이콘을 탭했을 때 (MO-HOME-010 13번)
  final ValueChanged<DailyRecord>? onTapRecord;

  /// 말풍선 '+' 를 탭했을 때 — 선택한 지점의 시각 (MO-HOME-010 13번 툴팁 [2])
  final ValueChanged<DateTime>? onAddRecordAt;

  /// 그래프를 손가락으로 누르고 있는 동안 true
  /// (홈 스크롤이 그래프 드래그/핀치를 가로채지 않도록 부모에서 스크롤을 잠금)
  final ValueChanged<bool>? onInteractionChanged;

  /// 그래프 위에 아이콘으로 표시할 기록
  final List<DailyRecord> records;
  final int targetMin;
  final int targetMax;

  /// 데이터가 없을 때 x축 기준 시각
  final DateTime? now;

  // Figma chart 크기 (326 x 184)
  static const double height = 184;
  static const double plotLeft = 28;
  static const double plotTop = 6.5;
  static const double plotBottom = 147.5;
  static const double axisBottom = 154;
  static const double minGlucose = 50;
  static const double maxGlucose = 200;
  static const double veryHigh = 180;

  static const double minVisibleHours = 1;
  static const double maxVisibleHours = 6;

  /// 처음 한 화면에 보여줄 시간 (그래프 테스트 화면과 동일하게 3시간)
  static const double defaultVisibleHours = 3;

  @override
  State<CgmChart> createState() => _CgmChartState();
}

class _CgmChartState extends State<CgmChart> {
  int? _selectedIndex;

  // 데이터 시작점에서 몇 시간 이동했는지
  double _offsetHours = 0;
  double _visibleHours = CgmChart.defaultVisibleHours;

  double _scaleStartVisibleHours = CgmChart.defaultVisibleHours;
  double _scaleFocalHour = 0;
  bool _pinching = false;
  double _pinchBaseScale = 1;

  @override
  void initState() {
    super.initState();
    // 데이터가 없으면 Figma처럼 최근 5시간 눈금만 표시
    if (widget.points.isEmpty) _visibleHours = _emptyVisibleHours;
    // 처음에는 가장 최근 데이터가 보이도록
    _offsetHours = _maxOffset;
  }

  @override
  void didUpdateWidget(covariant CgmChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.points != widget.points) {
      _selectedIndex = null;
      _visibleHours = widget.points.isEmpty
          ? _emptyVisibleHours
          : CgmChart.defaultVisibleHours;
      _offsetHours = _maxOffset;
    }
  }

  DateTime get _domainStart {
    if (widget.points.isNotEmpty) return widget.points.first.time;
    final now = widget.now ?? DateTime.now();
    final end = DateTime(now.year, now.month, now.day, now.hour + 1);
    return end.subtract(const Duration(hours: 5));
  }

  static const double _emptyVisibleHours = 5;

  double get _totalHours {
    if (widget.points.length < 2) return 0;
    return widget.points.last.time
            .difference(widget.points.first.time)
            .inMilliseconds /
        Duration.millisecondsPerHour;
  }

  double get _maxOffset => math.max(0, _totalHours - _visibleHours);

  _ChartGeometry _geometry(Size size) => _ChartGeometry(
    size: size,
    start: _domainStart.add(
      Duration(
        milliseconds: (_offsetHours * Duration.millisecondsPerHour).round(),
      ),
    ),
    visibleHours: _visibleHours,
  );

  void _select(Offset position, Size size) {
    if (widget.points.isEmpty) return;
    final geometry = _geometry(size);
    final touchX = position.dx.clamp(CgmChart.plotLeft, size.width);

    int? closest;
    var closestDistance = double.infinity;
    for (var i = 0; i < widget.points.length; i++) {
      final point = widget.points[i];
      if (!geometry.contains(point.time)) continue;
      final distance = (geometry.xForTime(point.time) - touchX).abs();
      if (distance < closestDistance) {
        closestDistance = distance;
        closest = i;
      }
    }
    if (closest == null) return;
    setState(() => _selectedIndex = closest);
  }

  /// 탭 위치에 따라 말풍선 '+' → 기록 아이콘 → 혈당값 선택 순으로 처리
  /// (그래프 제스처가 먼저 이겨서 자식 위젯은 탭을 못 받음)
  void _onTap(Offset position, Size size) {
    final geometry = _geometry(size);
    final selected = _selectedIndex;
    if (selected != null &&
        widget.onAddRecordAt != null &&
        geometry.contains(widget.points[selected].time)) {
      final point = widget.points[selected];
      final rect = _Tooltip.addButtonRect(
        _Tooltip.originFor(
          Offset(
            geometry.xForTime(point.time),
            _ChartGeometry.yForValue(point.value),
          ),
          size.width,
        ),
      );
      if (rect.inflate(8).contains(position)) {
        widget.onAddRecordAt!(point.time);
        return;
      }
    }
    if (widget.onTapRecord != null) {
      for (final marker in _markers(geometry).reversed) {
        if (marker.rect.inflate(6).contains(position)) {
          widget.onTapRecord!(marker.record);
          return;
        }
      }
    }
    _select(position, size);
  }

  /// 기록 시각에 CGM 값이 있으면 곡선 위, 없으면 x축 위에 아이콘을 둠
  List<({DailyRecord record, Rect rect})> _markers(_ChartGeometry geometry) {
    final result = <({DailyRecord record, Rect rect})>[];
    for (final record in widget.records) {
      if (!geometry.contains(record.time)) continue;
      final value = _valueNear(record.time);
      final y = value == null
          ? CgmChart.plotBottom
          : _ChartGeometry.yForValue(value);
      result.add((
        record: record,
        rect: Rect.fromCenter(
          center: Offset(geometry.xForTime(record.time), y),
          width: 24,
          height: 24,
        ),
      ));
    }
    return result;
  }

  /// 앞뒤 측정값이 이 간격보다 멀면 그 시각엔 CGM 값이 없다고 봄 (결측 구간)
  static const Duration _gapThreshold = Duration(minutes: 15);

  double? _valueNear(DateTime time) {
    final points = widget.points;
    if (points.isEmpty) return null;
    if (time.isBefore(points.first.time) || time.isAfter(points.last.time)) {
      return null;
    }
    for (var i = 0; i < points.length; i++) {
      if (points[i].time.isAtSameMomentAs(time)) return points[i].value;
      if (points[i].time.isAfter(time)) {
        final a = points[i - 1];
        final b = points[i];
        if (b.time.difference(a.time) > _gapThreshold) return null;
        return _valueAt(time);
      }
    }
    return null;
  }

  // 손가락 하나로 거의 움직이지 않고 뗐으면 탭으로 처리
  Offset? _tapPosition;
  double _tapTravel = 0;
  bool _multiTouchSeen = false;

  void _onScaleEnd(ScaleEndDetails details, Size size) {
    // 손가락이 아직 남아 있으면 (핀치 중 한 손가락만 뗀 경우) 계속 이어지는 제스처
    if (details.pointerCount > 0 || _activePointers > 1) return;
    final position = _tapPosition;
    if (position != null && !_multiTouchSeen && _tapTravel < kTouchSlop) {
      _onTap(position, size);
    }
    _pinching = false;
  }

  void _onScaleStart(ScaleStartDetails details, Size size) {
    if (details.pointerCount >= 2) _multiTouchSeen = true;
    _tapPosition ??= details.localFocalPoint;
    final plotWidth = size.width - CgmChart.plotLeft;
    if (plotWidth <= 0) return;
    _scaleStartVisibleHours = _visibleHours;
    _pinching = details.pointerCount >= 2;
    _pinchBaseScale = 1;
    final ratio = ((details.localFocalPoint.dx - CgmChart.plotLeft) / plotWidth)
        .clamp(0.0, 1.0);
    _scaleFocalHour = _offsetHours + ratio * _visibleHours;
  }

  void _onScaleUpdate(ScaleUpdateDetails details, Size size) {
    if (details.pointerCount >= 2) _multiTouchSeen = true;
    _tapTravel += details.focalPointDelta.distance;
    if (widget.points.length < 2) return;
    final plotWidth = size.width - CgmChart.plotLeft;
    if (plotWidth <= 0) return;

    // 두 손가락 → 확대/축소 (핀치 중심 시각을 고정)
    if (details.pointerCount >= 2) {
      if (!_pinching) {
        // 한 손가락으로 시작했다가 두 번째 손가락이 닿은 순간을 기준으로 삼음
        _pinching = true;
        _pinchBaseScale = details.scale;
        _scaleStartVisibleHours = _visibleHours;
        final ratio =
            ((details.localFocalPoint.dx - CgmChart.plotLeft) / plotWidth)
                .clamp(0.0, 1.0);
        _scaleFocalHour = _offsetHours + ratio * _visibleHours;
      }
      final maxHours = math.min(
        CgmChart.maxVisibleHours,
        math.max(CgmChart.minVisibleHours, _totalHours),
      );
      final scale = details.scale / _pinchBaseScale;
      final visible = (_scaleStartVisibleHours / scale)
          .clamp(CgmChart.minVisibleHours, maxHours)
          .toDouble();
      final ratio =
          ((details.localFocalPoint.dx - CgmChart.plotLeft) / plotWidth)
              .clamp(0.0, 1.0);
      final offset = (_scaleFocalHour - ratio * visible)
          .clamp(0.0, math.max(0.0, _totalHours - visible))
          .toDouble();
      setState(() {
        _visibleHours = visible;
        _offsetHours = offset;
        _selectedIndex = null;
      });
      return;
    }

    // 한 손가락 → 좌우 이동
    _pinching = false;
    final deltaHours = -(details.focalPointDelta.dx / plotWidth) * _visibleHours;
    setState(() {
      _offsetHours = (_offsetHours + deltaHours).clamp(0.0, _maxOffset);
      _selectedIndex = null;
    });
  }

  int _activePointers = 0;

  void _pointerChanged(int delta) {
    final wasActive = _activePointers > 0;
    _activePointers = math.max(0, _activePointers + delta);
    // 한 번이라도 두 손가락이 닿았으면 탭으로 보지 않음
    if (_activePointers >= 2) _multiTouchSeen = true;
    final isActive = _activePointers > 0;
    if (!isActive) {
      // Listener가 인식기보다 먼저 호출되므로, 인식기가 onEnd를 처리한 뒤 초기화
      scheduleMicrotask(() {
        if (_activePointers > 0) return;
        _tapPosition = null;
        _tapTravel = 0;
        _multiTouchSeen = false;
        _pinching = false;
      });
    }
    if (wasActive != isActive) widget.onInteractionChanged?.call(isActive);
  }

  double _valueAt(DateTime time) {
    final points = widget.points;
    if (points.isEmpty) return 0;
    if (!time.isAfter(points.first.time)) return points.first.value;
    for (var i = 1; i < points.length; i++) {
      final b = points[i];
      if (!time.isAfter(b.time)) {
        final a = points[i - 1];
        final span = b.time.difference(a.time).inMilliseconds;
        final t = span == 0 ? 0 : time.difference(a.time).inMilliseconds / span;
        return a.value + (b.value - a.value) * t;
      }
    }
    return points.last.value;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: CgmChart.height,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, CgmChart.height);
          final geometry = _geometry(size);
          final selected = _selectedIndex;

          return Listener(
            onPointerDown: (_) => _pointerChanged(1),
            onPointerUp: (_) => _pointerChanged(-1),
            onPointerCancel: (_) => _pointerChanged(-1),
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              gestures: {
                _ChartScaleGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      _ChartScaleGestureRecognizer
                    >(
                      () => _ChartScaleGestureRecognizer(),
                      (recognizer) {
                        recognizer.onStart = (details) =>
                            _onScaleStart(details, size);
                        recognizer.onUpdate = (details) =>
                            _onScaleUpdate(details, size);
                        recognizer.onEnd = (details) =>
                            _onScaleEnd(details, size);
                      },
                    ),
              },
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  CustomPaint(
                    size: size,
                    painter: _CgmChartPainter(
                      points: widget.points,
                      geometry: geometry,
                      selectedIndex: selected,
                      targetMin: widget.targetMin.toDouble(),
                      targetMax: widget.targetMax.toDouble(),
                    ),
                  ),
                  if (widget.points.isEmpty)
                    const Positioned(
                      left: CgmChart.plotLeft,
                      right: 0,
                      top: 56,
                      child: _EmptyMessage(),
                    ),
                  for (final marker in _markers(geometry))
                    Positioned.fromRect(
                      rect: marker.rect,
                      child: IgnorePointer(
                        child: _RecordMarker(marker.record.type),
                      ),
                    ),
                  if (selected != null &&
                      geometry.contains(widget.points[selected].time))
                    _Tooltip(
                      point: widget.points[selected],
                      previous: selected > 0 ? widget.points[selected - 1] : null,
                      color: _colorFor(
                        widget.points[selected].value,
                        widget.targetMin.toDouble(),
                        widget.targetMax.toDouble(),
                      ),
                      anchor: Offset(
                        geometry.xForTime(widget.points[selected].time),
                        _ChartGeometry.yForValue(widget.points[selected].value),
                      ),
                      chartWidth: size.width,
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

Color _colorFor(double value, double targetMin, double targetMax) {
  if (value < targetMin || value > CgmChart.veryHigh) {
    return AppColors.statusError;
  }
  if (value > targetMax) return AppColors.statusWarning;
  return AppColors.accentsBrand;
}

/// 시간/값 → 화면 좌표 변환
class _ChartGeometry {
  const _ChartGeometry({
    required this.size,
    required this.start,
    required this.visibleHours,
  });

  final Size size;
  final DateTime start;
  final double visibleHours;

  DateTime get end => start.add(
    Duration(milliseconds: (visibleHours * Duration.millisecondsPerHour).round()),
  );

  double get plotWidth => size.width - CgmChart.plotLeft;

  bool contains(DateTime time) => !time.isBefore(start) && !time.isAfter(end);

  double xForTime(DateTime time) {
    final hours =
        time.difference(start).inMilliseconds / Duration.millisecondsPerHour;
    return CgmChart.plotLeft + hours / visibleHours * plotWidth;
  }

  static double yForValue(double value) {
    const range = CgmChart.maxGlucose - CgmChart.minGlucose;
    const height = CgmChart.plotBottom - CgmChart.plotTop;
    return CgmChart.plotTop + (CgmChart.maxGlucose - value) / range * height;
  }
}

class _CgmChartPainter extends CustomPainter {
  _CgmChartPainter({
    required this.points,
    required this.geometry,
    required this.selectedIndex,
    required this.targetMin,
    required this.targetMax,
  });

  final List<CgmPoint> points;
  final _ChartGeometry geometry;
  final int? selectedIndex;
  final double targetMin;
  final double targetMax;

  static const Color _grid = AppColors.gray200;

  @override
  void paint(Canvas canvas, Size size) {
    final left = CgmChart.plotLeft;
    final right = size.width;
    final top = CgmChart.plotTop;
    final bottom = CgmChart.plotBottom;
    final gridPaint = Paint()
      ..color = _grid
      ..strokeWidth = 1;

    // 목표 범위 영역 (오른쪽 끝은 흐리게)
    final bandTop = _ChartGeometry.yForValue(targetMax);
    final bandBottom = _ChartGeometry.yForValue(targetMin);
    final bandRect = Rect.fromLTRB(left, bandTop, right, bandBottom);
    canvas.drawRect(
      bandRect,
      Paint()
        ..shader = LinearGradient(
          colors: [
            AppColors.accentsBrand.withValues(alpha: 0.05),
            AppColors.accentsBrand.withValues(alpha: 0.05),
            AppColors.accentsBrand.withValues(alpha: 0),
          ],
          stops: const [0, 0.883, 1],
        ).createShader(bandRect),
    );

    // y축 눈금 + 가로 점선
    for (final value in const [200.0, 150.0, 100.0, 50.0]) {
      final y = _ChartGeometry.yForValue(value);
      _dashedLine(canvas, Offset(left, y), Offset(right, y), gridPaint);
      _text(
        canvas,
        value.toInt().toString(),
        Offset(0, y - 9),
        width: 24,
      );
    }

    // y축 세로선
    canvas.drawLine(
      Offset(left, top - 0.5),
      Offset(left, bottom),
      gridPaint,
    );

    // 정시마다 세로 점선 + 시각
    var hour = DateTime(
      geometry.start.year,
      geometry.start.month,
      geometry.start.day,
      geometry.start.hour,
    );
    if (hour.isBefore(geometry.start)) hour = hour.add(const Duration(hours: 1));
    while (!hour.isAfter(geometry.end)) {
      final x = geometry.xForTime(hour);
      if (x > left + 1) {
        _dashedLine(canvas, Offset(x, top), Offset(x, bottom), gridPaint);
      }
      final label = '${hour.hour.toString().padLeft(2, '0')}시';
      final painter = _layout(label);
      final labelX = (x - painter.width / 2).clamp(
        left - 4,
        right - painter.width,
      );
      painter.paint(canvas, Offset(labelX, CgmChart.axisBottom + 12));
      hour = hour.add(const Duration(hours: 1));
    }

    if (points.isEmpty) return;

    // 혈당 곡선 — 구간별 색 (저혈당·고혈당 빨강, 주의 주황, 정상 초록)
    final offsets = [
      for (final p in points)
        Offset(geometry.xForTime(p.time), _ChartGeometry.yForValue(p.value)),
    ];
    final path = _smoothPath(offsets);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(left, 0, right, CgmChart.axisBottom));

    void band(double fromValue, double toValue, Color color) {
      canvas.save();
      canvas.clipRect(
        Rect.fromLTRB(
          left,
          _ChartGeometry.yForValue(toValue),
          right,
          _ChartGeometry.yForValue(fromValue),
        ),
      );
      canvas.drawPath(path, line..color = color);
      canvas.restore();
    }

    band(-1000, targetMin, AppColors.statusError);
    band(targetMin, targetMax, AppColors.accentsBrand);
    band(targetMax, CgmChart.veryHigh, AppColors.statusWarning);
    band(CgmChart.veryHigh, 1000, AppColors.statusError);
    canvas.restore();

    // 선택된 점
    final index = selectedIndex;
    if (index != null && geometry.contains(points[index].time)) {
      final offset = offsets[index];
      final color = _colorFor(points[index].value, targetMin, targetMax);
      _dashedLine(
        canvas,
        Offset(offset.dx, top),
        Offset(offset.dx, bottom),
        Paint()
          ..color = color
          ..strokeWidth = 1.5,
        dash: 2,
        gap: 4,
      );
      canvas.drawCircle(offset, 8, Paint()..color = Colors.white);
      canvas.drawCircle(offset, 5.5, Paint()..color = color);
    }
  }

  TextPainter _layout(String text) => TextPainter(
    text: TextSpan(
      text: text,
      style: AppTypography.labelMeta.copyWith(
        color: AppColors.foregroundTertiary,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  void _text(Canvas canvas, String text, Offset offset, {double? width}) {
    final painter = _layout(text);
    painter.paint(canvas, offset);
  }

  void _dashedLine(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint paint, {
    double dash = 3,
    double gap = 3,
  }) {
    final diff = end - start;
    final total = diff.distance;
    if (total == 0) return;
    final direction = diff / total;
    var current = 0.0;
    while (current < total) {
      final segmentEnd = math.min(current + dash, total);
      canvas.drawLine(
        start + direction * current,
        start + direction * segmentEnd,
        paint,
      );
      current += dash + gap;
    }
  }

  Path _smoothPath(List<Offset> offsets) {
    final path = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    if (offsets.length == 1) return path;
    for (var i = 0; i < offsets.length - 1; i++) {
      final current = offsets[i];
      final next = offsets[i + 1];
      final middle = Offset(
        (current.dx + next.dx) / 2,
        (current.dy + next.dy) / 2,
      );
      path.quadraticBezierTo(current.dx, current.dy, middle.dx, middle.dy);
    }
    final beforeLast = offsets[offsets.length - 2];
    path.quadraticBezierTo(
      beforeLast.dx,
      beforeLast.dy,
      offsets.last.dx,
      offsets.last.dy,
    );
    return path;
  }

  @override
  bool shouldRepaint(covariant _CgmChartPainter old) =>
      old.points != points ||
      old.selectedIndex != selectedIndex ||
      old.geometry.start != geometry.start ||
      old.geometry.visibleHours != geometry.visibleHours ||
      old.geometry.size != geometry.size ||
      old.targetMin != targetMin ||
      old.targetMax != targetMax;
}

class _EmptyMessage extends StatelessWidget {
  const _EmptyMessage();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          '기록이 없습니다',
          style: AppTypography.bodyMdM.copyWith(
            color: AppColors.foregroundSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.spacing05),
        Text(
          '기록을 추가해주세요',
          style: AppTypography.bodySmR.copyWith(
            color: AppColors.foregroundTertiary,
          ),
        ),
      ],
    );
  }
}

/// 그래프 위 기록 아이콘 (흰 원 + 12px 아이콘)
class _RecordMarker extends StatelessWidget {
  const _RecordMarker(this.type);

  final DailyRecordType type;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.foregroundOnAccent,
        shape: BoxShape.circle,
        boxShadow: AppShadows.defaultShadow,
      ),
      child: SvgPicture.asset(
        type.iconAsset,
        width: 12,
        height: 12,
        colorFilter: const ColorFilter.mode(
          AppColors.foregroundSecondary,
          BlendMode.srcIn,
        ),
      ),
    );
  }
}

/// 선택한 혈당값 말풍선
class _Tooltip extends StatelessWidget {
  const _Tooltip({
    required this.point,
    required this.previous,
    required this.color,
    required this.anchor,
    required this.chartWidth,
  });

  final CgmPoint point;
  final CgmPoint? previous;
  final Color color;
  final Offset anchor;
  final double chartWidth;

  // MO-HOME-010 13번 툴팁 인터랙션: 폭 108
  static const double _width = 108;
  static const double _height = 58;

  /// press 지점에 말풍선 왼쪽 위 모서리를 붙여 오른쪽·아래로 펼침.
  /// 오른쪽 공간이 폭보다 모자라면 오른쪽 위 모서리 기준(왼쪽으로 펼침),
  /// 아래 공간이 모자라면 그래프 프레임 안으로 올림
  static Offset originFor(Offset anchor, double chartWidth) {
    var left = anchor.dx;
    if (left + _width > chartWidth) left = anchor.dx - _width;
    left = left.clamp(0.0, math.max(0.0, chartWidth - _width)).toDouble();
    final top = anchor.dy
        .clamp(0.0, CgmChart.height - _height)
        .toDouble();
    return Offset(left, top);
  }

  /// 말풍선 오른쪽 아래 '+' 버튼 영역 (그래프 좌표)
  static Rect addButtonRect(Offset origin) => Rect.fromLTWH(
    origin.dx + _width - 7 - 20,
    origin.dy + _height - 7 - 20,
    20,
    20,
  );

  @override
  Widget build(BuildContext context) {
    var arrow = '→';
    if (previous != null) {
      final diff = point.value - previous!.value;
      if (diff >= 5) {
        arrow = '↑';
      } else if (diff <= -5) {
        arrow = '↓';
      }
    }

    final origin = originFor(anchor, chartWidth);

    final hour = point.time.hour;
    final displayHour = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
    final time =
        '${hour >= 12 ? '오후' : '오전'} ${displayHour.toString().padLeft(2, '0')}:'
        '${point.time.minute.toString().padLeft(2, '0')}';

    return Positioned(
      left: origin.dx,
      top: origin.dy,
      child: IgnorePointer(
        child: Container(
          width: _width,
          height: _height,
          padding: const EdgeInsets.fromLTRB(12, 7, 7, 7),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${point.value.round()} $arrow',
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamilySans,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                          color: AppColors.foregroundOnAccent,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(
                          'mg/dl',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamilySans,
                            fontSize: 10,
                            color: Colors.white.withValues(alpha: 0.8),
                          ),
                        ),
                      ),
                    ],
                  ),
                  ),
                  const Spacer(),
                  Text(
                    time,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamilySans,
                      fontSize: 10,
                      color: Colors.white.withValues(alpha: 0.78),
                    ),
                  ),
                ],
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 20,
                  height: 20,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.add_rounded, size: 14, color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 그래프 위에서 시작한 제스처는 바로 그래프가 가져감
/// (홈 화면 세로 스크롤이 핀치/드래그를 가로채지 않도록)
class _ChartScaleGestureRecognizer extends ScaleGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}
