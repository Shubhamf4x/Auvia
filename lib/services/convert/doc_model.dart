import 'dart:typed_data';

class Span {
  final String text;
  final bool bold;
  final bool italic;
  const Span(this.text, {this.bold = false, this.italic = false});
}

sealed class Block {
  const Block();
}

class TextBlock extends Block {
  final List<Span> spans;
  final int heading;
  final String? marker;
  final int indent;

  const TextBlock(this.spans, {this.heading = 0, this.marker, this.indent = 0});

  String get text => spans.map((s) => s.text).join();
}

class TableBlock extends Block {
  final List<List<String>> rows;
  final String? name;
  const TableBlock(this.rows, {this.name});

  int get columns =>
      rows.fold(0, (most, row) => row.length > most ? row.length : most);
}

class ImageBlock extends Block {
  final Uint8List bytes;
  final double width;
  final double height;
  const ImageBlock(this.bytes, this.width, this.height);
}

class RasterText extends Block {
  final List<ImageBlock> lines;
  final double indent;
  const RasterText(this.lines, {this.indent = 0});
}

class RasterTable extends Block {
  final TableBlock table;
  final Map<(int, int), ImageBlock> cells;
  const RasterTable(this.table, this.cells);
}

class PageBreak extends Block {
  const PageBreak();
}
