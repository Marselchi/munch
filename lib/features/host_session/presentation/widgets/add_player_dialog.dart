import 'package:flutter/material.dart';

class AddPlayerDialog extends StatefulWidget {
  final String title;
  final void Function(String name, bool isOffline) onAdd;

  const AddPlayerDialog({
    super.key,
    required this.title,
    required this.onAdd,
  });

  static Future<void> show(
    BuildContext context, {
    String title = 'Добавить игрока',
    required void Function(String name, bool isOffline) onAdd,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => AddPlayerDialog(title: title, onAdd: onAdd),
    );
  }

  @override
  State<AddPlayerDialog> createState() => _AddPlayerDialogState();
}

class _AddPlayerDialogState extends State<AddPlayerDialog> {
  final _controller = TextEditingController();
  bool _isOffline = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    Navigator.of(context).pop();
    widget.onAdd(name.isEmpty ? 'Игрок' : name, _isOffline);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'Имя игрока',
              hintText: 'Например: Вася',
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            value: _isOffline,
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: const Text('Офлайн-игрок'),
            subtitle: const Text('Без телефона (не ждать подключения)'),
            onChanged: (val) {
              setState(() => _isOffline = val ?? false);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Добавить'),
        ),
      ],
    );
  }
}
