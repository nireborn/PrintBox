# 印盒记 ｜ 技术架构

版本 v1.0.0 · Android 优先 · Flutter + Dart · SQLite + Drift · Riverpod · 完全离线

相关文档：[产品需求](PRD.md) · [数据库设计](DATABASE.md) · [开发计划](TODO.md) · [构建报告](BUILD_REPORT.md)

## 1 总体原则

应用只保存业务事实，派生结果通过确定性重放生成。设备、耗材、作品、打印批次、销售、手工账单和库存变动都是事实记录；现金账单、剩余库存、剩余价值、批次生产成本、销售分摊和设备回本收益均由领域层重建。

每次写入在一个 Drift/SQLite 事务中完成。领域层验证全部记录并重建派生结果，数据库再更新派生表。任何验证、外键或写入异常都会令整笔事务回滚。该设计避免库存已扣但账单未记，或修改关联数据后利润未重算的半提交状态。

## 2 工程结构

|路径|职责|
|---|---|
|lib/core/money.dart|整数分、毫克、百分比、日期、整除舍入与格式化|
|lib/core/book.dart|业务记录、事实重放、库存、账单、成本分摊、销售与回本计算|
|lib/data/store.dart|Drift 数据库、SQLite schema、读取、索引与事务提交|
|lib/state/app.dart|Riverpod providers、账本 Notifier、偏好、图片和恢复入口|
|lib/services/files.dart|Android 文件桥、照片读取、备份、恢复、CSV、Excel|
|lib/ui/pages.dart|应用外壳、底部导航、首页、账本与通用组件|
|lib/ui/library.dart|设备、耗材、配件库存和作品墙|
|lib/ui/editor.dart|所有新增与编辑表单|
|lib/ui/reports.dart|统计区间、趋势、分类、排行与成功率|
|lib/ui/settings.dart|外观、电价、阈值、自定义分类、导出与清空|
|lib/main.dart|应用初始化、主题、中文区域和启动失败保护|
|android/app/src/main/java/...|FlutterActivity、MethodChannel、SAF 文件访问|
|test|领域、真实 SQLite 事务、界面布局和端到端流程测试|

模块通过数据类型与回调连接。领域层不依赖 Flutter UI，存储层不计算利润，界面不直接拼装库存或账单，便于以后增加 OCR、同步或桌面组件。

## 3 技术栈

|层次|实现|
|---|---|
|客户端|Flutter 3.38.8，Dart 3.10.7|
|状态管理|flutter_riverpod 3.0.3，NotifierProvider、Provider、FutureProvider|
|数据库|drift 2.29.0，通过 NativeDatabase 打开原生 SQLite|
|SQLite|sqlite3 2.9.4，APK 随包携带 arm64-v8a 动态库|
|文件格式|archive 4.0.7 处理 ZIP、CSV 与 XLSX 容器|
|校验|SHA-256 文件清单与完整性校验|
|Android|package cn.printbox.journal，minSdk 24，targetSdk 35|
|权限|无 INTERNET 权限，无账号，无遥测与后台同步|

## 4 状态与界面

Riverpod 的 storeProvider 注入数据库，initialProvider 注入冷启动读取的账本，bookProvider 保存当前不可变 Book 快照。编辑页固定持有所打开时的 base 快照。提交时若内存状态已经变化，会提示重新打开，避免覆盖另一处修改。

底部导航保留首页、库存、作品和统计四个主分支。库存页内切换设备、耗材和配件。中央加号打开设备、耗材、作品、收入、支出的快捷入口。设置从首页打开。详情和编辑使用系统返回栈。

主题在 material 3 ColorScheme 上覆盖主色、背景色和输入样式。默认语言为 zh_CN，人民币符号为 ¥。大金额通过 FittedBox 缩放，列表与表单使用约束宽度、换行与滚动容器。测试覆盖 320、390、430 像素宽度。

## 5 写事务与财务重算

标准写入路径：

1. UI 把金额文本解析为整数分，把克重文本解析为整数毫克，构造待保存业务记录。
2. Journal.change 检查内存版本和并发保护，再调用 Store.commit。
3. Store 在 SQLite 事务中读取旧账本，按需删除记录和更新 records。
4. 写入新照片，检查每张被引用照片存在，清理无引用图片。
5. 用提交后的完整事实重建 Book，验证外键关系、日期顺序、库存非负、可售数量、费用分摊和來源唯一性。
6. 删除并重写 ledger、stock、allocations 三类派生表。
7. 增加 meta.revision，提交事务并替换 Riverpod 状态。

