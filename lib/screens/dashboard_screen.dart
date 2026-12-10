import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/transaction_database.dart';
import '../models/expense_transaction.dart';
import '../services/mpesa_parser.dart';
import '../services/sms_sync_service.dart';

enum _Period {
  daily('Daily', 'yesterday'),
  weekly('Weekly', 'last week'),
  monthly('Monthly', 'last month');

  const _Period(this.label, this.compareLabel);
  final String label;
  final String compareLabel;
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _db = TransactionDatabase();
  final _sms = SmsSyncService();
  final _parser = MpesaParser();
  List<ExpenseTransaction> _items = const [];
  _Period _period = _Period.weekly;
  ExpenseCategory? _category;
  bool _ready = false;
  bool _syncing = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    await _refresh();
    if (!mounted) return;
    setState(() => _ready = true);
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    if (prefs.getBool('sms_prompt_seen') != true) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _showPermissionDialog(),
      );
    } else if (await _sms.hasPermission()) {
      await _listenForSms();
      await _scanInbox();
    }
  }

  Future<void> _showPermissionDialog() async {
    if (!mounted) return;
    final allow = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _PermissionDialog(),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('sms_prompt_seen', true);
    if (allow == true) {
      await _requestAndSync();
    } else if (mounted) {
      setState(
        () => _status = 'SMS access denied. Totals remain at KSH 0 until access is granted.',
      );
    }
  }

  Future<void> _requestAndSync() async {
    if (!await _sms.requestPermission()) {
      if (mounted) {
        setState(
          () => _status = 'SMS access denied. Totals remain at KSH 0 until access is granted.',
        );
        _message('SMS access was not granted.');
      }
      return;
    }
    await _listenForSms();
    await _scanInbox();
  }

  Future<void> _listenForSms() async =>
      _sms.listen((message) => _processMessage(message));

  Future<void> _processMessage(SmsMessage message) async {
    final item = _parser.parse(
      address: message.address ?? '',
      body: message.body ?? '',
      occurredAt: _smsDate(message.date),
    );
    if (item == null) return;
    await _db.insert(item);
    await _refresh();
    if (mounted) setState(() => _status = 'New outgoing M-Pesa expense saved');
  }

  Future<void> _scanInbox() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      final messages = await _sms.scanInbox();
      var added = 0;
      for (final message in messages) {
        final item = _parser.parse(
          address: message.address ?? '',
          body: message.body ?? '',
          occurredAt: _smsDate(message.date),
        );
        if (item != null && await _db.insert(item)) added++;
      }
      await _refresh();
      if (mounted) {
        setState(
          () => _status = added > 0
              ? 'Scanned SMS inbox • $added outgoing M-Pesa expenses added'
              : 'No outgoing M-Pesa transactions found in SMS inbox.',
        );
      }
    } catch (_) {
      if (mounted) _message('Could not read SMS. Local data is unchanged.');
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _syncPressed() async {
    if (!await _sms.hasPermission()) {
      if (!await _sms.requestPermission()) {
        if (mounted) _message('Allow SMS access to sync M-Pesa messages.');
        return;
      }
      await _listenForSms();
    }
    await _scanInbox();
  }

  Future<void> _refresh() async {
    final values = await _db.getAll();
    if (mounted) setState(() => _items = values);
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  DateTime _smsDate(int? timestamp) => timestamp == null || timestamp <= 0
      ? DateTime.now()
      : DateTime.fromMillisecondsSinceEpoch(timestamp);

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final now = DateTime.now();
    final start = _startOf(now, _period);
    final end = _nextOf(start, _period);
    final previous = _previousOf(start, _period);
    final currentItems = _inRange(start, end);
    final previousTotal = _sum(_inRange(previous, start));
    final total = _sum(currentItems);
    final change = previousTotal == 0
        ? null
        : (total - previousTotal) / previousTotal * 100;
    final recent = currentItems.toList()
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    final chart = _chart(start, previous, now);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const Expanded(
              child: Text(
                'Expenditure Tracker',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
              ),
            ),
            const _OfflineBadge(),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Sync SMS',
            onPressed: _syncing ? null : _syncPressed,
            icon: _syncing
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          SegmentedButton<_Period>(
            showSelectedIcon: false,
            segments: _Period.values
                .map((p) => ButtonSegment(value: p, label: Text(p.label)))
                .toList(),
            selected: {_period},
            onSelectionChanged: (selection) =>
                setState(() => _period = selection.first),
          ),
          const SizedBox(height: 15),
          _Filters(
            selected: _category,
            onChange: (value) => setState(() => _category = value),
          ),
          const SizedBox(height: 16),
          _Summary(
            title: '${_period.label} Outgoing Spend',
            amount: _ksh(total),
            change: change,
            comparison: _period.compareLabel,
            count: currentItems.length,
          ),
          const SizedBox(height: 18),
          _ComparisonChart(
            period: _period,
            data: chart,
            current: total,
            previous: previousTotal,
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Recent Outgoing M-Pesa',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                '${math.min(recent.length, 6)} shown',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (recent.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'No outgoing M-Pesa transactions yet. Grant SMS access or tap Sync SMS to scan your messages.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            ...recent.take(6).map((item) => _TransactionRow(item: item)),
          const SizedBox(height: 12),
          Center(
            child: Text(
              _status ??
                  '${_items.length} local outgoing M-Pesa transactions • Deposits excluded',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<ExpenseTransaction> _inRange(DateTime start, DateTime end) => _items
      .where(
        (item) =>
            (_category == null || item.category == _category) &&
            !item.occurredAt.isBefore(start) &&
            item.occurredAt.isBefore(end),
      )
      .toList(growable: false);

  double _sum(List<ExpenseTransaction> items) =>
      items.fold(0, (sum, item) => sum + item.amount);

  DateTime _startOf(DateTime date, _Period period) {
    if (period == _Period.daily) {
      return DateTime(date.year, date.month, date.day);
    }
    if (period == _Period.monthly) {
      return DateTime(date.year, date.month);
    }
    final day = DateTime(date.year, date.month, date.day);
    return day.subtract(Duration(days: day.weekday - DateTime.monday));
  }

  DateTime _nextOf(DateTime start, _Period period) => switch (period) {
    _Period.daily => start.add(const Duration(days: 1)),
    _Period.weekly => start.add(const Duration(days: 7)),
    _Period.monthly => DateTime(start.year, start.month + 1),
  };

  DateTime _previousOf(DateTime start, _Period period) => switch (period) {
    _Period.daily => start.subtract(const Duration(days: 1)),
    _Period.weekly => start.subtract(const Duration(days: 7)),
    _Period.monthly => DateTime(start.year, start.month - 1),
  };

  _ChartData _chart(DateTime start, DateTime previous, DateTime now) {
    final count = switch (_period) {
      _Period.daily => 6,
      _Period.weekly => 7,
      _Period.monthly => DateUtils.getDaysInMonth(now.year, now.month),
    };
    final step = _period == _Period.daily
        ? const Duration(hours: 4)
        : const Duration(days: 1);
    List<FlSpot> build(DateTime periodStart) {
      final boundary = _nextOf(periodStart, _period);
      return List.generate(count, (index) {
        final from = periodStart.add(
          Duration(milliseconds: step.inMilliseconds * index),
        );
        final until = from.add(step);
        if (!from.isBefore(boundary)) return FlSpot(index.toDouble(), 0);
        return FlSpot(
          index.toDouble(),
          _sum(_inRange(from, until.isAfter(boundary) ? boundary : until)),
        );
      });
    }

    final current = build(start);
    final prior = build(previous);
    final peak = [
      ...current,
      ...prior,
    ].fold<double>(0, (max, spot) => math.max(max, spot.y));
    return _ChartData(
      current,
      prior,
      math.max(1000, ((peak / 1000).ceil() + 1) * 1000),
    );
  }
}

String _ksh(num amount) =>
    'KSH ${NumberFormat('#,##0', 'en_KE').format(amount.round())}';

class _ChartData {
  const _ChartData(this.current, this.previous, this.maxY);
  final List<FlSpot> current;
  final List<FlSpot> previous;
  final double maxY;
}

class _OfflineBadge extends StatelessWidget {
  const _OfflineBadge();
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_off, size: 14, color: colors.secondary),
          const SizedBox(width: 4),
          Text(
            'Offline • Local Only',
            style: TextStyle(
              color: colors.secondary,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _Filters extends StatelessWidget {
  const _Filters({required this.selected, required this.onChange});
  final ExpenseCategory? selected;
  final ValueChanged<ExpenseCategory?> onChange;
  @override
  Widget build(BuildContext context) {
    final options = <ExpenseCategory?>[
      null,
      ExpenseCategory.sendMoney,
      ExpenseCategory.paybill,
      ExpenseCategory.buyGoods,
      ExpenseCategory.airtime,
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: options.map((category) {
          final chosen = category == selected;
          return Padding(
            padding: const EdgeInsets.only(right: 7),
            child: ChoiceChip(
              label: Text(category?.label ?? 'All Outgoing'),
              selected: chosen,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              backgroundColor: Colors.white,
              selectedColor: Theme.of(context).colorScheme.primary,
              side: BorderSide(
                color: chosen
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outlineVariant,
              ),
              labelStyle: TextStyle(
                color: chosen
                    ? Colors.white
                    : Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              onSelected: (_) => onChange(category),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.title,
    required this.amount,
    required this.change,
    required this.comparison,
    required this.count,
  });
  final String title;
  final String amount;
  final double? change;
  final String comparison;
  final int count;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final lower = change == null || change! <= 0;
    final accent = lower ? colors.primary : colors.tertiary;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Icon(
                Icons.account_balance_wallet_outlined,
                color: colors.secondary,
                size: 19,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            amount,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 30,
              height: 1.15,
              fontWeight: FontWeight.w800,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                change == null
                    ? Icons.remove
                    : lower
                    ? Icons.trending_down
                    : Icons.trending_up,
                color: accent,
                size: 17,
              ),
              const SizedBox(width: 4),
              Text(
                change == null
                    ? 'No previous spend'
                    : '${change! > 0 ? '+' : ''}${change!.round()}% vs $comparison',
                style: TextStyle(
                  color: accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Text(
            '$count outgoing M-Pesa transactions • Deposits excluded',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _ComparisonChart extends StatelessWidget {
  const _ComparisonChart({
    required this.period,
    required this.data,
    required this.current,
    required this.previous,
  });
  final _Period period;
  final _ChartData data;
  final double current;
  final double previous;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Period Comparison',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 3),
          Text(
            '${period.label} outgoing M-Pesa spend',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 165,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: (data.current.length - 1).toDouble(),
                minY: 0,
                maxY: data.maxY,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: data.maxY / 4,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: colors.surfaceContainerHigh,
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      interval: period == _Period.monthly ? 7 : 1,
                      getTitlesWidget: (value, meta) {
                        final index = value.round();
                        if (index != value ||
                            index < 0 ||
                            index >= data.current.length) {
                          return const SizedBox.shrink();
                        }
                        final label = switch (period) {
                          _Period.daily =>
                            '${(index * 4).toString().padLeft(2, '0')}:00',
                          _Period.weekly => DateFormat(
                            'E',
                          ).format(DateTime(2024, 1, index + 1)),
                          _Period.monthly =>
                            index % 7 == 0 ? '${index + 1}' : '',
                        };
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(
                            label,
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 9,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  handleBuiltInTouches: true,
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipItems: (spots) => spots
                        .map(
                          (spot) => LineTooltipItem(
                            '${spot.barIndex == 0 ? 'This period' : 'Previous period'}\n${_ksh(spot.y)}',
                            const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: data.current,
                    isCurved: true,
                    color: colors.primary,
                    barWidth: 3,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      color: colors.primary.withValues(alpha: 0.08),
                    ),
                  ),
                  LineChartBarData(
                    spots: data.previous,
                    isCurved: true,
                    color: const Color(0xFF7ADA95),
                    barWidth: 2,
                    dashArray: [5, 4],
                    dotData: const FlDotData(show: false),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 5,
            children: [
              _Legend(
                color: colors.primary,
                text: 'This period: ${_ksh(current)}',
              ),
              _Legend(
                color: const Color(0xFF7ADA95),
                text: 'Previous: ${_ksh(previous)}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.text});
  final Color color;
  final String text;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 5),
      Text(
        text,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({required this.item});
  final ExpenseTransaction item;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final date = item.occurredAt;
    final today = DateTime.now();
    final day = DateTime(date.year, date.month, date.day);
    final todayDate = DateTime(today.year, today.month, today.day);
    final time = DateFormat('HH:mm').format(date);
    final when = day == todayDate
        ? 'Today, $time'
        : day == todayDate.subtract(const Duration(days: 1))
        ? 'Yesterday, $time'
        : DateFormat('MMM d, HH:mm').format(date);
    final category = item.category == ExpenseCategory.buyGoods
        ? 'Buy Goods'
        : item.category.label;
    final icon = switch (item.category) {
      ExpenseCategory.sendMoney => Icons.send_to_mobile,
      ExpenseCategory.paybill => Icons.receipt_long,
      ExpenseCategory.buyGoods => Icons.shopping_bag_outlined,
      ExpenseCategory.airtime => Icons.cell_tower,
      ExpenseCategory.agentWithdrawal => Icons.local_atm_outlined,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: colors.primary, size: 20),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.merchant,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$category • $when',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '- ${_ksh(item.amount)}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionDialog extends StatelessWidget {
  const _PermissionDialog();
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(
                  Icons.mark_chat_read_outlined,
                  color: colors.primary,
                  size: 26,
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Allow SMS Access for M-Pesa Tracking',
              style: TextStyle(
                fontSize: 21,
                height: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Read M-Pesa messages on this device to track outgoing expenses. Received money, deposits and reversals are excluded.',
              style: TextStyle(
                color: colors.onSurfaceVariant,
                fontSize: 14,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.shield_outlined, size: 17, color: colors.secondary),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Your SMS stays on your phone. No data is sent online.',
                    style: TextStyle(color: colors.secondary, fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.lock_outline),
              label: const Text('Allow SMS Access'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: colors.primary,
              ),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Deny / Skip'),
            ),
          ],
        ),
      ),
    );
  }
}
