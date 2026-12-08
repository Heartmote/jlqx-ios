# 精灵骑行 iOS 版（JlqxIOS）

Android 版「精灵骑行助手」的原生 iOS 移植，功能与交互保持一致。

## 技术栈
- Swift + SwiftUI（原生）
- MapKit（系统地图，中国大陆返回 GCJ-02，与 Android 腾讯地图坐标系一致）
- URLSession + CryptoKit（网络请求 + SHA256 签名，无第三方依赖）
- XcodeGen（生成 .xcodeproj，避免提交工程文件）

## 目录结构
```
JlqxIOS/
  project.yml              # XcodeGen 工程声明
  JlqxIOS/
    JlqxIOSApp.swift       # App 入口
    Core/                  # 主题/坐标转换/存储/模型（与 Android 对齐）
      Theme.swift
      CoordTransform.swift
      Defaults.swift
      Prefs.swift
      Models.swift
    Network/
      JlqxApi.swift        # 接口客户端（签名/路由/续期/业务封装）
    App/
      Locator.swift        # CoreLocation 定位（精度分级）
      AppState.swift       # 全局状态 + 业务逻辑
    UI/
      ContentView.swift    # 地图主界面
      LoginView.swift      # 手机号短信登录
      CarPanel.swift       # 车辆详情面板
```

## 如何编译（三种方式任选）

### 方式 A：GitHub Actions 云端编译（推荐，无需 Mac）
1. 把整个仓库推到 GitHub（含 .github/workflows/build-ios.yml）
2. 进入 Actions → Build iOS IPA → Run workflow
3. 等几分钟，下载 artifact「JlqxIOS-unsigned」得到 `JlqxIOS-unsigned.ipa`

### 方式 B：本地 Mac + Xcode
```bash
brew install xcodegen
cd JlqxIOS
xcodegen generate
open JlqxIOS.xcodeproj
# 选真机 target，直接 Run
```

### 方式 C：无 Mac 但用爱思助手签名（得到 ipa 后）
把 ipa 拖进爱思助手 → IPA 签名 → 用免费 Apple ID 签 → 装真机。

## 安装到真机（iPhone 13 / iOS 17+）

iPhone 13 不支持 TrollStore（系统太高），走**免费 Apple ID 侧载**：
- 工具：Sideloadly（Windows/Mac 都有）或爱思助手
- 免费 Apple ID 签名有效期 7 天，到期续签一次即可，App 数据不丢
- 免费账号限制：最多 3 台设备、10 个 App ID

## 与 Android 版对齐的功能
- 手机号短信登录（含 refreshToken 自动续期）
- 地图找车（网格并发查询，骑行中只显示自己的车）
- 无视距离开锁（车辆坐标作用户位置）
- 还车 / 临时锁车 / 恢复骑行（回查服务端真实状态）
- 唤铃找车
- 钱包余额 / 订单 / 骑行卡查询

## 尚未实现（后续可补）
- 钱包充值 / 购买骑行卡（受限于微信支付 open_id，与 Android 同样的阻塞点）
- 历史记录快速入口 UI

## 注意事项
- 该 App 未上架 App Store，仅用于自用测试，签名有效期 7 天
- 首次打开需授权「使用 App 期间」定位权限