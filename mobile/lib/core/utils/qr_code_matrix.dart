import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';

/// Parsed result of a scanned QR Order URL or barcode payload.
class ScannedOrderContext {
  final int outletId;
  final String orderType; // 'DINE_IN' or 'TAKE_AWAY'
  final String tableNumber;

  const ScannedOrderContext({
    required this.outletId,
    required this.orderType,
    required this.tableNumber,
  });

  bool get isTakeAway => orderType == 'TAKE_AWAY';
}

class QrPayloadParser {
  static String normalizeTableCode(String raw) {
    final trimmed = raw.trim();
    final asInt = int.tryParse(trimmed);
    if (asInt != null && asInt >= 1 && asInt <= 9 && trimmed.length == 1) {
      return trimmed.padLeft(2, '0');
    }
    return trimmed;
  }

  /// Parses a URI (such as [Uri.base] on app startup) for QR context.
  /// Returns `null` when the URI contains no QR table / takeaway routing info.
  static ScannedOrderContext? fromUri(Uri uri) {
    final combinedPath = uri.fragment.isNotEmpty && uri.fragment.startsWith('/')
        ? uri.fragment
        : uri.path;

    // 1. Path pattern: /o/{outletId}/meja/{tableNumber}
    final dineInMatch =
        RegExp(r'/o/(\d+)/meja/([^/?#]+)', caseSensitive: false)
            .firstMatch(combinedPath);
    if (dineInMatch != null) {
      final outletId = int.tryParse(dineInMatch.group(1)!) ?? 1;
      final table = normalizeTableCode(
        Uri.decodeComponent(dineInMatch.group(2)!),
      );
      if (table.isNotEmpty) {
        return ScannedOrderContext(
          outletId: outletId,
          orderType: 'DINE_IN',
          tableNumber: table,
        );
      }
    }

    // 2. Path pattern: /o/{outletId}/takeaway
    final takeawayMatch =
        RegExp(r'/o/(\d+)/takeaway\b', caseSensitive: false)
            .firstMatch(combinedPath);
    if (takeawayMatch != null) {
      final outletId = int.tryParse(takeawayMatch.group(1)!) ?? 1;
      return ScannedOrderContext(
        outletId: outletId,
        orderType: 'TAKE_AWAY',
        tableNumber: '',
      );
    }

    // 3. Query parameters (either top-level or inside hash fragment)
    Map<String, String> params = uri.queryParameters;
    if (params.isEmpty && uri.fragment.contains('?')) {
      final qIdx = uri.fragment.indexOf('?');
      params = Uri.splitQueryString(uri.fragment.substring(qIdx + 1));
    }

    final outletId = int.tryParse(params['outlet'] ?? '') ?? 1;
    final typeParam = (params['type'] ?? params['mode'] ?? '').toLowerCase();
    final tableParam = params['table'] ?? params['meja'];

    if (typeParam == 'takeaway' || typeParam == 'take_away') {
      return ScannedOrderContext(
        outletId: outletId,
        orderType: 'TAKE_AWAY',
        tableNumber: '',
      );
    }

    if (tableParam != null && tableParam.trim().isNotEmpty) {
      return ScannedOrderContext(
        outletId: outletId,
        orderType: 'DINE_IN',
        tableNumber: normalizeTableCode(tableParam),
      );
    }

    return null;
  }

