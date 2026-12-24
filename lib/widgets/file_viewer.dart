import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../services/convert/converter.dart';
import 'common.dart';

class FileViewer extends StatelessWidget {
  final File file;
  final String? title;
  const FileViewer({super.key, required this.file, this.title});

  @override
  Widget build(BuildContext context) {
    return GlowScaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: TopBar(
                title: title ?? file.path.split(RegExp(r'[\\/]')).last,
              ),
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
                      child: Center(child: Image.file(file, cacheWidth: 2400)),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
