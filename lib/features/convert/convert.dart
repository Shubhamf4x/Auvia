import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/fmt.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../services/convert/converter.dart';
import '../../widgets/common.dart';
import 'converted_sheet.dart';

class ConvertScreen extends StatefulWidget {
  const ConvertScreen({super.key});

  @override
  State<ConvertScreen> createState() => _ConvertScreenState();
}

class _ConvertScreenState extends State<ConvertScreen> {
  final _files = <SourceFile>[];
  List<ConvertedItem> _history = const [];
  ConvertTarget? _target;
  ConvertQuality _quality = ConvertQuality.balanced;
  Converter? _running;
  double _progress = 0;
  bool _picking = false;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _running?.cancel();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final items = await Converter.history();
      if (mounted) setState(() => _history = items);
    } on Exception {
      return;
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pick(Future<List<SourceFile>> Function() choose) async {
    if (_picking) return;
    _picking = true;
    try {
      final chosen = await choose();
      if (!mounted || chosen.isEmpty) return;
      setState(() {
        _files.addAll(chosen);
        _keepValidTarget();
      });
    } on Exception {
      if (mounted) _snack(t(context, 'convertOpenFailed'));
    } finally {
      _picking = false;
    }
  }

  Future<List<SourceFile>> _chooseFiles() async {
    final result = await FilePicker.platform.pickFiles(allowMultiple: true);
    return [
      for (final file in result?.files ?? const <PlatformFile>[])
        if (file.path != null) SourceFile(file.path!, file.name),
    ];
  }

  Future<List<SourceFile>> _choosePhotos() async {
    final photos = await ImagePicker().pickMultiImage();
    return [for (final photo in photos) SourceFile(photo.path, photo.name)];
  }

  void _keepValidTarget() {
    final targets = targetsFor(_files);
    if (!targets.contains(_target)) _target = targets.firstOrNull;
  }

  Future<void> _convert() async {
    final target = _target;
    if (target == null || _running != null) return;
    final converter = Converter(
      files: List.of(_files),
      target: target,
      quality: _quality,
      onProgress: (value) {
        if (mounted) setState(() => _progress = value);
      },
    );
    setState(() {
      _progress = 0;
      _running = converter;
    });
    ConvertedItem? item;
    String? error;
    try {
      item = await converter.run();
    } on ConvertCancelled {
      item = null;
    } on ConvertException catch (failure) {
      error = switch (failure.reason) {
        ConvertFailure.unreadable => 'convertFailed',
        ConvertFailure.locked => 'convertLocked',
        ConvertFailure.noText => 'convertNoText',
        ConvertFailure.tooLarge => 'convertTooLarge',
      };
      if (mounted) error = '${failure.fileName}: ${t(context, error)}';
    } catch (_) {
      if (mounted) error = t(context, 'convertFailed');
    }
    if (!mounted) return;
    setState(() {
      _running = null;
      if (item != null) {
        _files.clear();
        _target = null;
      }
    });
    if (error != null) _snack(error);
    if (item == null) return;
    unawaited(_loadHistory());
    await _open(item);
  }

  Future<void> _open(ConvertedItem item) async {
    await showConvertedSheet(context, item);
    await _loadHistory();
  }

  @override
  Widget build(BuildContext context) {
    return GlowScaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 8, 20, bottomInset(context)),
          children: [
            TopBar(title: t(context, 'convertT')),
            const SizedBox(height: 16),
            if (_files.isEmpty) _intro(context) else ..._setup(context),
            if (_history.isNotEmpty && _files.isEmpty) ...[
              SectionHeader(
                t(context, 'convertedFiles'),
                count: _history.length,
              ),
              for (final item in _history)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _FileRow(
                    icon: convertedIcon(item),
                    name: item.name,
                    detail:
                        '${formatBytes(item.size)} · ${Fmt.relative(item.modified)}',
                    imagePath: kindOf(item.files.first.path) == FileKind.image
                        ? item.files.first.path
                        : null,
                    onTap: () => _open(item),
                    trailing: Icon(
                      Symbols.chevron_right_rounded,
                      color: AppColors.textFaint,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _intro(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
      child: Column(
        children: [
          const IconDisc(icon: Symbols.swap_horiz_rounded, size: 64),
          const SizedBox(height: 20),
          Text(
            t(context, 'convertHint'),
            style: AppText.pageTitle.copyWith(fontSize: 21),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            t(context, 'convertPrivate'),
            style: AppText.body,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 22),
          PrimaryButton(
            label: t(context, 'pickFiles'),
            icon: Symbols.folder_open_rounded,
            onTap: () => _pick(_chooseFiles),
          ),
          const SizedBox(height: 10),
          PrimaryButton(
            label: t(context, 'pickPhotos'),
            icon: Symbols.photo_library_rounded,
            solid: false,
            onTap: () => _pick(_choosePhotos),
          ),
        ],
      ),
    );
  }

  List<Widget> _setup(BuildContext context) {
    final running = _running != null;
    final target = _target;
    return [
      AbsorbPointer(
        absorbing: running,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: running ? 0.5 : 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fileList(context),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  PillChip(
                    label: t(context, 'pickFiles'),
                    icon: Symbols.add_rounded,
                    onTap: () => _pick(_chooseFiles),
                  ),
                  PillChip(
                    label: t(context, 'pickPhotos'),
                    icon: Symbols.add_photo_alternate_rounded,
                    onTap: () => _pick(_choosePhotos),
                  ),
                ],
              ),
              SectionHeader(t(context, 'convertTo')),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in targetsFor(_files))
                    PillChip(
                      label: _targetLabel(context, option),
                      selected: option == target,
                      onTap: () => setState(() => _target = option),
                    ),
                ],
              ),
              if (target != null && usesQuality(_files, target)) ...[
                SectionHeader(t(context, 'quality')),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (quality, key) in const [
                      (ConvertQuality.high, 'qualityHigh'),
                      (ConvertQuality.balanced, 'qualityBalanced'),
                      (ConvertQuality.small, 'qualitySmall'),
                    ])
                      PillChip(
                        label: t(context, key),
                        selected: quality == _quality,
                        onTap: () => setState(() => _quality = quality),
                      ),
                  ],
                ),
              ],
              if (target != null && simplifiesLayout(_files, target))
                Padding(
                  padding: const EdgeInsets.only(top: 18, left: 4, right: 4),
                  child: Text(
                    t(context, 'convertLayoutNote'),
                    style: AppText.caption,
                  ),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 26),
      if (running)
        _progressCard(context)
      else
        PrimaryButton(
          label: t(context, 'convertA'),
          icon: Symbols.swap_horiz_rounded,
          onTap: _convert,
        ),
    ];
  }

  Widget _fileList(BuildContext context) {
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: _files.length,
      proxyDecorator: (child, _, _) =>
          Material(color: Colors.transparent, child: child),
      onReorderItem: (from, to) =>
          setState(() => _files.insert(to, _files.removeAt(from))),
      itemBuilder: (context, index) {
        final file = _files[index];
        return Padding(
          key: ObjectKey(file),
          padding: const EdgeInsets.only(bottom: 10),
          child: _FileRow(
            icon: fileIcon(file.name),
            name: file.name,
            detail: formatBytes(file.size),
            imagePath: file.kind == FileKind.image ? file.path : null,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_files.length > 1)
                  ReorderableDragStartListener(
                    index: index,
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Icon(
                        Symbols.drag_indicator_rounded,
                        size: 22,
                        color: AppColors.textFaint,
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: t(context, 'discard'),
                  icon: Icon(
                    Symbols.close_rounded,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                  onPressed: () => setState(() {
                    _files.removeAt(index);
                    _keepValidTarget();
                  }),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _progressCard(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(t(context, 'converting'), style: AppText.cardTitle),
              ),
              TextButton(
                onPressed: () => _running?.cancel(),
                child: Text(t(context, 'cancel')),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: _progress > 0 && _progress < 1 ? _progress : null,
              minHeight: 8,
              color: AppColors.accentSoft,
              backgroundColor: AppColors.textPrimary.withValues(alpha: 0.12),
            ),
          ),
        ],
      ),
    );
  }

  String _targetLabel(BuildContext context, ConvertTarget target) =>
      switch (target) {
        ConvertTarget.merge => t(context, 'onePdf'),
        ConvertTarget.pdf when _files.length > 1 => 'PDF × ${_files.length}',
        ConvertTarget.split => t(context, 'splitPages'),
        ConvertTarget.docx => 'Word',
        ConvertTarget.xlsx => 'Excel',
        ConvertTarget.txt => 'TXT',
        ConvertTarget.webp => 'WebP',
        _ => target.name.toUpperCase(),
      };
}

