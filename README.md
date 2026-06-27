# ClipText

一个 Android 音频、视频声音内录转文字 APP。转写完成后可在详情页与 AI 对话，进行总结、分析、提取要点等。

亦可以作为学习使用 Dart 开发简单应用的模板案例。

## 主要功能点

### 🎙️ 系统音频录制

- **悬浮窗录制**：支持系统级悬浮窗，可配合内录使用
- **内录功能**：通过 MediaProjection 录制系统音频（当前默认绑定 Chrome 包名）
- **后台录制**：录制过程中可切换应用
- **WAV 格式**：录制完成后自动将 PCM 转为 WAV 保存至外部存储 `Recordings` 目录

> 录制页波形为静态展示；「实时转录」「笔记」「图层」等 UI 尚未接入业务逻辑。

### 📝 智能语音转文字

- **双引擎**：设置中可切换 **讯飞** 或 **通义千问（DashScope）**
- **讯飞**：录音文件转写 API，异步提交，详情页手动刷新/轮询结果
- **通义千问**：≤10MB 同步转写（`qwen3-asr-flash`）；>10MB 自动走 `qwen3-asr-flash-filetrans` 异步流程（临时 OSS 上传 + 轮询）
- **单条转写**：在音频库对单条录音提交转写任务（无批量入口）
- **本地存储**：转写任务与结果保存在本地 JSON 文件，支持离线查看

### 🤖 AI 智能对话

- **ChatGPT 兼容接口**：支持 OpenAI API 及兼容 Base URL
- **基于转写文本问答**：首轮携带完整转写内容，多轮对话携带历史问答上下文
- **对话历史**：按转写任务 orderId 持久化，再次打开 AI 面板可加载历史
- **Markdown 渲染**：AI 回复支持 Markdown 显示
- **复制与分享**：转写正文与 AI 回复均支持复制、系统分享

> 使用 AI 功能前需在设置中配置 OpenAI API Key（可与转写配置分开保存）。

### 📚 转写存档

- **列表浏览**：按创建时间倒序展示所有转写任务
- **状态标签**：区分「转换中」（文本为空）与「已转录」
- **搜索**：按文件名或转写正文关键词过滤
- **筛选**：全部 / 已转录 / 已同步（录音已上传 S3）/ 草稿（转写未完成）
- **详情与 AI**：跳转转写详情页查看全文、播放原音频、发起 AI 对话

### 🎵 音频库

- **列表管理**：扫描本地 WAV 录音，显示大小、时间
- **内置播放器**：播放/暂停、进度条、时长显示
- **转写入口**：未提交任务显示「转写」；已提交显示「查看」或处理中状态
- **S3 上传**：配置 S3/MinIO 后可上传录音至云端
- **分享**：上传后可复制云端 URL 或通过系统分享（含微信等）

### ⚙️ 系统设置

- **转写引擎**：讯飞（AppID + SecretKey）/ 通义千问（API Key、Base URL、模型）
- **AI 配置**：OpenAI API Key、Base URL、模型（可选，AI 功能依赖此项）
- **S3 云端存储**：Endpoint、Bucket、Region、AK/SK、前缀、Path-Style 开关
- **权限**：录音、存储、悬浮窗、MediaProjection 等需在系统中授权

### 🔧 技术特性

- **Flutter**：目标平台 Android
- **原生插件**：`system_audio_recorder` 实现系统音频录制
- **本地存储**：SharedPreferences（配置）+ JSON 文件（转写、AI 历史、录音元数据）
- **网络**：HTTP/HTTPS 调用讯飞、百炼、OpenAI 及 S3 兼容接口
- **UI**：Material Design 3（Sonic Editorial 风格）

## 应用结构

底部四个 Tab：**录制** / **音频** / **转写存档** / **设置**

## 功能截图

### 1. 录音

<img src="./docs/images/1-0.jpg" alt="录制" height="400">

### 2. 录音列表

<div style="display: flex; gap: 20px; flex-wrap: wrap;">
  <img src="./docs/images/2-0.jpg" alt="录制列表" height="400">
  <img src="./docs/images/2-1.jpg" alt="转文字" height="400">
</div>

### 3. 转写存档

<div style="display: flex; gap: 20px; flex-wrap: wrap;">
  <img src="./docs/images/3-0.jpg" alt="文本库" height="400">
  <img src="./docs/images/3-1.jpg" alt="查看文本原文" height="400">
  <img src="./docs/images/3-2.jpg" alt="AI对话" height="400">
</div>

### 4. 设置

<img src="./docs/images/4-0.jpg" alt="设置" height="400">

## 运行与调试

### 1. 安装依赖

```bash
flutter pub get
```

### 2. 连接设备或启动模拟器

- 连接 Android 真机（推荐 Android 10+，开启 USB 调试）
- 或在 Android Studio / VS Code 启动模拟器

### 3. 运行项目

```bash
flutter run
```

多设备时：

```bash
flutter devices
flutter run -d <设备ID>
```

### 4. 构建 Release

```bash
./build_release.sh
```

或：

```bash
flutter build apk --release
```

APK 输出目录：`build/app/outputs/flutter-apk/`，脚本可重命名为 `clip-text-版本号.apk`。

### 5. 注意事项

- **权限**：首次运行需允许录音、存储、投屏等权限
- **Android 14+**：已在 `AndroidManifest.xml` 声明 `FOREGROUND_SERVICE_MEDIA_PROJECTION` 等权限
- **内录**：建议在真机测试；部分模拟器不支持 MediaProjection
- **转写引擎**：
  - 讯飞：异步，详情页刷新获取结果
  - 通义千问：小文件同步；大文件自动异步 filetrans
- **热重载**：开发时 `r` 热重载，`R` 热重启

### 6. 常用命令

```bash
flutter clean && flutter pub get
flutter logs
```

## API 服务

### 讯飞录音文件转写

https://console.xfyun.cn/services/lfasr

### 通义千问 ASR（DashScope）

- 默认模型：`qwen3-asr-flash`
- 默认 Base URL：`https://dashscope.aliyuncs.com/api/v1`（北京）；新加坡可用 `https://dashscope-intl.aliyuncs.com/api/v1`
- [API 参考](https://help.aliyun.com/zh/model-studio/qwen-asr-api-reference)
- [大文件临时上传](https://help.aliyun.com/zh/model-studio/get-temporary-file-url)
- [获取 API Key](https://help.aliyun.com/zh/model-studio/get-api-key)

### ChatGPT 兼容接口

示例代理：https://gptgod.online/
