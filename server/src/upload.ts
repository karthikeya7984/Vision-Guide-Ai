import multer from 'multer';
import { config } from './config.js';
import { AppError } from './errors.js';

const uploader = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: config.maxUploadBytes, files: 1 },
  fileFilter: (_request, file, done) => {
    if (!file.mimetype.startsWith('image/')) {
      done(new AppError(415, 'UNSUPPORTED_MEDIA', 'Send an image file.'));
      return;
    }
    done(null, true);
  },
});

export const readImageUpload = uploader.single('image');
