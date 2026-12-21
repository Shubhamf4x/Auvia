import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../services/convert/converter.dart';
import '../../widgets/common.dart';
import 'convert.dart';

Future<void> showConvertedSheet(BuildContext context, ConvertedItem item) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
    ),
    builder: (_) => _ConvertedSheet(item: item),
  );
}

class _ConvertedSheet extends StatefulWidget {
  final ConvertedItem item;
  const _ConvertedSheet({required this.item});

  @override
  State<_ConvertedSheet> createState() => _ConvertedSheetState();
}

class _ConvertedSheetState extends State<_ConvertedSheet> {
  late final File _first = widget.item.files.first;
  late final FileKind _kind = kindOf(_first.path);
  late final Future<Uint8List?>? _pdfPreview = _kind == FileKind.pdf
      ? Converter.thumbnail(_first)
      : null;
  bool _busy = false;
  String? _message;

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) _message = t(context, 'saveFailed');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _save() => _guard(() async {
    final item = widget.item;
    final bytes = item.isGroup
        ? await Converter.archiveOf(item.files)
        : await _first.readAsBytes();
    final saved = await FilePicker.platform.saveFile(
      fileName: item.isGroup ? '${item.name}.zip' : item.name,
      bytes: bytes,
    );
    if (saved != null && mounted) _message = t(context, 'fileSaved');
  });

  Future<void> _share() => _guard(
    () => SharePlus.instance.share(
      ShareParams(
        files: [for (final file in widget.item.files) XFile(file.path)],
      ),
    ),
  );

  Future<void> _delete() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t(context, 'deleteFileQ'), style: AppText.sectionHeading),
        content: Text(widget.item.name, style: AppText.body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t(context, 'cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              t(context, 'deleteA'),
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await _guard(() => Converter.delete(widget.item));
    if (mounted && _message == null) Navigator.pop(context);
  }

  void _view() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => _ViewerScreen(file: _first)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final count = item.files.length;
    final details = [
      if (item.isGroup) '$count × ${fileExtension(_first.path).toUpperCase()}',
      formatBytes(item.size),
    ].join(' · ');
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _preview(),
            const SizedBox(height: 18),
            Text(
              item.name,
              style: AppText.sectionHeading,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(details, style: AppText.body),
            const SizedBox(height: 22),
            PrimaryButton(
              label: t(context, 'savePhone'),
              icon: Symbols.download_rounded,
              onTap: _busy ? null : _save,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: PrimaryButton(
                    label: t(context, 'shareA'),
                    icon: Symbols.share_rounded,
                    solid: false,
                    onTap: _busy ? null : _share,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PrimaryButton(
                    label: t(context, 'deleteA'),
                    icon: Symbols.delete_rounded,
                    solid: false,
                    onTap: _busy ? null : _delete,
                  ),
                ),
              ],
            ),
            if (_message != null) ...[
              const SizedBox(height: 14),
              Text(_message!, style: AppText.body, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }

  Widget _preview() {
    final placeholder = HeroOrb(icon: convertedIcon(widget.item), size: 96);
    Widget framed(Widget image) => GestureDetector(
      onTap: _view,
      child: ClipRRect(borderRadius: BorderRadius.circular(18), child: image),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.36,
      ),
      child: switch (_kind) {
        FileKind.image => framed(
          Image.file(
            _first,
            cacheWidth: 900,
            errorBuilder: (_, _, _) => placeholder,
          ),
        ),
        FileKind.pdf => FutureBuilder(
          future: _pdfPreview,
          builder: (_, snapshot) => snapshot.data == null
              ? placeholder
              : framed(Image.memory(snapshot.data!)),
        ),
        _ => placeholder,
      },
    );
  }
}

class _ViewerScreen extends StatelessWidget {
  final File file;
  const _ViewerScreen({required this.file});

  @override
  Widget build(BuildContext context) {
    return GlowScaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: TopBar(title: file.path.split(RegExp(r'[\\/]')).last),
            ),
            Expanded(
              child: kindOf(file.path) == FileKind.pdf
                  ? PdfViewer.file(
                      file.path,
                      params: const PdfViewerParams(
                        backgroundColor: Colors.transparent,
                      ),
                    )
                  : InteractiveViewer(
                      maxScale: 6,
                      child: Center(child: Image.file(file)),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