  /// Parses any raw QR string scanned from a camera or entered by the user.
  static ScannedOrderContext? parseRaw(String rawInput, {int defaultOutletId = 1}) {
    final text = rawInput.trim();
    if (text.isEmpty) return null;

    // Try full/relative URL parsing first
    final uri = Uri.tryParse(text);
    if (uri != null &&
        (uri.hasScheme ||
            text.startsWith('/') ||
            text.contains('?') ||
            text.contains('/o/'))) {
      final parsedUri = text.startsWith('?') ? Uri.tryParse('/$text') : uri;
      if (parsedUri != null) {
        final fromUrl = fromUri(parsedUri);
        if (fromUrl != null) return fromUrl;
      }
    }

    final upper = text.toUpperCase();
    if (upper == 'TAKEAWAY' || upper == 'TAKE_AWAY' || upper == 'TA') {
      return ScannedOrderContext(
        outletId: defaultOutletId,
        orderType: 'TAKE_AWAY',
        tableNumber: '',
      );
    }

    final taColon = RegExp(r'^TAKE_?AWAY[:|-](\d+)$', caseSensitive: false)
        .firstMatch(text);
    if (taColon != null) {
      return ScannedOrderContext(
        outletId: int.tryParse(taColon.group(1)!) ?? defaultOutletId,
        orderType: 'TAKE_AWAY',
        tableNumber: '',
      );
    }

    // Format: MEJA:1:05 or QRORDER|1|DINE_IN|05
    final fullCode = RegExp(
      r'^(?:QRORDER|MEJA|TABLE)[|:_-](\d+)[|:_-](?:DINE_IN[|:_-])?([A-Za-z0-9-]+)$',
      caseSensitive: false,
    ).firstMatch(text);
    if (fullCode != null) {
      return ScannedOrderContext(
        outletId: int.tryParse(fullCode.group(1)!) ?? defaultOutletId,
        orderType: 'DINE_IN',
        tableNumber: normalizeTableCode(fullCode.group(2)!),
      );
    }

    // Format: MEJA-05, MEJA 05, M05, or plain 05
    final simpleTable = RegExp(
      r'^(?:MEJA|TABLE|M)?[\s:_-]*([0-9]{1,3}[A-Za-z]?)$',
      caseSensitive: false,
    ).firstMatch(text);
    if (simpleTable != null) {
      return ScannedOrderContext(
        outletId: defaultOutletId,
        orderType: 'DINE_IN',
        tableNumber: normalizeTableCode(simpleTable.group(1)!),
      );
    }

    return null;
  }

  /// Builds a scannable URL pointing to this app for a given table or takeaway.
  static String buildQrUrl({
    required String baseOrigin,
    required int outletId,
    required String orderType,
    String tableNumber = '',
  }) {
    final cleanOrigin = baseOrigin.endsWith('/')
        ? baseOrigin.substring(0, baseOrigin.length - 1)
        : baseOrigin;
    if (orderType == 'TAKE_AWAY') {
      return '$cleanOrigin/?outlet=$outletId&type=takeaway';
    }
    final encodedTable = Uri.encodeComponent(normalizeTableCode(tableNumber));
    return '$cleanOrigin/?outlet=$outletId&table=$encodedTable';
  }
}

/// Pure-Dart ISO/IEC 18004 QR Code Encoder (Byte Mode, Error Correction Level L,
/// Versions 1..8 — up to 192 UTF-8 bytes) so real smartphone cameras scan every
/// rendered QR code immediately without external packages.
class QrCodeMatrix {
  final int size;
  final List<List<bool>> modules;

  const QrCodeMatrix._(this.size, this.modules);

  // Version -> (totalDataCodewords, ecCodewordsPerBlock, numBlocks, alignmentCenters)
  static const Map<int, (int, int, int, List<int>)> _versionSpecsLevelL = {
    1: (19, 7, 1, []),
    2: (34, 10, 1, [6, 18]),
    3: (55, 15, 1, [6, 22]),
    4: (80, 20, 1, [6, 26]),
    5: (108, 26, 1, [6, 30]),
    6: (136, 18, 2, [6, 34]),
    7: (156, 20, 2, [6, 22, 38]),
    8: (194, 24, 2, [6, 24, 42]),
  };

