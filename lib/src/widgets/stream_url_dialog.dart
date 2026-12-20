import 'package:material_ui/material_ui.dart';

import '../services/stream_uri_service.dart';
import 'player_theme.dart';

sealed class UrlDialogAction {
  const UrlDialogAction();
}

final class UrlDialogLoad extends UrlDialogAction {
  const UrlDialogLoad(this.uri);
  final Uri uri;
}

final class UrlDialogClear extends UrlDialogAction {
  const UrlDialogClear();
}

class StreamUrlDialog extends StatefulWidget {
  const StreamUrlDialog({
    super.key,
    required this.initialUrl,
    required this.canClear,
  });

  final String initialUrl;
  final bool canClear;

  @override
  State<StreamUrlDialog> createState() => StreamUrlDialogState();
}

class StreamUrlDialogState extends State<StreamUrlDialog> {
  late final TextEditingController _controller;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialUrl);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = parseHlsStreamUri(_controller.text);
    if (parsed == null) {
      setState(() {
        _validationError = 'Enter a valid http:// or https:// URL.';
      });
      return;
    }
    Navigator.of(context).pop(UrlDialogLoad(parsed));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Open stream'),
      scrollable: true,
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Enter an authorized HLS stream URL. Any URL extension is supported.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'HLS Stream URL',
                hintText: 'https://example.com/stream/playlist',
                errorText: _validationError,
              ),
              onChanged: (_) {
                if (_validationError != null) {
                  setState(() => _validationError = null);
                }
              },
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.canClear)
          TextButton(
            onPressed: () => Navigator.of(context).pop(const UrlDialogClear()),
            child: const Text('Clear'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: playerAccent(context),
            foregroundColor: playerAccentScheme(context).onPrimary,
          ),
          onPressed: _submit,
          child: const Text('Play stream'),
        ),
      ],
    );
  }
}
