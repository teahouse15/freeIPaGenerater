# 记账 iOS

原生 iOS 个人记账 App（SwiftUI + SwiftData，iOS 17+），记账空间的原生版，数据存本地。

## 功能
- 本周期 / 明细 / 账单三页签，浅紫大圆角风格
- 记一笔：金额、收支、分类、日期时间、备注
- 截图识别 / 识别剪贴板截图：Vision 本地 OCR 提取金额、商家、时间预填
- 进 App 自动检测剪贴板新截图，提示识别记账
- 重复记账计划：每天/工作日/每周/每两周/每月，到期自动入账（基金定投）
- 异常提醒：单笔超阈值、分类本月超上月
- CSV 导出

## 构建
GitHub Actions（macos runner + XcodeGen）自动编译未签名 IPA，见 Actions 页面的 artifact `JiZhang-unsigned-ipa`，下载解压得 `JiZhang-unsigned.ipa`，自行签名安装。
