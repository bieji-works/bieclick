# bieclick

Lightweight macOS menu-bar & PopClip dictionary, translator, and AI explainer with offline Qwen3 & OpenAI-compatible APIs.

一款轻量、简洁的 macOS 菜单栏 / PopClip 划词查词、翻译与解释工具（支持 Apple Silicon，macOS 14+）。

## 核心特性

- **极简划词入口**：集成 PopClip 扩展（保留「解释」与「翻译」两个常用动作），也支持独立悬浮工具栏、系统服务菜单与全局快捷键 `⌃⌥B`。
- **智能中英查词与互译**：
  - 英文单词与常见短语优先查询内置 **ECDICT** 本地词库（77 万+词条），可选开启 Free Dictionary API 补充英英释义、例句与在线发音。
  - 句子与段落自动中英互译（支持设置主语言与互译语言）。
- **离线本地模型 + 主流在线 API**：
  - 内置 `llama.cpp` 本地推理支持，可在设置中一键下载并 SHA-256 校验 **Qwen3 (0.6B / 1.7B / 4B / 8B)** GGUF 量化模型，支持 Hugging Face 与 `hf-mirror.com` 国内镜像，完全离线免费使用。
  - 支持 DeepSeek、通义千问、智谱 GLM、Kimi、豆包、硅基流动、OpenAI、Gemini、Claude、Grok、OpenRouter、Ollama 及自定义兼容接口，API Key 安全存储在 macOS 登录钥匙串中。
- **简洁结果小窗**：
  - 窗口随内容高度自动展开与收缩。
  - 右上角提供 **朗读、复制、置顶** 三个快捷按钮：朗读同时支持词典词条与模型译文（如中译英后直接听英文发音），复制支持一键复制并显示成功反馈，置顶可固定窗口连续查词。
- **生词本与 Anki 导出**：支持收藏单词、原句上下文与释义，内置间隔重复复习，并可导出为 Anki 制表符分隔文本。

## 安装与使用

### 直接下载（推荐）

前往 [GitHub Releases](https://github.com/bieji-works/bieclick/releases) 下载最新的 `bieclick-*-arm64.zip`，解压后将 `bieclick.app` 拖入 `/Applications` 文件夹即可使用。

> 提示：应用使用本机临时签名（ad-hoc），首次打开如遇 macOS 安全提示，可在「系统设置 -> 隐私与安全性」中允许打开。

### 从源码构建

环境要求：macOS 14+（Apple Silicon）、Xcode Command Line Tools (`swiftc`)、`python3`、`curl`。

```bash
git clone https://github.com/bieji-works/bieclick.git
cd bieclick
zsh build.sh
```

`build.sh` 会自动完成以下工作：
1. 调用 `Icon.swift` 与 `iconutil` 生成应用图标 `bieclick.icns`。
2. 如缺少 `English.sqlite`，自动下载 `ecdict.csv` 并通过 `prepare.py` 构建本地 SQLite 词库。
3. 如缺少 `Local/llama-b13418`，自动下载 `llama.cpp` `b13418` macOS arm64 预编译运行时。
4. 编译 Swift 源码并打包签名至 `build/bieclick.app`，同时生成 `bieclick.popcliptxt`。

更多功能说明见 [使用说明.md](使用说明.md)。

## 开源致谢与许可

- 本项目源代码基于 [MIT License](LICENSE) 开源。
- 内置英汉词库数据来自 [ECDICT](https://github.com/skywind3000/ECDICT)（MIT License，见 [ECDICT-LICENSE.txt](ECDICT-LICENSE.txt)）。
- 本地模型推理运行时来自 [llama.cpp](https://github.com/ggml-org/llama.cpp)（MIT License）。
- 本地量化权重来自 [Unsloth Qwen3 GGUF](https://huggingface.co/unsloth/Qwen3-1.7B-GGUF)。
- 可选在线英英释义与音频来自 [Free Dictionary API](https://dictionaryapi.dev/)。
