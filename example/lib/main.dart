import 'dart:convert';

import 'package:astrio_player/astrio_player.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  await AstrioPlayer.initialize();
  runApp(const PlayerExampleApp());
}

class PlayerExampleApp extends StatelessWidget {
  const PlayerExampleApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Astrio Player example',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xffa33d14),
        brightness: Brightness.dark,
      ),
    ),
    home: const SourceEditor(),
  );
}

class SourceEditor extends StatefulWidget {
  const SourceEditor({super.key});
  @override
  State<SourceEditor> createState() => _SourceEditorState();
}

class _SourceEditorState extends State<SourceEditor> {
  final _form = GlobalKey<FormState>();
  final _url = TextEditingController();
  final _title = TextEditingController(text: 'My HLS stream');
  final _vtt = TextEditingController();
  final _sprite = TextEditingController();
  final _headers = TextEditingController(text: '{}');
  final _backups = TextEditingController();

  @override
  void dispose() {
    for (final controller in [
      _url,
      _title,
      _vtt,
      _sprite,
      _headers,
      _backups,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _validateUrl(String? value, {bool required = false}) {
    if (value == null || value.trim().isEmpty) {
      return required ? 'Enter an HLS URL' : null;
    }
    return parseHlsStreamUri(value.trim()) == null
        ? 'Enter a valid HTTP(S) URL'
        : null;
  }

  Map<String, String> _parseHeaders() {
    final decoded = jsonDecode(
      _headers.text.trim().isEmpty ? '{}' : _headers.text,
    );
    if (decoded is! Map ||
        decoded.keys.any((k) => k is! String) ||
        decoded.values.any((v) => v is! String)) {
      throw const FormatException(
        'Headers must be a JSON object with string values.',
      );
    }
    return Map<String, String>.from(decoded);
  }

  void _open() {
    if (!_form.currentState!.validate()) return;
    Map<String, String> headers;
    try {
      headers = _parseHeaders();
    } on Object {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'HTTP headers must be a valid JSON object with string values.',
          ),
        ),
      );
      return;
    }
    final source = StreamSource(
      title: _title.text.trim(),
      videoUri: Uri.parse(_url.text.trim()),
      vttUri: _vtt.text.trim().isEmpty ? null : Uri.parse(_vtt.text.trim()),
      spriteUri: _sprite.text.trim().isEmpty
          ? null
          : Uri.parse(_sprite.text.trim()),
      alternativeHosts: _backups.text
          .split(RegExp(r'[,\n]'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(),
      httpHeaders: headers,
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          body: AstrioPlayer(
            streamSource: source,
            config: const AstrioPlayerConfig(
              showBackButton: true,
              fullscreenOnMobile: true,
              // The parent source editor owns header and URL changes.
              showUrlSettings: false,
              debugLogging: true,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Astrio Player example')),
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Open an authorized HLS stream'),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'HLS URL',
                    hintText: 'https://your-server.example/master.m3u8',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) => _validateUrl(value, required: true),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _vtt,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'VTT thumbnail URL (optional)',
                    border: OutlineInputBorder(),
                  ),
                  validator: _validateUrl,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _sprite,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Sprite URL (optional)',
                    border: OutlineInputBorder(),
                  ),
                  validator: _validateUrl,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _headers,
                  minLines: 3,
                  maxLines: 6,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'HTTP headers (JSON object)',
                    hintText: '{"Authorization": "Bearer <your token>"}',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _backups,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Trusted alternative hosts (comma or newline separated)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _open,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Open player'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