  static QrCodeMatrix encode(String content) {
    var payloadBytes = utf8.encode(content);
    if (payloadBytes.length > 192) {
      payloadBytes = payloadBytes.sublist(0, 192);
    }

    int version = 1;
    while (version <= 8) {
      final totalDataCw = _versionSpecsLevelL[version]!.$1;
      if (payloadBytes.length + 2 <= totalDataCw) {
        break;
      }
      version++;
    }
    if (version > 8) version = 8;

    final (totalDataCw, ecCwPerBlock, numBlocks, alignCenters) =
        _versionSpecsLevelL[version]!;
    final size = version * 4 + 17;

    // 1. Encode Byte-Mode data codewords
    final bits = <int>[];
    void appendBits(int val, int len) {
      for (int i = len - 1; i >= 0; i--) {
        bits.add((val >> i) & 1);
      }
    }

    appendBits(0x4, 4); // Byte mode indicator (0100)
    appendBits(payloadBytes.length, 8); // 8-bit count for Versions 1..9
    for (final b in payloadBytes) {
      appendBits(b, 8);
    }

    final capacityBits = totalDataCw * 8;
    final terminatorLen = min(4, capacityBits - bits.length);
    appendBits(0, terminatorLen);
    while (bits.length % 8 != 0) {
      bits.add(0);
    }

    final dataCodewords = <int>[];
    for (int i = 0; i < bits.length; i += 8) {
      int byte = 0;
      for (int j = 0; j < 8; j++) {
        byte = (byte << 1) | bits[i + j];
      }
      dataCodewords.add(byte);
    }

    const padBytes = [0xEC, 0x11];
    int padIdx = 0;
    while (dataCodewords.length < totalDataCw) {
      dataCodewords.add(padBytes[padIdx % 2]);
      padIdx++;
    }

    // 2. Split into blocks & compute Reed-Solomon EC codewords
    final dataBlocks = <List<int>>[];
    final ecBlocks = <List<int>>[];
    final blockDataLen = totalDataCw ~/ numBlocks;
    final genPoly = _rsGeneratorPoly(ecCwPerBlock);

    for (int b = 0; b < numBlocks; b++) {
      final start = b * blockDataLen;
      final block = dataCodewords.sublist(start, start + blockDataLen);
      dataBlocks.add(block);
      ecBlocks.add(_rsComputeRemainder(block, genPoly));
    }

    final interleaved = <int>[];
    for (int i = 0; i < blockDataLen; i++) {
      for (int b = 0; b < numBlocks; b++) {
        interleaved.add(dataBlocks[b][i]);
      }
    }
    for (int i = 0; i < ecCwPerBlock; i++) {
      for (int b = 0; b < numBlocks; b++) {
        interleaved.add(ecBlocks[b][i]);
      }
    }

    // 3. Build base matrix & function pattern mask
    final modules = List.generate(size, (_) => List.filled(size, false));
    final isFunction = List.generate(size, (_) => List.filled(size, false));

    void setFunctionModule(int r, int c, bool dark) {
      if (r < 0 || r >= size || c < 0 || c >= size) return;
      modules[r][c] = dark;
      isFunction[r][c] = true;
    }

    void drawFinder(int topR, int leftC) {
      for (int dr = -1; dr <= 7; dr++) {
        for (int dc = -1; dc <= 7; dc++) {
          final r = topR + dr;
          final c = leftC + dc;
          if (r < 0 || r >= size || c < 0 || c >= size) continue;
          final inOuter = dr >= 0 && dr <= 6 && dc >= 0 && dc <= 6;
          final onBorder = dr == 0 || dr == 6 || dc == 0 || dc == 6;
          final inInner = dr >= 2 && dr <= 4 && dc >= 2 && dc <= 4;
          setFunctionModule(r, c, inOuter && (onBorder || inInner));
        }
      }
    }

    drawFinder(0, 0);
    drawFinder(0, size - 7);
    drawFinder(size - 7, 0);

    // Timing patterns
    for (int i = 8; i < size - 8; i++) {
      setFunctionModule(6, i, i.isEven);
      setFunctionModule(i, 6, i.isEven);
    }

    // Alignment patterns
    for (final cr in alignCenters) {
      for (final cc in alignCenters) {
        final overlapsFinder = (cr == 6 && cc == 6) ||
            (cr == 6 && cc == alignCenters.last) ||
            (cr == alignCenters.last && cc == 6);
        if (overlapsFinder) continue;
        for (int dr = -2; dr <= 2; dr++) {
          for (int dc = -2; dc <= 2; dc++) {
            final dist = max(dr.abs(), dc.abs());
            setFunctionModule(cr + dr, cc + dc, dist != 1);
          }
        }
      }
    }

    // Dark module + reserve format info slots
    setFunctionModule(4 * version + 9, 8, true);
    for (int i = 0; i <= 8; i++) {
      if (!isFunction[8][i]) setFunctionModule(8, i, false);
      if (!isFunction[i][8]) setFunctionModule(i, 8, false);
    }
    for (int i = 0; i < 8; i++) {
      setFunctionModule(8, size - 1 - i, false);
    }
    for (int i = 0; i < 7; i++) {
      setFunctionModule(size - 1 - i, 8, false);
    }

    // Reserve 6x3 version info areas for Versions 7..8
    if (version >= 7) {
      int rem = version;
      for (int i = 0; i < 12; i++) {
        rem = (rem << 1) ^ ((rem >> 11) * 0x1F25);
      }
      final verBits = (version << 12) | rem;
      for (int i = 0; i < 18; i++) {
        final bit = ((verBits >> i) & 1) != 0;
        final a = size - 11 + (i % 3);
        final b = i ~/ 3;
        setFunctionModule(a, b, bit);
        setFunctionModule(b, a, bit);
      }
    }

    // 4. Zig-zag data placement
    int bitIndex = 0;
    final totalBits = interleaved.length * 8;
    bool upward = true;

    for (int right = size - 1; right >= 1; right -= 2) {
      if (right == 6) right = 5; // Skip vertical timing column
      for (int vert = 0; vert < size; vert++) {
        final r = upward ? (size - 1 - vert) : vert;
        for (int j = 0; j < 2; j++) {
          final c = right - j;
          if (!isFunction[r][c]) {
            bool dark = false;
            if (bitIndex < totalBits) {
              final byte = interleaved[bitIndex >> 3];
              dark = ((byte >> (7 - (bitIndex & 7))) & 1) != 0;
              bitIndex++;
            }
            modules[r][c] = dark;
          }
        }
      }
      upward = !upward;
    }

    // 5. Choose best mask (0..7) with lowest penalty score & write format bits
    int bestMask = 0;
    int bestPenalty = 0x7FFFFFFF;
    List<List<bool>>? bestModules;

    for (int mask = 0; mask < 8; mask++) {
      final candidate = List.generate(
        size,
        (r) => List.generate(size, (c) {
          final base = modules[r][c];
          if (isFunction[r][c]) return base;
          return base ^ _maskBit(mask, r, c);
        }),
      );
      _writeFormatBits(candidate, size, mask);
      final penalty = _computePenalty(candidate, size);
      if (penalty < bestPenalty) {
        bestPenalty = penalty;
        bestMask = mask;
        bestModules = candidate;
      }
    }

    final chosen = bestModules!;
    _writeFormatBits(chosen, size, bestMask);
    return QrCodeMatrix._(size, chosen);
  }

