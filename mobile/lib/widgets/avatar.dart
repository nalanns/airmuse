import 'package:material_ui/material_ui.dart';

import '../theme.dart';

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, this.size = 44});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final sum = name.codeUnits.fold(0, (total, unit) => total + unit);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: noteColors[sum % noteColors.length], shape: BoxShape.circle),
      child: ExcludeSemantics(
        child: Text(
          name.isEmpty ? '' : name.characters.first.toUpperCase(),
          style: heading(size * 0.44, color: ink),
        ),
      ),
    );
  }
}
