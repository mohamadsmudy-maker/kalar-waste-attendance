/// 📦 زانیاریی وەشانی نوێ: ژمارە دەپشکنرێت پێش ئەوەی فایلێکی گەورە بار بکرێت
class _PublishApkDialog extends StatefulWidget {
  const _PublishApkDialog({required this.fileName, required this.sizeBytes, this.suggested});

  final String fileName;
  final int sizeBytes;
  final int? suggested;

  @override
  State<_PublishApkDialog> createState() => _PublishApkDialogState();
}

class _PublishApkDialogState extends State<_PublishApkDialog> {
  late final _number = TextEditingController(text: widget.suggested?.toString() ?? '');
  final _notes = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _number.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _submit() {
    final number = int.tryParse(_number.text.trim());
    if (number == null || number <= 0) {
      setState(() => _error = 'ژمارەی وەشان بنووسە (تەنها ژمارە)');
      return;
    }
    // مۆبایلەکان تەنها وەشانی گەورەتر وەک «نوێ» دەناسن
    if (appBuild > 0 && number <= appBuild) {
      setState(() => _error = 'دەبێت لە وەشانی ئەم ئەپە ($appBuild) گەورەتر بێت، ئەگینا هیچ مۆبایلێک نوێ نابێتەوە');
      return;
    }
    Navigator.pop(context, (build: number, notes: _notes.text.trim()));
  }

  @override
  Widget build(BuildContext context) => AttAlert(
        title: const Text('وەشانی نوێی ئەپ'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${widget.fileName} • ${(widget.sizeBytes / 1048576).toStringAsFixed(1)} MB',
              style: const TextStyle(fontSize: AppText.sm)),
          const SizedBox(height: 8),
          TextField(
            controller: _number,
            autofocus: true,
            keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr,
            onSubmitted: (_) => _submit(),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            decoration: InputDecoration(labelText: 'ژمارەی وەشان (build)', errorText: _error, errorMaxLines: 3),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _notes,
            maxLength: 300,
            decoration: const InputDecoration(labelText: 'چی گۆڕاوە؟ (بۆ کرێکاران دەردەکەوێت)'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('پاشگەزبوونەوە')),
          FilledButton(onPressed: _submit, child: const Text('بارکردن')),
        ],
      );
}
