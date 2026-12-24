import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/scope.dart';
import '../../services/convert/converter.dart';
import '../../services/document_import.dart';
import '../../services/phone_link.dart';
import '../../widgets/common.dart';
import '../library/item_detail.dart';

typedef AddTarget = ({ItemType? type, String category});

class AddDocumentScreen extends StatefulWidget {
  final bool scan;
  final AddTarget? target;
  const AddDocumentScreen({super.key, required this.scan, this.target});

  @override
  State<AddDocumentScreen> createState() => _AddDocumentScreenState();
}

class _AddDocumentScreenState extends State<AddDocumentScreen> {
  bool _busy = false;
  ImportedDocument? _document;

  late AppState _state;

  DocumentImport get _import => DocumentImport(_state);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _state = AppScope.of(context);
  }

  @override
  void dispose() {
    _discard(_document);
    super.dispose();
  }

  void _discard(ImportedDocument? document) =>
      _state.discardFiles([document?.imagePath, document?.filePath]);

  void _chooseAnother() => setState(() {
    _discard(_document);
    _document = null;
  });

  Future<void> _read(
    Future<Future<ImportedDocument> Function()?> Function() choose,
  ) async {
    if (_busy) return;
    final failed = t(context, 'convertOpenFailed');
    final locked = t(context, 'convertLocked');
    final tooLarge = t(context, 'convertTooLarge');
    String? problem;
    ImportedDocument? document;
    try {
      final read = await choose();
      if (read == null || !mounted) return;
      setState(() => _busy = true);
      document = await read();
    } on ConvertException catch (error) {
      problem = switch (error.reason) {
        ConvertFailure.locked => locked,
        ConvertFailure.tooLarge => tooLarge,
        _ => failed,
      };
    } on Exception catch (error) {
      debugPrint('Document could not be added: $error');
      problem = failed;
    }
    if (!mounted) return _discard(document);
    setState(() {
      _busy = false;
      _document = document;
    });
    if (problem != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(problem)));
    }
  }

  Future<Future<ImportedDocument> Function()?> _photo(
    ImageSource source,
  ) async {
    final import = _import;
    final photo = await ImagePicker().pickImage(
      source: source,
      maxWidth: 2400,
      maxHeight: 2400,
      imageQuality: 85,
    );
    if (photo == null) return null;
    return () => import.images(
      [photo.path],
      type: source == ImageSource.camera
          ? ItemType.document
          : ItemType.screenshot,
    );
  }

  Future<Future<ImportedDocument> Function()?> _pages() async {
    final import = _import;
    try {
      final scanned = await PhoneLink.scan();
      if (scanned == null) return null;
      return () => import.images(scanned.pages, pdf: scanned.pdf);
    } on ScannerUnavailable {
      return _photo(ImageSource.camera);
    }
  }

  Future<Future<ImportedDocument> Function()?> _pdf() async {
    final import = _import;
    final chosen = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    final path = chosen?.files.firstOrNull?.path;
    return path == null ? null : () => import.pdf(path);
  }

  void _save(ImportedDocument document) {
    final analysis = document.analysis;
    final target = widget.target;
    final item = LifeItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: target?.type ?? document.type,
      title: analysis.title,
      category: target?.category ?? analysis.category,
      content: analysis.extractedText,
      keyPoints: analysis.keyInfo,
      imagePath: document.imagePath,
      filePath: document.filePath,
      createdAt: DateTime.now(),
    );
    AppState.readFacts(item);
    item.due ??= analysis.due;
    if (target?.type == null && item.amount != null) {
      item.type = ItemType.receipt;
    }
    _document = null;
    _state.addItem(item);
    Navigator.pushReplacementNamed(context, '/document', arguments: item.id);
  }

  @override
  Widget build(BuildContext context) {
    final document = _document;
    return GlowScaffold(
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Column(
            children: [
              TopBar(title: t(context, widget.scan ? 'scanTitle' : 'uploadT')),
              const SizedBox(height: 16),
              Expanded(
                child: _busy
                    ? Center(child: _reading())
                    : document == null
                    ? _choices()
                    : _result(document),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _choices() => StateRefresher(
    builder: (context, state) {
      final recent = state.recentItems
          .where((item) => item.type != ItemType.note)
          .take(5);
      return ListView(
        padding: EdgeInsets.only(bottom: bottomInset(context)),
        children: [
          Text(t(context, 'addHint'), style: AppText.body),
          const SizedBox(height: 18),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Expanded(
                  child: ActionTile(
                    icon: Symbols.document_scanner_rounded,
                    label: t(context, 'scan'),
                    color: ItemTypeBadge.vivid(ItemType.screenshot),
                    onTap: () => _read(_pages),
                  ),
                ),
                Expanded(
                  child: ActionTile(
                    icon: Symbols.picture_as_pdf_rounded,
                    label: t(context, 'choosePdf'),
                    color: ItemTypeBadge.vivid(ItemType.document),
                    onTap: () => _read(_pdf),
                  ),
                ),
                Expanded(
                  child: ActionTile(
                    icon: Symbols.photo_library_rounded,
                    label: t(context, 'chooseFromGallery'),
                    color: ItemTypeBadge.vivid(ItemType.ticket),
                    onTap: () => _read(() => _photo(ImageSource.gallery)),
                  ),
                ),
              ],
            ),
          ),
          if (recent.isNotEmpty) SectionHeader(t(context, 'recentActivity')),
          for (final item in recent)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ItemTile(item: item, onTap: () => openItem(context, item)),
            ),
        ],
      );
    },
  );

  Widget _reading() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.square(
            dimension: 92,
            child: CircularProgressIndicator(
              color: AppColors.accent,
              strokeWidth: 4,
            ),
          ),
          Icon(
            Symbols.auto_awesome_rounded,
            color: AppColors.accentSoft,
            size: 34,
          ),
        ],
      ),
      const SizedBox(height: 24),
      Text(
        t(context, 'readingDoc'),
        style: AppText.bodyStrong.copyWith(color: AppColors.accentSoft),
      ),
    ],
  );

  Widget _result(ImportedDocument document) {
    final analysis = document.analysis;
    final text = analysis.extractedText;
    return ListView(
      padding: EdgeInsets.only(bottom: bottomInset(context)),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (document.imagePath case final path?) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.file(
                    File(path),
                    cacheWidth: 720,
                    height: 180,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    alignment: Alignment.topCenter,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              Row(
                children: [
                  Icon(
                    Symbols.auto_awesome_rounded,
                    color: AppColors.accentSoft,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t(context, 'aiAnalysis'),
                      style: AppText.cardTitle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                analysis.title,
                style: AppText.pageTitle.copyWith(fontSize: 20),
              ),
              const SizedBox(height: 4),
              Text(analysis.category, style: AppText.caption),
              if (analysis.keyInfo.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(t(context, 'importantInfo'), style: AppText.label),
                const SizedBox(height: 6),
                for (final fact in analysis.keyInfo)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Text('•  $fact', style: AppText.bodyStrong),
                  ),
              ],
              const Divider(height: 28),
              Text(t(context, 'extractedText'), style: AppText.label),
              const SizedBox(height: 6),
              Text(
                text.isEmpty ? t(context, 'noText') : text,
                style: AppText.body,
                maxLines: 12,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        PrimaryButton(
          label: t(context, 'saveToLibrary'),
          icon: Symbols.check_rounded,
          onTap: () => _save(document),
        ),
        const SizedBox(height: 10),
        PrimaryButton(
          label: t(context, 'chooseAnother'),
          icon: Symbols.refresh_rounded,
          solid: false,
          onTap: _chooseAnother,
        ),
      ],
    );
  }
}
