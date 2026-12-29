# 印盒记 ｜ SQLite 与 Drift 数据设计

版本 v1.0.0 · SQLite schema 1 · 原生 SQLite + Drift 事务

相关文档：[产品需求](PRD.md) · [技术架构](ARCHITECTURE.md) · [开发计划](TODO.md)

## 1 设计口径

v1 使用业务事实文档和派生索引表。records 保存完整业务记录，images 保存原始照片；ledger、stock、allocations 是可由业务事实重建的派生表。每次事务提交后，领域层从全部事实重新计算派生表，数据库以一个事务替换旧结果。

这种结构优先保证个人账本的离线一致性、完整重算和迁移安全。后续如需大数据量报表或云同步，可在保持记录 ID 和领域规则不变的前提下扩展关系表或增量索引。

## 2 单位与标识

- 金额字段使用整数分，字段名以 _fen 结尾。数据库不保存浮点金额。
- 重量使用整数毫克，字段名以 _mg 结尾。
- 日期使用本地业务日 YYYY-MM-DD，应用在写入时校验合法公历日期且不得晚于今天。
- 记录 ID 使用时间戳基数与安全随机数组成，满足 [a-zA-Z0-9_-]{1,100}。
- 图片 ID 使用 8 至 64 位小写字母和数字。
- 修订号 meta.revision 为单调递增整数，用于发现界面与当前内存版本不一致。

## 3 实际表结构

### records

    CREATE TABLE records(
      id TEXT PRIMARY KEY NOT NULL,
      kind TEXT NOT NULL,
      payload TEXT NOT NULL
    );
    CREATE INDEX record_type ON records(kind, id);

kind 允许 device、roll、work、job、sale、cash、setting、adjust。payload 是 UTF-8 JSON，保存对应业务字段。应用在反序列化后校验类型、字段、金额、日期、照片引用和关联关系。

恢复备份或升级时需要从旧 payload 读取缺失字段时，领域模型为选填字段提供空值规则。删除不存在或被引用的记录由领域层重建校验阻止。

### images

    CREATE TABLE images(
      id TEXT PRIMARY KEY NOT NULL,
      content BLOB NOT NULL
    );

只有被 records.payload 的 photos 数组引用的图片才会提交。写入事务比较所有 photos 引用与 images 表中的 ID，发现缺图或孤立图片时拒绝并回滚。

### ledger

    CREATE TABLE ledger(
      source TEXT REFERENCES records(id) ON DELETE CASCADE,
      day TEXT NOT NULL,
      category TEXT NOT NULL,
      amount_fen INTEGER NOT NULL CHECK(amount_fen <> 0)
    );
    CREATE INDEX ledger_day ON ledger(day, category);

ledger 是重建后的现金流水。负数表示支出，正数表示收入。source 指向产生流水的设备、耗材、打印批次、作品销售或手工账单。统计、首页和导出一律引用该结果。

购买设备、耗材时各生成一次支出。打印记录中的电费、配件和其他成本只在填写金额或引用一笔已付账单时参与现金计算。销售生成收入，包装、运费和手续费按填写方式形成支出。设备出售和闲置耗材转卖生成收入。

### stock

    CREATE TABLE stock(
      roll TEXT PRIMARY KEY REFERENCES records(id) ON DELETE CASCADE,
      remaining_mg INTEGER NOT NULL CHECK(remaining_mg >= 0),
      value_fen INTEGER NOT NULL CHECK(value_fen >= 0)
    );

stock 只保存有初始重量的线卷。remaining_mg 为当前剩余克重换算毫克，value_fen 为期末剩余价值。计算按累计消耗比例舍入，使用相邻状态的价值差结转每次用量成本。

### allocations

    CREATE TABLE allocations(
      sale TEXT REFERENCES records(id) ON DELETE CASCADE,
      job TEXT REFERENCES records(id) ON DELETE CASCADE,
      units INTEGER NOT NULL CHECK(units > 0),
      revenue_fen INTEGER NOT NULL,
      cost_fen INTEGER NOT NULL,
      fees_fen INTEGER NOT NULL,
      PRIMARY KEY(sale, job)
    );

allocations 表示一笔销售如何分配到一个或多个打印批次。收入、生产成本和销售费用按件数比例分配，利润等于 revenue_fen - cost_fen - fees_fen。多批次按打印日期和稳定 ID 先进先出。

