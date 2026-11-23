import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { image } from '@kit.ImageKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { Wallpaper } from '../models/Wallpaper';
import { DownloadStore } from './DownloadStore';

export class PreviewDownload {
  // Public preview only. Original files continue through the site's authorized flow.
  static async save(context: common.UIAbilityContext, item: Wallpaper): Promise<void> {
    if (!/^https:\/\//i.test(item.thumbnail)) {
      throw new Error('No HTTPS preview');
    }
    const client = http.createHttp();
    try {
      const response = await client.request(item.thumbnail, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: 15000,
        readTimeout: 30000
      });
      if (response.responseCode !== 200 || !(response.result instanceof ArrayBuffer) ||
        response.result.byteLength > 25 * 1024 * 1024) {
        throw new Error('Preview request failed');
      }
      const source = image.createImageSource(response.result);
      try {
        const info = await source.getImageInfo();
        if (info.size.width * info.size.height > 50000000) {
          throw new Error('Preview is too large');
        }
        const pixelMap = await source.createPixelMap();
        try {
          const packer = image.createImagePacker();
          try {
            const bytes = await packer.packing(pixelMap, { format: 'image/jpeg', quality: 95 });
            const filePath = DownloadStore.createPath(context, `${item.title || '汽水壁纸'}_预览.jpg`);
            const file = fs.openSync(`${filePath}.part`, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);
            try {
              fs.writeSync(file.fd, bytes);
            } finally {
              fs.closeSync(file);
            }
            fs.renameSync(`${filePath}.part`, filePath);
          } finally {
            await packer.release();
          }
        } finally {
          await pixelMap.release();
        }
      } finally {
        await source.release();
      }
    } finally {
      client.destroy();
    }
  }
}
