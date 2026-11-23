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

  static createPath(context: common.UIAbilityContext, suggestedName: string): string {
    const safeName = suggestedName.replace(/[\\/:*?"<>|\x00-\x1f]/g, '_').slice(-120) || 'wallpaper.jpg';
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
