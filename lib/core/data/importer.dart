// 文档导入
//
// 用 SAF（Storage Access Framework）选文件：不需要存储权限，用户授权后长期有效。
// 见 pdf-reader-design/05-数据模型.md 3.1

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' show PdfDocument;

import '../data/models.dart';
import '../data/repository.dart';

/// 导入结果
class ImportResult {
  const ImportResult({this.doc, this.skipped = false, this.error});

  final PdfDoc? doc;
  final bool skipped;
  final String? error;

  bool get ok => doc != null;
}

class Importer {
  Importer(this.repo);

  final AppRepository repo;

  /// 从 SAF 选中的 URI 导入
  ///
  /// [uri] 为 content:// URI，[name] 为用户可见文件名，
  /// [size] 为字节数（-1 表示未知）。
  Future<ImportResult> importFromUri(
    String uri,
    String name, {
    int size = -1,
    int pageCount = 0,
  }) async {
    try {
      final id = _docId(uri, size);
      final existing = repo.doc(id);
      if (existing != null) {
        // 已导入过，直接跳到上次位置
        return ImportResult(doc: existing, skipped: true);
      }

      if (pageCount <= 0) {
        pageCount = await _probePageCount(uri);
      }
      final doc = PdfDoc(
        id: id,
        uri: uri,
        title: name,
        pageCount: pageCount,
        fileSize: size < 0 ? 0 : size,
        addedAt: DateTime.now(),
      );
      await repo.upsertDoc(doc);
      return ImportResult(doc: doc);
    } catch (e) {
      debugPrint('导入失败: $e');
      return ImportResult(error: e.toString());
    }
  }

  /// 从普通文件路径导入（调试用）
  Future<ImportResult> importFromFile(File file) async {
    return importFromUri(
      file.path,
      file.uri.pathSegments.last,
      size: await file.length(),
    );
  }

  /// 复制到应用私有目录（当 URI 权限可能失效时的兜底）
  Future<File?> copyToPrivate(String uri, String name) async {
    try {
      final base = await getApplicationDocumentsDirectory();
      final dir = Directory('${base.path}/pdf_reader/docs');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final safe = name.replaceAll(RegExp(r'[^\w.\-]+'), '_');
      final dst = File('${dir.path}/$safe');
      await File(uri).copy(dst.path);
      return dst;
    } catch (e) {
      debugPrint('复制到私有目录失败: $e');
      return null;
    }
  }

  /// 导入时直接解析 PDF 总页数（失败返回 0，由阅读器打开时补写）
  Future<int> _probePageCount(String uri) async {
    try {
      Uint8List bytes;
      if (uri.startsWith('/') || uri.startsWith('file:')) {
        bytes = await File(uri.replaceFirst('file://', '')).readAsBytes();
      } else {
        bytes = await const MethodChannel('pdf_reader/import')
                .invokeMethod<Uint8List>('readBytes', {'uri': uri}) ??
            Uint8List(0);
      }
      if (bytes.isEmpty) return 0;
      // 放后台 isolate 解析，避免大页数 PDF 阻塞主线程导致书架卡顿
      return await compute(_parsePdfPageCount, bytes);
    } catch (e) {
      debugPrint('解析页数失败: $e');
      return 0;
    }
  }

  /// 文档 id：uri + 大小 + 修改时间的哈希（稳定且可复现）
  String _docId(String uri, int size) {
    final raw = '$uri|$size';
    var h = 0x811c9dc5;
    for (final c in raw.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }
}

/// 在后台 isolate 中执行的纯 Dart 页数解析（不依赖平台通道）
int _parsePdfPageCount(Uint8List bytes) {
  final pdf = PdfDocument(inputBytes: bytes);
  try {
    return pdf.pages.count;
  } finally {
    pdf.dispose();
  }
}