### meta

    CREATE TABLE meta(
      revision INTEGER NOT NULL
    );

初始化时插入 revision=0。每次成功提交后递增一次。读取旧修订的事务会在写入前被拒绝。

## 4 业务记录字段

records.payload 的核心字段如下。所有金额单位为分，重量单位为毫克。

|kind|字段|
|---|---|
|device|name、brand、model、type、day、price、channel、watts、state、exit、resale、photos、note、group|
|roll|name、brand、type、day、price、weight、initialLoss、color、opened、location、channel、photos、note、group|
|work|name、day、type、source、url、photos、note|
|job|work、device、day、uses、ok、fail、reserved、minutes、power、parts、other、powerLink、partsLink、otherLink、note|
|sale|work、job、day、qty、price、channel、pack、ship、commission、packLink、shipLink、commissionLink、note|
|cash|direction、type、price、channel、work、photos、note|
|adjust|roll、day、type、delta、price、channel、note|
|setting|mode、theme、rate、threshold、start、brands、materials、incomes、expenses|

job.uses 是数组，每项包含 roll、mg、waste。mg 为实际总消耗，waste 为其中的失败或损耗重量。sale 的 price 是扣费前成交总额，pack、ship、commission 分别表示包装、运费和平台手续费。

photo 引用仅保存图片 ID，不把私有文件绝对路径写入数据库。图片原始字节保存在同库 images 表，备份包使用 images/图片ID 路径。

## 5 事务流程

Store.commit 在 Drift transaction 内执行：

1. 若提供 expected，核对 meta.revision。
2. 读取事务前账本。
3. replace 时清空 records 和 images。
4. 删除指定记录，插入或更新待保存记录。
5. 插入新照片，检查全部照片引用，删除不再引用的图片。
6. 从业务事实重新构造 Book。任何异常均中断事务。
7. 清空并重写 ledger、stock、allocations。
8. 更新 meta.revision 并提交。

外键约束为 ON DELETE CASCADE，应用层在每个事务中仍先重建全部关联，禁止依赖孤立派生行。PRAGMA foreign_keys 和 secure_delete 在数据库打开时启用。

## 6 关键约束

- 设备名称、分类必填，状态限定为在用、闲置、已出售、报废。已出售必须有有效处置日期与售价。
- 线卷初始净重必须大于 0，初始耗用不得超过初始净重，颜色必须为 #RRGGBB。
- 线卷库存前缀不得小于 0，打印消耗不得超出可用库存，调整不得把库存变成负数。
- 打印日期不得早于打印机或所用线卷购入日，不得晚于设备退出日。
- 成功数与失败数不得同时为 0，自用与赠送件数不得超过成功数。
- 失败重量不得超过该卷总用量。
- 整批成功数为 0 时不可销售，累计售出不得超出可售数量。
- 销售必须为已收款，销售数量和成交金额大于 0，所引用批次必须早于或等于销售日。
- 分摊到某笔人工已付账单的费用不得超过该账单金额。
- 删除存在销售、打印或其他关联依赖的记录时阻止删除并说明原因。

## 7 计算说明

剩余价值按已消耗比例计算：

    剩余价值 = 购买价格 - 已消耗重量 / 初始净重 × 购买价格

每次打印材料成本取本次消耗后的累计成本差值，避免浮点和重复舍入：

    本次材料成本 = 成本(累计已用 + 本次用量) - 成本(累计已用)

批次生产成本包括材料成本、电费、配件成本和其他成本。作品利润只按已售分配的批次成本与销售费用计算。设备回本收益等于关联销售分摊利润之和，设备买价与残值不重复加入。

## 8 备份结构

完整备份是 ZIP 文件：

- manifest.json，包含 format=printbox、version=1、created 和 files 摘要表。
- records.json，全部业务记录数组。
- images/图片ID，图片原始字节。

恢复检查白名单、重复路径、条目数、解压大小、manifest 版本、逐文件 SHA-256、记录合法性和照片引用完整性。验证全部通过后才调用 replace 事务。

## 9 迁移与扩展

schemaVersion 当前为 1。以后修改表结构时同时增加版本和迁移步骤，迁移前后都执行完整性校验；恢复旧备份时先在副本迁移。新增导入功能应保留来源外部 ID 和重复检测键，再转换为当前 kind。云同步另需全局 ID、冲突修订和删除标记，不应直接复制本机记录。
