import jpeg from 'jpeg-js';
import { PNG } from 'pngjs';
import { AppError } from './errors.js';

export type DecodedImage = {
  data: Uint8Array;
  width: number;
  height: number;
};

/** About 25 megapixels. Larger pictures are not useful for detection. */
const MAX_PIXELS = 25_000_000;

function rgbaToRgb(rgba: Uint8Array): Uint8Array {
  const rgb = new Uint8Array((rgba.length / 4) * 3);
  for (let source = 0, target = 0; source < rgba.length; source += 4) {
    rgb[target] = rgba[source];
    rgb[target + 1] = rgba[source + 1];
    rgb[target + 2] = rgba[source + 2];
    target += 3;
  }
  return rgb;
}

function checkSize(width: number, height: number): void {
  if (width * height > MAX_PIXELS) {
    throw new AppError(413, 'IMAGE_TOO_LARGE', 'Send a picture of 25 megapixels or less.');
  }
}

function isPng(bytes: Buffer): boolean {
  return bytes.length > 8 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e;
}

function isJpeg(bytes: Buffer): boolean {
  return bytes.length > 3 && bytes[0] === 0xff && bytes[1] === 0xd8;
}

/** Decode a JPEG or PNG picture to three bytes per pixel. */
export function decodeImage(bytes: Buffer, contentType: string): DecodedImage {
  if (contentType === 'image/png' || isPng(bytes)) {
    const png = PNG.sync.read(bytes);
    checkSize(png.width, png.height);
    return { data: rgbaToRgb(png.data), width: png.width, height: png.height };
  }

  if (contentType === 'image/jpeg' || contentType === 'image/jpg' || isJpeg(bytes)) {
    const decoded = jpeg.decode(bytes, { useTArray: true });
    checkSize(decoded.width, decoded.height);
    return {
      data: rgbaToRgb(decoded.data),
      width: decoded.width,
      height: decoded.height,
    };
  }

  throw new AppError(
    415,
    'UNSUPPORTED_MEDIA',
    'The local detector reads JPEG and PNG pictures only.',
  );
}
