import { common } from '@kit.AbilityKit';
import { DownloadRecord, DownloadStore } from '../services/DownloadStore';

class DownloadDataSource implements IDataSource {
  private records: DownloadRecord[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number { return this.records.length; }
  getData(index: number): DownloadRecord { return this.records[index]; }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) { this.listeners.push(listener); }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener);
    if (index >= 0) { this.listeners.splice(index, 1); }
  }

  update(records: DownloadRecord[]): void {
    this.records = records;
    this.listeners.forEach((listener: DataChangeListener) => listener.onDataReloaded());
  }
}

@Component
export struct DownloadManager {
  @Prop @Watch('recordsChanged') records: DownloadRecord[] = [];
  @Prop accentColor: string = '#FF2442';
  @Prop dark: boolean = false;
  @Prop bottomInset: number = 0;
  @Prop originalBusy: boolean = false;
  @Prop originalStatus: string = '';
  scroller: Scroller = new Scroller();
  onRefresh: () => void = () => {};
  onExport: (record: DownloadRecord) => void = () => {};
  onPreview: (record: DownloadRecord) => void = () => {};
  onDeleted: () => void = () => {};
  @State private editing: boolean = false;
  @State private selected: string[] = [];
  @State private deleting: boolean = false;
  @State private status: string = '';

  private source: DownloadDataSource = new DownloadDataSource();

  aboutToAppear(): void { this.source.update(this.records); }

  private foreground(): string { return this.dark ? '#F3F5F8' : '#182230'; }
  private secondary(): string { return this.dark ? '#A7B0BE' : '#697586'; }
  private accentWash(): string { return `#${this.dark ? '26' : '14'}${this.accentColor.slice(1)}`; }
  private isVideo(record: DownloadRecord): boolean { return /\.mp4$/i.test(record.name) || /\.mp4$/i.test(record.path); }

  private recordsChanged(): void {
    this.source.update(this.records);
    const available = this.records.map((record: DownloadRecord) => record.path);
    this.selected = this.selected.filter((path: string) => available.includes(path));
  }

  private toggle(record: DownloadRecord): void {
    if (this.deleting) { return; }
    this.selected = this.selected.includes(record.path) ?
      this.selected.filter((path: string) => path !== record.path) : [...this.selected, record.path];
  }

  private cancel(): void {
    if (this.deleting) { return; }
    this.selected = [];
    this.editing = false;
    this.status = '';
  }

