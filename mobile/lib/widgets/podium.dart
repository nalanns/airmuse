import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';
import 'avatar.dart';

const _steps = [
  (height: 132.0, color: amber),
  (height: 96.0, color: teal),
  (height: 72.0, color: coral),
];

class Podium extends StatelessWidget {
  const Podium({super.key, required this.rows, required this.username});

  final List<RankingRow> rows;
  final String? username;

  @override
  Widget build(BuildContext context) {
    final order = [
      for (final place in const [1, 0, 2])
        if (place < rows.length) place,
    ];
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final place in order)
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 130),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: _Step(
                  row: rows[place],
                  height: _steps[place].height,
                  color: _steps[place].color,
                  mine: rows[place].username == username,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.row, required this.height, required this.color, required this.mine});

  final RankingRow row;
  final double height;
  final Color color;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: mine ? Border.all(color: light, width: 3) : null,
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Avatar(name: row.username, size: 52),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          row.username,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 48, end: height),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 600),
          curve: Curves.easeOutBack,
          builder: (context, value, child) => SizedBox(height: value, child: child),
          child: Container(
            width: double.infinity,
            alignment: Alignment.topCenter,
            padding: const EdgeInsets.only(top: 14),
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Text('${row.points}', style: heading(22, color: ink)),
          ),
        ),
      ],
    );
  }
}
