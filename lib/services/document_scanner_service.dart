import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

enum DocumentFilterMode {
  original,
  documentColor,
  handwrittenBoost,
  grayscale,
  blackAndWhite,
}

class DocumentScanParams {
  final Uint8List bytes;
  final DocumentFilterMode mode;
  final int rotationQuarterTurns;
  final double cropLeft;
  final double cropTop;
  final double cropRight;
  final double cropBottom;

  const DocumentScanParams({
    required this.bytes,
    this.mode = DocumentFilterMode.documentColor,
    this.rotationQuarterTurns = 0,
    this.cropLeft = 0.0,
    this.cropTop = 0.0,
    this.cropRight = 0.0,
    this.cropBottom = 0.0,
  });
}

/// Offline pure-Dart Document & Handwritten Note Scanner Engine.
/// Turns raw camera photos into crisp, legible student documents and
/// handwritten note pages without requiring internet or cloud APIs.
class DocumentScannerService {
  static const _uuid = Uuid();

  /// Runs image enhancement inside a background isolate so UI remains 60fps.
  static Future<Uint8List> processBytes(DocumentScanParams params) {
    return compute(_processSync, params);
  }

  /// Processes an image file and writes the enhanced JPEG to a temporary file.
  static Future<File> processFileToTemp(
    File input, {
    DocumentFilterMode mode = DocumentFilterMode.documentColor,
    int rotationQuarterTurns = 0,
    double cropLeft = 0.0,
    double cropTop = 0.0,
    double cropRight = 0.0,
    double cropBottom = 0.0,
  }) async {
    final raw = await input.readAsBytes();
    final outBytes = await processBytes(
      DocumentScanParams(
        bytes: raw,
        mode: mode,
        rotationQuarterTurns: rotationQuarterTurns,
        cropLeft: cropLeft,
        cropTop: cropTop,
        cropRight: cropRight,
        cropBottom: cropBottom,
      ),
    );
    final tmp = await getTemporaryDirectory();
    final file = File(p.join(tmp.path, 'doc_scan_${_uuid.v4().substring(0, 8)}.jpg'));
    await file.writeAsBytes(outBytes, flush: true);
    return file;
  }

  /// Synchronous worker (also directly callable from unit tests).
  static Uint8List processSync(DocumentScanParams params) => _processSync(params);

  static Uint8List _processSync(DocumentScanParams params) {
    var decoded = img.decodeImage(params.bytes);
    if (decoded == null) return params.bytes;

    // Normalize EXIF orientation first
    decoded = img.bakeOrientation(decoded);

    // Constrain huge 12MP camera photos to max 1800px longest side for fast offline scanning
    const maxDim = 1800;
    if (decoded.width > maxDim || decoded.height > maxDim) {
      if (decoded.width >= decoded.height) {
        decoded = img.copyResize(decoded, width: maxDim);
      } else {
        decoded = img.copyResize(decoded, height: maxDim);
      }
    }

    // Apply user rotation
    final turns = ((params.rotationQuarterTurns % 4) + 4) % 4;
    if (turns > 0) {
      decoded = img.copyRotate(decoded, angle: turns * 90);
    }

    // Apply margin cropping (useful to frame notebooks/textbooks/whiteboards)
    final cl = params.cropLeft.clamp(0.0, 0.4);
    final cr = params.cropRight.clamp(0.0, 0.4);
    final ct = params.cropTop.clamp(0.0, 0.4);
    final cb = params.cropBottom.clamp(0.0, 0.4);
    if (cl > 0 || cr > 0 || ct > 0 || cb > 0) {
      final x = (decoded.width * cl).round();
      final y = (decoded.height * ct).round();
      final w = (decoded.width * (1.0 - cl - cr)).round().clamp(16, decoded.width - x);
      final h = (decoded.height * (1.0 - ct - cb)).round().clamp(16, decoded.height - y);
      decoded = img.copyCrop(decoded, x: x, y: y, width: w, height: h);
    }

    switch (params.mode) {
      case DocumentFilterMode.original:
        break;
      case DocumentFilterMode.documentColor:
        // Brighten paper background, boost ink contrast and crispness
        decoded = img.adjustColor(
          decoded,
          contrast: 1.38,
          brightness: 1.08,
          saturation: 1.15,
        );
        decoded = img.convolution(
          decoded,
          filter: [
            0, -1, 0,
            -1, 5, -1,
            0, -1, 0,
          ],
          div: 1,
        );
        break;
      case DocumentFilterMode.handwrittenBoost:
        // Ideal for pencil / blue-pen handwritten notes on lined paper
        decoded = img.adjustColor(
          decoded,
          contrast: 1.55,
          brightness: 1.12,
          saturation: 1.25,
          gamma: 0.92,
        );
        decoded = img.convolution(
          decoded,
          filter: [
            0, -1, 0,
            -1, 5, -1,
            0, -1, 0,
          ],
          div: 1,
        );
        break;
      case DocumentFilterMode.grayscale:
        decoded = img.grayscale(decoded);
        decoded = img.adjustColor(decoded, contrast: 1.45, brightness: 1.1);
        break;
      case DocumentFilterMode.blackAndWhite:
        decoded = _adaptiveDocumentThreshold(decoded);
        break;
    }

    return Uint8List.fromList(img.encodeJpg(decoded, quality: 88));
  }

  /// Fast integral-image adaptive binarization so shadows across a notebook page
  /// still turn into crisp black ink on pure white paper.
  static img.Image _adaptiveDocumentThreshold(img.Image src) {
    final gray = img.grayscale(src);
    final w = gray.width;
    final h = gray.height;

    // Build integral image of luminance
    final integral = Int64List((w + 1) * (h + 1));
    for (int y = 0; y < h; y++) {
      int rowSum = 0;
      final rowOffset = (y + 1) * (w + 1);
      final prevRowOffset = y * (w + 1);
      for (int x = 0; x < w; x++) {
        final lum = gray.getPixel(x, y).r.toInt();
        rowSum += lum;
        integral[rowOffset + x + 1] = integral[prevRowOffset + x + 1] + rowSum;
      }
    }

    final radius = (w / 32).round().clamp(8, 28);
    final out = img.Image(width: w, height: h);
    for (int y = 0; y < h; y++) {
      final y1 = (y - radius).clamp(0, h - 1);
      final y2 = (y + radius).clamp(0, h - 1);
      for (int x = 0; x < w; x++) {
        final x1 = (x - radius).clamp(0, w - 1);
        final x2 = (x + radius).clamp(0, w - 1);
        final count = (x2 - x1 + 1) * (y2 - y1 + 1);
        final sum = integral[(y2 + 1) * (w + 1) + (x2 + 1)] -
            integral[y1 * (w + 1) + (x2 + 1)] -
            integral[(y2 + 1) * (w + 1) + x1] +
            integral[y1 * (w + 1) + x1];
        final localMean = sum / count;
        final lum = gray.getPixel(x, y).r;
        // Ink pixel if noticeably darker than surrounding paper
        final v = lum < (localMean * 0.87) ? 0 : 255;
        out.setPixelRgb(x, y, v, v, v);
      }
    }
    return out;
  }
}
