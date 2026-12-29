# 印盒记 ｜ 公开界面与交互调研

调研日 2026-12-24。通过公开商店描述、版本说明、帮助页和截图检索核对。截图中可读的界面元素只证明当时展示的状态。下列路径按可见入口与文档整理，没有登录服务或在真机上操作竞品。页面会随版本变化。链接指向官方内容，原型没有嵌入竞品图片。

## 1 游盒记

[中国区 App Store 与版本记录](https://apps.apple.com/cn/app/id6798053312) · [苹果截图元数据](https://itunes.apple.com/lookup?id=6798053312&country=cn)

|界面证据|可见信息|印盒记取舍|
|---|---|---|
|[收藏列表](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource211/v4/6e/db/ef/6edbef37-e6fa-3f2b-03ca-ac1f2abef1d9/IMG_4360.png/320x480bb.jpg) 与 [双列网格](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/c0/e1/9d/c0e19d70-4167-7821-a007-9aa9019f489c/IMG_4361.png/320x480bb.jpg)|分类横排，顶部有搜索、筛选、视图切换和添加。行内缩略图、说明、价格，网格优先封面|耗材用线盘，作品默认照片墙并可切列表，设备保留回本数字|
|[藏品详情](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource211/v4/0d/56/40/0d564045-c411-e4c4-1578-44cc7f87539a/IMG_4381.PNG/320x480bb.jpg)|前景圆角面板，封面下并列购入价、持有日、日均，下方有编辑、回血与删除|详情分层，中间显示关联批次。删除收在编辑流程并预告账单影响|
|[回血](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource211/v4/4b/ec/72/4bec72d6-b4ea-7026-97cb-f92178ca27e0/IMG_4364.png/320x480bb.jpg)|汇总区并排展示差额和比例，进度条下有原购入和回收，按盈亏看记录|把总回血移到首页。全局按全部现金流，设备单独按关联利润|
|[统计](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource211/v4/3d/4f/66/3d4f66ec-34c2-d5cf-792a-8d8c18b3c112/IMG_4363.png/320x480bb.jpg)|四个摘要、类目环图、数量横条、月度趋势|主屏只留一个主金额，趋势与排行集中到统计|

版本说明还支持按统计类别下钻、调整分类顺序、持有天数和日均价格。收藏品通常一次转手，打印产品可多批售出。因此收藏档案和销售明细要分开建模。

## 2 Spoolery

[中文官网](https://spoolery.app/zh/) · [视觉料架与记录流程](https://spoolery.app/zh/guides/track-3d-printer-filament/) · [成本指南](https://spoolery.app/zh/guides/calculate-3d-print-cost/)

官网展示选择线卷、从颜色到作品、用完一卷后的轮播回顾。公开图片说明描述一页 16 种颜色的料架，指南强调先看颜色、再查材质和重量。记录照片、名称和克数后可以从卷回看作品。官方文字说明用完后可把未记损耗分摊到作品。未取得可直接检查的回顾截图，无法据此确认具体手势、网格列数或配色值。

印盒记用同角度线盘按 HEX 改色，色名、材质、克数和进度同时可读。支持从一卷开始打印，也支持同一批选多卷。实际失败在打印时记录，盘点修正独列。避免一次称重无提示地改变历次成交利润。

## 3 PrintMate

[Google Play 指定包名](https://play.google.com/store/apps/details?id=com.emreyildirim.printmate) 确认材料、电力、人工、机器成本、报价、订单、自动扣料、已付款和待付款、历史复用。以下画面来自[同开发者的 iOS 商店](https://apps.apple.com/us/app/id6743996044)，仅用于交叉参考，Android 的具体布局未独立核实。

- [编辑打印与成本分解](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource211/v4/11/f0/39/11f0395b-bbb9-65ee-cbb4-58210ebdbe0e/screenshot-1.png/320x480bb.jpg) 的用量和时长在总成本之前，可继续查看材料、电力、包装、配送、人工及折旧。印盒记把生产费用和销售费用分步填，减少打印时的输入。
- [耗材库存](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource211/v4/d7/1f/83/d71f83e7-c110-b2b8-b42a-634e511a1b90/screenshot-3.png/320x480bb.jpg) 有品牌搜索、总数、在库、低库存和用尽状态、材质筛选、剩余克数。印盒记让低库存成为可点筛选，提醒不遮住颜色和材质。
- [销售概览](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/ea/e8/71/eae87145-e2c0-5c00-3db8-456522d58862/screenshot-2.png/320x480bb.jpg) 以期间筛选连接销售额、成本、利润、利润率和畅销排行。[添加销售](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/5b/d0/7d/5bd07d7d-ed74-cbd9-9ac3-99845bf6ef89/screenshot-5.png/320x480bb.jpg) 可按毛利档位参考报价。首版只记实际成交和实付费用，报价无现金影响。

## 4 3D Print Pricing

[首页公开计算器](https://3dprintpricing.pro/) · [官方统计帮助](https://3dprintpricing.pro/en/help/analytics-finance-overview)

公开页面的计算器提供 FDM／SLA、克重、打印时间、材料和机器价格，以及加价、售价和利润切换。结果区拆出材料、电力、折旧、利润、成本及客户价。帮助页明确顶部统一时间筛选，总览、财务、生产、客户与渠道各有分工。财务可按分类查订单，生产展示机器时长、耗材、回本与缺陷率。说明以实际付款确认收入。未找到可核实的生产页完整截图或该产品回本公式。

印盒记的全局回血按现金计算，设备回本按该机贡献的已售利润计算。买价只出现在回本分母，避免再次摊入折旧。此公式是本项目设计决定。

## 5 原创方案的验证重点

1. 第一次打开时能否分清累计净支出、回血与设备回本。对首页、设备详情和账单分别提问。
2. 给定「薄荷绿」和 100 g 需求，在料架识别仅余 80 g，尝试保存时应被拦截。
3. 新增一卷和一个作品，分次卖出，回到收藏墙仍只有一款。撤销销售后，线卷余量应保持不变。
4. 深色模式下区分白色线盘与背景、失败数量和金额符号。实际设备上再验证手势、触感、输入法遮挡和无障碍朗读。
