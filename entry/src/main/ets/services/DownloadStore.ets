import { common } from '@kit.AbilityKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';

export class DownloadRecord {
  name: string = '';
  path: string = '';
  size: number = 0;
  modified: number = 0;
}

export class DownloadStore {
  static directory(context: common.UIAbilityContext): string {
    const directory = `${context.filesDir}/wallpapers`;
    if (!fs.accessSync(directory)) {
      fs.mkdirSync(directory);
    }
    return directory;
  }

  private static truncateUtf8(value: string, maxBytes: number): string {
    let result: string = '';
    let bytes: number = 0;
    for (let index = 0; index < value.length; index++) {
      const code = value.charCodeAt(index);
      let character = value.charAt(index);
      let size: number = code < 0x80 ? 1 : code < 0x800 ? 2 : 3;
      if (code >= 0xd800 && code <= 0xdbff && index + 1 < value.length &&
        value.charCodeAt(index + 1) >= 0xdc00 && value.charCodeAt(index + 1) <= 0xdfff) {
        character += value.charAt(++index);
        size = 4;
      } else if (code >= 0xd800 && code <= 0xdfff) {
        character = '_';
        size = 1;
      }
      if (bytes + size > maxBytes) { break; }
      result += character;
      bytes += size;
    }
    return result;
  }

  static createPath(context: common.UIAbilityContext, suggestedName: string): string {
    const cleaned = suggestedName.replace(/[\\/:*?"<>|\x00-\x1f\x7f]/g, '_')
      .trim().replace(/^[. ]+|[. ]+$/g, '') || 'wallpaper.jpg';
    const extensionMatch = cleaned.match(/\.[a-zA-Z0-9]{1,10}$/);
    const extension = extensionMatch ? extensionMatch[0] : '';
    let stem = extension ? cleaned.slice(0, -extension.length) : cleaned;
    const originalSuffix = stem.endsWith('_原图') ? '_原图' : '';
    if (originalSuffix) { stem = stem.slice(0, -originalSuffix.length); }
    // Keep the suggested name within 200 UTF-8 bytes. This leaves room under
    // NAME_MAX (255) for the timestamp, native image extension and .part suffix.
    const suffixBytes = extension.length + (originalSuffix ? 7 : 0);
    const safeStem = DownloadStore.truncateUtf8(stem, 200 - suffixBytes).replace(/[. ]+$/g, '') || 'wallpaper';
    const safeName = `${safeStem}${originalSuffix}${extension}`;
    return `${DownloadStore.directory(context)}/${Date.now()}_${safeName}`;
  }

  static list(context: common.UIAbilityContext): DownloadRecord[] {
    const directory = DownloadStore.directory(context);
    const records: DownloadRecord[] = [];
    fs.listFileSync(directory).forEach((name: string) => {
      const path = `${directory}/${name}`;
      const stat = fs.statSync(path);
      if (stat.isFile() && !name.endsWith('.crdownload') && !name.endsWith('.part')) {
        const record = new DownloadRecord();
        record.name = name.replace(/^\d+_/, '');
        record.path = path;
        record.size = stat.size;
        record.modified = stat.mtime;
        records.push(record);
      }
    });
    return records.sort((left: DownloadRecord, right: DownloadRecord) => right.modified - left.modified);
  }

  static async exportFile(context: common.UIAbilityContext, record: DownloadRecord): Promise<boolean> {
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [record.name];
    const uris = await new picker.DocumentViewPicker(context).save(options);
    if (uris.length === 0) {
      return false;
    }
    const target = await fs.open(uris[0], fs.OpenMode.READ_WRITE);
    try {
      await fs.copyFile(record.path, target.fd);
    } finally {
      await fs.close(target);
    }
    return true;
  }

  static sizeLabel(bytes: number): string {
    return bytes >= 1048576 ? `${(bytes / 1048576).toFixed(1)} MB` : `${Math.ceil(bytes / 1024)} KB`;
  }
}
