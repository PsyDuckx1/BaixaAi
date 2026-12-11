import 'package:material_ui/material_ui.dart';

import '../models/media_format.dart';

class FormatSelector extends StatelessWidget {
  const FormatSelector({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final MediaFormat selected;
  final ValueChanged<MediaFormat> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      children: MediaFormat.values.map((format) {
        final isSelected = format == selected;
        final icon = format == MediaFormat.mp4
            ? Icons.videocam_rounded
            : Icons.audiotrack_rounded;

        return ChoiceChip(
          avatar: Icon(
            icon,
            size: 18,
            color: isSelected
                ? Theme.of(context).colorScheme.onSecondaryContainer
                : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          label: Text(format.label),
          selected: isSelected,
          onSelected: (_) => onChanged(format),
        );
      }).toList(),
    );
  }
}
