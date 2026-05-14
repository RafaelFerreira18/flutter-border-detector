import 'dart:isolate';
import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// Resultado do processamento de imagem.
class ProcessingResult {
  final Uint8List originalBytes;
  final Uint8List grayscaleBytes;
  final Uint8List edgeBytes;
  final int width;
  final int height;

  const ProcessingResult({
    required this.originalBytes,
    required this.grayscaleBytes,
    required this.edgeBytes,
    required this.width,
    required this.height,
  });
}

/// Parâmetros enviados ao isolate de processamento.
class _ProcessParams {
  final Uint8List inputBytes;
  final int threshold;
  _ProcessParams(this.inputBytes, this.threshold);
}

/// Processa a imagem (grayscale + Sobel) em um isolate separado.
Future<ProcessingResult> processImage(
    Uint8List inputBytes, int threshold) async {
  return await Isolate.run(
      () => _processInBackground(_ProcessParams(inputBytes, threshold)));
}

ProcessingResult _processInBackground(_ProcessParams params) {
  final src = img.decodeImage(params.inputBytes);
  if (src == null) throw Exception('Não foi possível decodificar a imagem.');

  // --- Redimensiona para no máximo 1024px no lado maior (performance) ---
  final img.Image resized;
  if (src.width > 1024 || src.height > 1024) {
    resized = img.copyResize(src,
        width: src.width > src.height ? 1024 : null,
        height: src.height >= src.width ? 1024 : null,
        interpolation: img.Interpolation.linear);
  } else {
    resized = src;
  }

  // --- Grayscale ---
  final gray = img.grayscale(resized);

  // --- Detecção de bordas (operador Sobel) ---
  final edgeImg = _sobelEdgeDetection(gray, params.threshold);

  // Encode para bytes PNG
  final originalBytes =
      Uint8List.fromList(img.encodeJpg(resized, quality: 85));
  final grayscaleBytes = Uint8List.fromList(img.encodePng(gray));
  final edgeBytes = Uint8List.fromList(img.encodePng(edgeImg));

  return ProcessingResult(
    originalBytes: originalBytes,
    grayscaleBytes: grayscaleBytes,
    edgeBytes: edgeBytes,
    width: resized.width,
    height: resized.height,
  );
}

/// Aplica o operador Sobel para detecção de bordas.
///
/// O Sobel usa dois kernels 3×3:
///   Gx = [[-1,0,1],[-2,0,2],[-1,0,1]]
///   Gy = [[-1,-2,-1],[0,0,0],[1,2,1]]
///
/// Para cada pixel, calcula |Gx| + |Gy| (aproximação rápida da magnitude).
/// Pixels com magnitude > threshold ficam brancos (borda); os demais, pretos.
img.Image _sobelEdgeDetection(img.Image gray, int threshold) {
  final w = gray.width;
  final h = gray.height;
  final output = img.Image(width: w, height: h);

  for (int y = 1; y < h - 1; y++) {
    for (int x = 1; x < w - 1; x++) {
      // Lê luminância de vizinhos (canal red = gray em imagem grayscale)
      final int p00 = _lum(gray, x - 1, y - 1);
      final int p10 = _lum(gray, x, y - 1);
      final int p20 = _lum(gray, x + 1, y - 1);
      final int p01 = _lum(gray, x - 1, y);
      final int p21 = _lum(gray, x + 1, y);
      final int p02 = _lum(gray, x - 1, y + 1);
      final int p12 = _lum(gray, x, y + 1);
      final int p22 = _lum(gray, x + 1, y + 1);

      final int gx = (-p00 + p20) + 2 * (-p01 + p21) + (-p02 + p22);
      final int gy = (-p00 - 2 * p10 - p20) + (p02 + 2 * p12 + p22);

      // Magnitude aproximada (sem raiz quadrada para performance)
      final int magnitude = (gx.abs() + gy.abs()).clamp(0, 255);
      final int value = magnitude > threshold ? 255 : 0;

      output.setPixelRgba(x, y, value, value, value, 255);
    }
  }
  return output;
}

int _lum(img.Image image, int x, int y) {
  final pixel = image.getPixel(x, y);
  return pixel.r.toInt();
}
