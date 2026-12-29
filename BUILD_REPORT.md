# 印盒记 ｜ v1.0.0 构建与验证报告

构建日期：2026-12-24 · 构建源码：Git 提交 **a584501** · 版本：**1.0.0+1**

## 1 交付产物

|项目|值|
|---|---|
|文件|PrintBox-1.0.0-arm64.apk|
|大小|23,672,287 字节，约 22.6 MiB|
|SHA-256|9863a7058c56c659d66316f6710f1941d76a2f2947f7685402200e7690d9b9d7|
|包名|cn.printbox.journal|
|应用名|印盒记|
|versionName / versionCode|1.0.0 / 1|
|minSdk / targetSdk / compileSdk|24 / 35 / 35|
|原生 ABI|arm64-v8a|
|签名方案|APK Signature Scheme v2 与 v3 验证通过|
|签名证书主题|CN=PrintBox Local Android, OU=Development, O=PrintBox|
|证书 SHA-256|291c85d293c941d0b7945fefcc32df9dafdad92054f11548fe640c7ddf3eee4a|

签名密钥保存在工作区外，仓库和源码归档均不包含私钥或密码。

## 2 工具链

- Flutter 3.38.8，Dart 3.10.7
- OpenJDK 21.0.13.1
- Android platform 35 的 android.jar、aapt2、D8、zipalign、apksigner
- sqlite3 2.9.4 对应的 arm64-v8a、armeabi-v7a 与 x86_64 库
- Riverpod 3.0.3、Drift 2.29.0、archive 4.0.7、crypto 3.0.6

依赖版本由 pubspec.lock 锁定，源码仓库随包提供第三方声明与 Apache 2.0 许可文本。

## 3 自动化检查

### 静态分析

0 项诊断。当前容器的常规 flutter analyze 入口会读取 /proc 进程信息并受隔离环境限制，因此使用同一 Dart SDK 与 analyzer 8.2.0 API 对全部 lib 和 test 文件执行分析。

执行文件：/workspace/.pbtool/analyze.dart

结果：Diagnostics: 0

### 自动化测试

命令：

    flutter test --no-pub --concurrency=1 --reporter expanded

结果：15 项全部通过。

|测试文件|数量|覆盖内容|
|---|---:|---|
|test/book_test.dart|11|整数金额、库存和现金分离、联动重算、分摊守恒、多机与手续费、失败损耗、时间顺序、SQLite 事务回滚、备份恢复、坏包拒绝与导出|
|test/ui_test.dart|3|320、390、430 像素宽度下的首页、库存和设置布局|
|test/flow_test.dart|1|空账本界面完成购机、购料、打印、销售，验证利润 23 元与首页净支出 31 元|

核心算例实测结果：累计支出 61 元，累计收入 30 元，净支出 31 元，材料成本 6 元，已售成本 7 元，作品利润 23 元，剩余 900g，剩余价值 54 元。

## 4 APK 构建过程

当前环境的常规 Gradle 下载出口受限，未能运行完整的 flutter build apk。仓库保留标准 Gradle 工程与 tool/build_android.sh，最终交付 APK 使用已验证的离线构建链生成：

1. flutter assemble 为 android-arm64、release 构建 libapp.so 与 flutter_assets。
2. aapt2 编译资源和 AndroidManifest，链接生成 base.apk。
3. javac 编译 MainActivity、ReLinker、AndroidX 与 Kotlin 运行时代码，D8 生成多 DEX classes.dex。
4. 从 Flutter 引擎包提取 arm64 libflutter.so，加入 libapp.so 与 libsqlite3.so。
5. 写入 Flutter assets 与清单。
6. ZIP 压缩后执行 zipalign -P 16 4。
7. 使用 3072 位 RSA 本地证书执行 apksigner v2/v3 签名。

Flutter 缓存中的 libflutter.so 为 144,313,744 字节并含非加载调试段。构建步骤保留 ELF 程序头、全部 PT_LOAD、动态符号、重定位及分配节，仅移除位于非加载区的调试、符号表、字符串表和注释段。处理后为 11,107,656 字节。动态依赖仍为标准 Android 系统库，没有引入新的 native 依赖。

最终 APK 内主要未压缩项目：

|项目|字节|
|---|---:|
|lib/arm64-v8a/libflutter.so|11,107,656|
|lib/arm64-v8a/libapp.so|7,144,368|
|lib/arm64-v8a/libsqlite3.so|1,920,888|
|classes.dex|7,468,640|

## 5 产物验证

已执行并通过：

- apksigner verify --verbose --print-certs，v2 与 v3 为 true，1 个签名者。
- zipalign -P 16 -c 4，对齐验证通过。
- aapt2 dump badging，核对包名、版本、标签、SDK 与 native-code=arm64-v8a。
- ZIP 全量 CRC 测试，无损坏条目。
- DEX 反查确认 MainActivity、FlutterActivity 与 GeneratedPluginRegistrant 存在。
- 检查 DEX 文件头、ARM64 ELF 文件头、三个 native 库架构、AndroidManifest.xml、resources.arsc 与 Flutter AssetManifest。
- 检查 APK 中不存在重复 ZIP 路径。
- 计算并记录最终 SHA-256。

构建脚本和使用说明随源码提供。本报告记录实际产物，不把静态校验等同于真机运行。

## 6 尚未执行的验证

- 没有 Android 真机、adb 或模拟器，因此未执行安装、冷启动、系统键盘、相册、备份恢复与旋转实机测试。
- 标准 Gradle release 构建未在该受限出口环境中完成，需要在可访问依赖源的正常 Flutter/Android 环境复验。
- APK 仅含 arm64-v8a，不含旧款 32 位 ARM 与 x86_64 设备的多 ABI 包。
- iOS 尚未创建 Xcode 工程或构建。

这些限制不改变已完成的源码、领域测试、APK 结构校验和本地签名验证结果，但发布前仍应完成真机回归。
