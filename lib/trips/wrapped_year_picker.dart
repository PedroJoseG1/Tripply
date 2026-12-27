import 'package:flutter/material.dart';
import '../l10n/tripply_strings.dart';

Future<int?> showWrappedYearPicker(
  BuildContext context, {
  required int earliestYear,
  required int selectedYear,
}) async {
  final current = DateTime.now().year;
  final choice = await showDialog<int>(
    context: context,
    builder: (context) {
      final colors = Theme.of(context).colorScheme;
      return AlertDialog(
        icon: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Icon(
            Icons.calendar_month_rounded,
            color: colors.onPrimaryContainer,
            size: 28,
          ),
        ),
        title: Text(
          tr('¿De qué año quieres tu Wrapped?'),
          textAlign: TextAlign.center,
        ),
        content: Text(
          earliestYear == current
              ? tr('El año actual está disponible.')
              : tr('Puedes elegir desde {0} hasta {1}.', [
                  earliestYear,
                  current,
                ]),
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          if (earliestYear < current)
            TextButton(
              onPressed: () => Navigator.pop(context, 0),
              child: Text(tr('Seleccionar otro año')),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(context, current),
            child: Text(tr('Año actual ({0})', [current])),
          ),
        ],
      );
    },
  );
  if (choice != 0 || !context.mounted) return choice;
  return showDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(tr('Seleccionar año del Wrapped')),
      content: SizedBox(
        width: 300,
        height: 300,
        child: YearPicker(
          firstDate: DateTime(earliestYear),
          lastDate: DateTime(current, 12, 31),
          selectedDate: DateTime(selectedYear.clamp(earliestYear, current)),
          onChanged: (date) => Navigator.pop(context, date.year),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancelar')),
        ),
      ],
    ),
  );
}