  static bool _maskBit(int mask, int r, int c) {
    return switch (mask) {
      0 => (r + c) % 2 == 0,
      1 => r % 2 == 0,
      2 => c % 3 == 0,
      3 => (r + c) % 3 == 0,
      4 => ((r ~/ 2) + (c ~/ 3)) % 2 == 0,
      5 => ((r * c) % 2) + ((r * c) % 3) == 0,
      6 => (((r * c) % 2) + ((r * c) % 3)) % 2 == 0,
      _ => (((r + c) % 2) + ((r * c) % 3)) % 2 == 0,
    };
  }

  static void _writeFormatBits(List<List<bool>> grid, int size, int mask) {
    // Error correction Level L indicator = 01 (1)
    const ecIndicator = 1;
    final data5 = (ecIndicator << 3) | mask;
    int rem = data5;
    for (int i = 0; i < 10; i++) {
      rem = (rem << 1) ^ ((rem >> 9) * 0x537);
    }
    final bits = ((data5 << 10) | rem) ^ 0x5412;

    bool bit(int idx) => ((bits >> idx) & 1) != 0;

    // Copy 1 around top-left finder
    for (int i = 0; i <= 5; i++) {
      grid[i][8] = bit(i);
    }
    grid[7][8] = bit(6);
    grid[8][8] = bit(7);
    grid[8][7] = bit(8);
    for (int i = 9; i < 15; i++) {
      grid[8][14 - i] = bit(i);
    }

    // Copy 2 split top-right and bottom-left
    for (int i = 0; i < 8; i++) {
      grid[8][size - 1 - i] = bit(i);
    }
    for (int i = 8; i < 15; i++) {
      grid[size - 15 + i][8] = bit(i);
    }
    grid[size - 8][8] = true; // Dark module
  }