  private confirmDelete(): void {
    if (this.deleting || this.selected.length === 0) { return; }
    const targets = this.records.filter((record: DownloadRecord) => this.selected.includes(record.path));
    if (targets.length === 0) { this.status = '所选文件已变化，请刷新列表'; return; }
    AlertDialog.show({
      title: `删除 ${targets.length} 张壁纸？`,
      message: '将从应用下载目录中永久删除所选文件，此操作无法撤销。',
      autoCancel: true,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '删除', fontColor: '#E25353', action: () => { this.remove(targets); } }
    });
  }

  private async remove(targets: DownloadRecord[]): Promise<void> {
    if (this.deleting) { return; }
    this.deleting = true;
    this.status = `正在删除 0/${targets.length}`;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const result = await DownloadStore.deleteRecords(context, targets, (completed: number, total: number) => {
        this.status = `正在删除 ${completed}/${total}`;
      });
      this.selected = result.failed;
      this.editing = result.failed.length > 0;
      this.status = `已删除 ${result.deleted.length} 项，失败 ${result.failed.length} 项` +
        (result.failed.length > 0 ? '；失败项已保留选择，可重试' : '');
      this.onDeleted();
    } catch (_) {
      this.status = '删除失败，所选文件已保留，请重试';
    } finally {
      this.deleting = false;
    }
  }

  @Builder
  private FileRow(record: DownloadRecord) {
    Row({ space: 12 }) {
      Row({ space: 12 }) {
        if (this.editing) {
          Text(this.selected.includes(record.path) ? '●' : '○')
            .fontSize(25).fontColor(this.selected.includes(record.path) ? this.accentColor : this.secondary())
            .width(28).textAlign(TextAlign.Center)
        }
        if (this.isVideo(record)) {
          Text('视频').width(58).height(70).textAlign(TextAlign.Center).fontSize(13)
            .fontColor(this.accentColor).backgroundColor(this.dark ? '#202A38' : '#F1F4F8')
            .borderRadius(10).border({ width: 1, color: this.accentColor })
        } else {
          Image(`file://${record.path}`).width(58).height(70).objectFit(ImageFit.Cover).borderRadius(10)
        }
        Column({ space: 7 }) {
          Text(record.name).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.foreground())
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          Text(DownloadStore.sizeLabel(record.size)).fontSize(12).fontColor(this.secondary()).width('100%')
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      }.layoutWeight(1)
      .onClick(() => { if (this.editing) { this.toggle(record); } else { this.onPreview(record); } })
      .gesture(LongPressGesture().onAction(() => {
        if (!this.deleting) { this.editing = true; if (!this.selected.includes(record.path)) { this.toggle(record); } }
      }))
      Button('导出').fontSize(13).height(40).borderRadius(20).padding({ left: 16, right: 16 })
        .fontColor(this.accentColor).backgroundColor(this.accentWash()).enabled(!this.deleting)
        .onClick(() => this.onExport(record))
    }
    .width('100%').padding(12).borderRadius(14)
    .backgroundColor(this.selected.includes(record.path) ? this.accentWash() :
      (this.dark ? '#19212D' : '#FFFFFF'))
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 10 }) {
        Column({ space: 4 }) {
          Text(this.editing ? `已选 ${this.selected.length} 项` : '我的下载')
            .fontSize(23).fontWeight(FontWeight.Bold).fontColor(this.foreground())
          Text(this.editing ? '点按选择文件，删除前会再次确认' : `${this.records.length} 张壁纸 · 点按查看原图，长按管理`)
            .fontSize(12).fontColor(this.secondary())
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Button(this.editing ? '取消' : '编辑').fontSize(13).height(40).borderRadius(20)
          .padding({ left: 16, right: 16 }).fontColor(this.accentColor)
          .backgroundColor(this.accentWash()).enabled(!this.deleting)
          .onClick(() => { if (this.editing) { this.cancel(); } else { this.editing = true; } })
        if (!this.editing) {
          Button('刷新').fontSize(13).height(40).borderRadius(20).padding({ left: 16, right: 16 })
            .fontColor(this.accentColor).backgroundColor(this.accentWash())
            .onClick(() => this.onRefresh())
        }
      }.width('100%')
      if (this.originalBusy || this.originalStatus.length > 0) {
        Row({ space: 8 }) {
          if (this.originalBusy) { LoadingProgress().width(18).height(18).color(this.accentColor) }
          Text(this.originalStatus || '正在下载原图…').fontSize(12).fontColor(this.secondary()).layoutWeight(1)
        }.width('100%')
      }
      if (this.status.length > 0) {
        Text(this.status).fontSize(12).fontColor(this.secondary()).width('100%')
      }
      if (this.editing) {
        Row({ space: 12 }) {
          Button(this.selected.length === this.records.length && this.records.length > 0 ? '取消全选' : '全选')
            .fontSize(13).height(40).borderRadius(20).padding({ left: 16, right: 16 })
            .fontColor(this.accentColor).backgroundColor(this.accentWash())
            .enabled(!this.deleting).onClick(() => {
              this.selected = this.selected.length === this.records.length ? [] :
                this.records.map((record: DownloadRecord) => record.path);
            })
          Blank()
          Button(this.deleting ? '正在删除…' : `删除所选 (${this.selected.length})`)
            .fontSize(13).height(40).borderRadius(20).padding({ left: 16, right: 16 })
            .backgroundColor('#D94F4F').fontColor(Color.White)
            .enabled(!this.deleting && this.selected.length > 0).onClick(() => this.confirmDelete())
        }.width('100%')
      }
      if (this.records.length === 0) {
        Column({ space: 12 }) {
          Text('还没有下载的壁纸').fontSize(18).fontColor(this.foreground())
          Text('保存的原图会显示在这里').fontSize(13).fontColor(this.secondary())
          Button('刷新列表').fontSize(13).height(40).borderRadius(20).padding({ left: 16, right: 16 })
            .fontColor(this.accentColor).backgroundColor(this.accentWash()).onClick(() => this.onRefresh())
        }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center).padding({ bottom: this.bottomInset })
      } else {
        List({ space: 10, scroller: this.scroller }) {
          LazyForEach(this.source, (record: DownloadRecord) => {
            ListItem() { this.FileRow(record) }
          }, (record: DownloadRecord) => record.path)
          ListItem() {
            Column() {
              Text('文件保存在应用内，卸载前请先导出').fontSize(11).fontColor(this.secondary())
                .width('100%').textAlign(TextAlign.Center)
            }.width('100%').padding({ top: 8, bottom: this.bottomInset + 12 })
          }
        }.layoutWeight(1).width('100%').scrollBar(BarState.Off)
      }
    }.width('100%').height('100%').padding({ left: 16, right: 16, top: 14, bottom: 12 })
    .backgroundColor(Color.Transparent)
  }
}
