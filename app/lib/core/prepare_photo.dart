import 'dart:typed_data';
import 'dart:ui' as ui;

/// Keep animation intact. Downsample oversized stills before sending to the API.
Future<Uint8List> preparePhoto(Uint8List bytes,
    {required bool allowGif}) async {
  if (bytes.length < 12) throw const FormatException('الصورة غير صالحة');
  final head = String.fromCharCodes(bytes.take(12));
  final gif = head.startsWith('GIF8');
  if (gif && allowGif && bytes.length > 1500000) {
    throw const FormatException('حجم الصورة المتحركة يتجاوز 1.5 ميغابايت');
  }
  final supported = (gif && allowGif) ||
      (bytes[0] == 255 && bytes[1] == 216 && bytes[2] == 255) ||
      head.startsWith('\x89PNG\r\n\x1a\n') ||
      (head.startsWith('RIFF') && head.endsWith('WEBP'));
  if (supported && bytes.length <= 1500000) return bytes;

  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      final w = descriptor.width, h = descriptor.height;
      final codec = await descriptor.instantiateCodec(
        targetWidth: w >= h && w > 560 ? 560 : null,
        targetHeight: h > w && h > 560 ? 560 : null,
      );
      try {
        final image = (await codec.getNextFrame()).image;
        try {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          if (png == null || png.lengthInBytes > 1500000) {
            throw const FormatException('تعذّر تصغير الصورة');
          }
          return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
        } finally {
          image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}