class _FileRow extends StatelessWidget {
  final IconData icon;
  final String name;
  final String detail;
  final String? imagePath;
  final Widget trailing;
  final VoidCallback? onTap;

  const _FileRow({
    required this.icon,
    required this.name,
    required this.detail,
    required this.trailing,
    this.imagePath,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
      child: Row(
        children: [
          IconDisc(icon: icon, size: 46, imagePath: imagePath),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: AppText.cardTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: AppText.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          trailing,
        ],
      ),
    );
  }
}

IconData convertedIcon(ConvertedItem item) => item.isGroup
    ? Symbols.folder_copy_rounded
    : fileIcon(item.files.single.path);

IconData fileIcon(String name) => switch (kindOf(name)) {
  FileKind.image => Symbols.image_rounded,
  FileKind.pdf => Symbols.picture_as_pdf_rounded,
  FileKind.word => Symbols.description_rounded,
  FileKind.sheet => Symbols.table_chart_rounded,
  FileKind.slides => Symbols.slideshow_rounded,
  FileKind.text => Symbols.article_rounded,
  FileKind.other =>
    fileExtension(name) == 'zip'
        ? Symbols.folder_zip_rounded
        : Symbols.draft_rounded,
};

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kilobytes = bytes / 1024;
  if (kilobytes < 1000) return '${kilobytes.round()} KB';
  return '${(kilobytes / 1024).toStringAsFixed(1)} MB';
}