任一步失败时以上步骤全部回滚。因此删除打印能恢复耗材，撤销销售只恢复可售数量但不恢复耗材，修改购入价格会同步影响已售批次成本和剩余价值。

整数除法统一通过 BigInt 乘除和远离零半值舍入。成本按累计消耗差额结转，避免逐件四舍五入后合计漂移。多批次销售按先进先出分配收入、成本和销售费用。设备回本只累计关联已售分摊利润，不把设备买价或残值再次计入作品成本。

## 6 数据存储

Drift 的 GeneratedDatabase 管理 schema 版本 1、迁移、事务和原生连接。当前使用六张表：

- records 保存实体类型与 JSON 业务字段，主键为稳定记录 ID。
- images 保存受引用照片的原始字节。
- ledger 保存重建后的现金流水。
- stock 保存线卷剩余毫克与剩余价值分。
- allocations 保存销售对应的批次成本、收入、费用和件数。
- meta 保存单调递增的修订号。

完整字段和约束见 [数据库设计](DATABASE.md)。照片以 BLOB 存入本地私有 SQLite 文件，单张从系统选择器读入，备份时一并打包。

## 7 本地文件、备份与导出

MainActivity 只响应四种受限操作：取得应用私有根目录、选择一张图片、导入备份、保存导出文件。导入和保存使用 Android Storage Access Framework，不申请全盘存储权限。照片上限 12 MB，备份导入上限 128 MB，解压总量上限 192 MB。

备份格式为 ZIP：

- manifest.json 记录格式、版本、创建时间与每个数据文件的 SHA-256。
- records.json 保存全部业务记录和设置。
- images/记录编号 保存原始图片字节。

恢复时先检查 ZIP、路径白名单、重复项、文件数、总大小、版本、摘要和照片引用，再交给同一个 replace 事务写入。损坏、缺图、重复或超限包不会改动原账本。

Excel 导出生成多工作表 XLSX，CSV 导出生成 UTF-8 ZIP。两者都包含收支、库存、耗用、已售分摊和各类业务流水，并保护公式注入前缀。完整恢复使用备份包，表格导出用于查看和外部分析。

## 8 Android 与构建

仓库包含标准 Gradle 工程、wrapper、targetSdk 35、签名配置读取逻辑和 tool/build_android.sh。发布密钥放在仓库外，构建脚本通过 android/key.properties 读取。

当前隔离环境的 Google Maven、Gradle 插件与部分 Flutter 下载源受限，因此最终 APK 采用已验证的离线构建链：

1. flutter assemble 生成 arm64 release AOT libapp.so 与 flutter_assets。
2. aapt2 编译并链接 Android 资源与 Manifest。
3. javac 与 D8 合并 FlutterActivity、ReLinker、AndroidX 和 Kotlin 运行时。
4. 组合 libapp.so、libflutter.so 与 libsqlite3.so。
5. zipalign 对齐，apksigner 使用 v2/v3 方案签名并验证。

缓存中的 libflutter.so 带非加载调试段。构建时保留全部 PT_LOAD、动态符号、重定位和分配节，移除非加载的调试、符号与注释段，使引擎库由 144 MB 降至约 11 MB。最终 APK 经 ZIP、DEX、ELF 架构、签名、对齐与 badging 检查。

## 9 测试与扩展

自动化分为三层：纯 Dart 领域与金额规则，真实内存 SQLite 事务与备份，Flutter 界面和空账本端到端流程。当前 15 项全部通过。

后续 OCR、打印历史、3MF 与 G-code、RFID、同步、桌面组件和报告可增加新的导入适配器与来源元数据，仍转换为当前业务事实并进入同一验证和事务入口。云同步需要额外设计全局 ID、修订冲突与删除标记，v1 不包含网络代码。

## 10 已验证范围与限制

已完成的证据见 [构建报告](BUILD_REPORT.md)。尚未完成的验证包括 Android 真机或模拟器安装、系统键盘与相册交互、备份恢复实测、长时间使用和标准 Gradle 全量构建。iOS 仅保留跨平台代码结构，未建立 Xcode 工程。
