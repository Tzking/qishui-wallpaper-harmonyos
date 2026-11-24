import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { Wallpaper } from '../models/Wallpaper';
import { DownloadStore } from './DownloadStore';
import { PublicImageLoader } from './PublicImageLoader';

export class PreviewDownload {
  private static busy: boolean = false;

  // Public preview only, decoded to at most 1024x1024. Original files continue
  // through the site's authorized flow. Share the anonymous loader and its limits.
  static async save(context: common.UIAbilityContext, item: Wallpaper): Promise<void> {
    if (PreviewDownload.busy) { throw new Error('预览正在保存'); }
    PreviewDownload.busy = true;
    try {
      const pixels = await PublicImageLoader.load(item.thumbnail, 1024, 1024);
      try {
        const packer = image.createImagePacker();
        try {
          const bytes = await packer.packing(pixels, { format: 'image/jpeg', quality: 95 });
          const filePath = DownloadStore.createPath(context, `${item.title || '汽水壁纸'}_预览.jpg`);
          const partial = `${filePath}.part`;
          try {
            const file = fs.openSync(partial, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);
            try {
              const written = fs.writeSync(file.fd, bytes);
              if (written !== bytes.byteLength) { throw new Error('预览写入不完整'); }
            } finally {
              fs.closeSync(file);
            }
            fs.renameSync(partial, filePath);
          } catch (error) {
            try { if (fs.accessSync(partial)) { fs.unlinkSync(partial); } } catch (_) {}
            throw error as Error;
          }
        } finally {
          await packer.release();
        }
      } finally {
        await pixels.release();
      }
    } finally {
      PreviewDownload.busy = false;
    }
  }
}