  static int _computePenalty(List<List<bool>> grid, int size) {
    int penalty = 0;
    // Rule 1: adjacent modules in row/col of same color (5+)
    for (int i = 0; i < size; i++) {
      int runR = 1;
      int runC = 1;
      for (int j = 1; j < size; j++) {
        if (grid[i][j] == grid[i][j - 1]) {
          runR++;
          if (runR == 5) {
            penalty += 3;
          } else if (runR > 5) {
            penalty += 1;
          }
        } else {
          runR = 1;
        }
        if (grid[j][i] == grid[j - 1][i]) {
          runC++;
          if (runC == 5) {
            penalty += 3;
          } else if (runC > 5) {
            penalty += 1;
          }
        } else {
          runC = 1;
        }
      }
    }
    // Rule 2: 2x2 blocks
    for (int r = 0; r < size - 1; r++) {
      for (int c = 0; c < size - 1; c++) {
        final v = grid[r][c];
        if (v == grid[r][c + 1] && v == grid[r + 1][c] && v == grid[r + 1][c + 1]) {
          penalty += 3;
        }
      }
    }
    return penalty;
  }

  static int _gfMul(int x, int y) {
    int z = 0;
    for (int i = 7; i >= 0; i--) {
      z = (z << 1) ^ ((z >> 7) * 0x11D);
      z ^= ((y >> i) & 1) * x;
    }
    return z;
  }

  static List<int> _rsGeneratorPoly(int degree) {
    final result = List<int>.filled(degree, 0);
    result[degree - 1] = 1;
    int root = 1;
    for (int i = 0; i < degree; i++) {
      for (int j = 0; j < degree; j++) {
        result[j] = _gfMul(result[j], root);
        if (j + 1 < degree) {
          result[j] ^= result[j + 1];
        }
      }
      root = _gfMul(root, 0x02);
    }
    return result;
  }

  static List<int> _rsComputeRemainder(List<int> data, List<int> divisor) {
    final result = List<int>.filled(divisor.length, 0);
    for (final b in data) {
      final factor = b ^ result[0];
      for (int i = 0; i < result.length - 1; i++) {
        result[i] = result[i + 1];
      }
      result[result.length - 1] = 0;
      for (int i = 0; i < divisor.length; i++) {
        result[i] ^= _gfMul(divisor[i], factor);
      }
    }
    return result;
  }
}

/// Renders a crisp, ISO-compliant scannable QR code with quiet zone.
class RealQrCodeWidget extends StatelessWidget {
  final String data;
  final double size;
  final Color foregroundColor;
  final Color backgroundColor;

  const RealQrCodeWidget({
    super.key,
    required this.data,
    this.size = 180,
    this.foregroundColor = const Color(0xFF111827),
    this.backgroundColor = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    final matrix = QrCodeMatrix.encode(data);
    return Semantics(
      label: 'Kode QR: $data',
      image: true,
      child: Container(
        width: size,
        height: size,
        color: backgroundColor,
        padding: EdgeInsets.all(size * 0.12),
        child: CustomPaint(
          size: Size.square(size * 0.76),
          painter: _RealQrPainter(
            matrix: matrix,
            foregroundColor: foregroundColor,
          ),
        ),
      ),
    );
  }
}

class _RealQrPainter extends CustomPainter {
  final QrCodeMatrix matrix;
  final Color foregroundColor;

  const _RealQrPainter({
    required this.matrix,
    required this.foregroundColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = foregroundColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = false;

    final cell = size.width / matrix.size;
    for (int r = 0; r < matrix.size; r++) {
      for (int c = 0; c < matrix.size; c++) {
        if (matrix.modules[r][c]) {
          canvas.drawRect(
            Rect.fromLTWH(
              c * cell,
              r * cell,
              cell + 0.35,
              cell + 0.35,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RealQrPainter oldDelegate) {
    return oldDelegate.matrix != matrix ||
        oldDelegate.foregroundColor != foregroundColor;
  }
}
