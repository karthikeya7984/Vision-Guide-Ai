declare module 'jpeg-js' {
  export type DecodeOptions = {
    useTArray?: boolean;
    maxMemoryUsageInMB?: number;
    formatAsRGBA?: boolean;
  };

  export type DecodedJpeg = {
    width: number;
    height: number;
    data: Uint8Array;
  };

  export function decode(data: Buffer | Uint8Array, options?: DecodeOptions): DecodedJpeg;

  const jpeg: { decode: typeof decode };
  export default jpeg;
}
