import { common } from '@kit.AbilityKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';

export class DownloadRecord {
  name: string = '';
  path: string = '';
  size: number = 0;
  modified: number = 0;
}

export class DownloadDeleteResult {
  deleted: string[] = [];
  failed: string[] = [];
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
      if (!DownloadStore.directName(directory, `${directory}/${name}`)) { return; }
      const path = `${directory}/${name}`;
      try {
        const stat = fs.lstatSync(path);
        if (!stat.isFile() || stat.isSymbolicLink() || stat.size <= 0) { return; }
        const record = new DownloadRecord();
        record.name = name.replace(/^\d+_/, '');
        record.path = path;
        record.size = stat.size;
        record.modified = stat.mtime;
        records.push(record);
      } catch (_) {}
    });
    return records.sort((left: DownloadRecord, right: DownloadRecord) => right.modified - left.modified);
  }

  // Only exact, listed direct children are eligible. Never normalize caller paths:
  // aliases such as ../, duplicate separators and URI encodings must be rejected.
  private static directName(directory: string, path: string): string {
    const prefix = `${directory}/`;
    if (!path.startsWith(prefix)) { return ''; }
    const name = path.slice(prefix.length);
    if (!name || name === '.' || name === '..' || /[\\/\\\\\x00-\x1f\x7f]/.test(name) ||
      name.toLowerCase().endsWith('.part') || name.toLowerCase().endsWith('.crdownload')) { return ''; }
    return name;
  }

  static async deleteRecords(context: common.UIAbilityContext, records: DownloadRecord[],
    onProgress: (completed: number, total: number) => void = () => {}): Promise<DownloadDeleteResult> {
    const result = new DownloadDeleteResult();
    const directory = `${context.filesDir}/wallpapers`;
    const seen: string[] = [];
    const targets = records.filter((record: DownloadRecord) => {
      if (seen.includes(record.path)) { return false; }
      seen.push(record.path);
      return true;
    });
    for (let index = 0; index < targets.length; index++) {
      const record = targets[index];
      try {
        const name = DownloadStore.directName(directory, record.path);
        if (!name) { throw new Error('不允许删除下载目录外的文件或临时文件'); }
        // lstat (API 9+) inspects the link itself rather than following it.
        // Check both trusted parent levels again for each deletion, fail closed.
        const rootStat = fs.lstatSync(context.filesDir);
        const directoryStat = fs.lstatSync(directory);
        if (rootStat.isSymbolicLink() || !rootStat.isDirectory() ||
          directoryStat.isSymbolicLink() || !directoryStat.isDirectory() ||
          !fs.listFileSync(directory).includes(name)) { throw new Error('下载目录不可用'); }
        const stat = fs.lstatSync(record.path);
        if (stat.isSymbolicLink() || !stat.isFile()) { throw new Error('仅可删除普通下载文件'); }
        await fs.unlink(`${directory}/${name}`);
        result.deleted.push(record.path);
      } catch (_) {
        result.failed.push(record.path);
      }
      onProgress(index + 1, targets.length);
    }
    return result;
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
