# RequestLab · Phase 7.4

独立的 NativeBit HTTP GET 与 JSON POST 客户端。应用代码在 `app/`，macOS 使用系统 libcurl 和后台队列，Web 使用 Fetch。两端共享请求状态、响应列表和复制命令。公共 SDK 提供请求校验、JSON 格式化和两端的网络适配器。

## 运行交付包

以下命令均从解压后的交付包根目录运行。需要 Python 3，端口 36491 须空闲。

```sh
python3 RequestLab/tests/fixture.py --site Web
```

浏览器打开 [本地页面](http://127.0.0.1:36491/)，或在 Apple Silicon、macOS 27 及以上系统打开 `macOS/RequestLab.app`。本地开发构建未经发布者签名和公证。测试服务仅监听本机，按 Ctrl+C 退出。使用自己的接口时，macOS 版无需启动测试服务。

按 **Send** 或回车发送默认请求。预期出现 HTTP 200、耗时和中文正文。改用以下路径检查其他状态。

- `/slow` 延迟 4 秒，可点 **Cancel**，随后重新发送。
- `/missing` 返回 404 和正文。另有 `/empty` 返回 204。
- `/large` 超过 256 KiB，`/timeout` 超过 15 秒。两者均显示错误。

## 外观和键盘

在右上角打开 **Dark mode**（窄屏为 **Dark**）或 **Compact**。外观偏好保存在本机，与请求历史分开。清空历史、复用请求和切换外观不会重置这些偏好。首次运行采用浅色和常规间距。

窗口宽度达到 800 点时，请求和响应并排显示。窄窗口下响应移动到编辑器下方。用 Tab 进入请求方法或标签组，方向键切换，Home 和 End 跳到首尾，GET 自动跳过 JSON 标签。地址栏按回车发送。请求期间可切换外观或按 **Cancel**。

## 发送 POST

在默认地址选择 **POST**，将 **JSON** 正文改为 `{"message":"你好"}`。点击 **Format** 可以缩进正文。**Headers** 按行输入，例如 `X-Test: nativebit`。点 **Send**，预期收到 HTTP 201、回显的字段、Content-Type 和 X-Test。无效 JSON 和重复键不会发送，GET 会忽略保留的 JSON 草稿。取消只中断客户端等待，服务端可能已处理 POST。

**History** 保留最近 5 条收到响应的请求，按方法和去掉查询参数、片段的地址去重，显示状态码。点击条目只恢复方法和地址，同时清空现有请求头和正文草稿。路径会保存在本机，请勿把敏感信息放进路径。**Clear** 清空历史。macOS 使用 z23cc.RequestLab 偏好，Web 使用当前来源的 localStorage，浏览器禁用存储时仅保留会话记录。

请求正文和响应分别最多 256 KiB，超时 15 秒。请求头使用非空可打印 ASCII 值，不接受重复名称和由传输层管理的字段。响应按 UTF-8 文本解码，替换无效字符。两端均不自动跟随重定向，macOS 显示 3xx，Web 报错。Web 还受 CORS 等浏览器策略限制。

## 编辑与查找

- 请求头与 JSON 编辑框使用等宽字体。**Ln** 与 **Col** 从 1 开始，列按 Unicode 码点计数。JSON 依次区分键、字符串、数字和字面量，编辑未完成时也能着色。格式化或发送时才校验。可在 POST 正文输入 `{"x":1,"x":2}` 后点 **Format**，编辑器会聚焦到第二个键（第 1 行第 8 列），可以直接修改。点 **Send** 发现正文错误时也会切回 JSON 并显示出错位置。
- 响应行号对应原文行。换行符分行，窗口内折行不增加行号。**Find** 区分大小写，按字面内容筛选并高亮匹配的片段。跨折行只计一次，不跨原文换行。点输入框右侧的 × 返回完整视图，**Copy** 始终复制完整原文，浏览器可能要求剪贴板权限。
- Web 混合左右书写方向的行按单色绘制。系统缺字时会使用后备字体，宽字符的折行宽度为近似值。

## 从源码复建

需要 MoonBit（本次用 0.1.20261207）、Python 3、Node.js 24 和 C 编译器。macOS 构建还需要 Xcode。`RequestLab/nativebit.lock` 记录了随附 SDK 的清单摘要。`doctor` 只检查项目、SDK 文件与工具路径。严格复建遇到快照差异时，请换回随附的 ZIP 并解压至空目录。要试用另一份 SDK，可去掉 `--locked`，通过共享测试和目标验证后再显式运行 `python3 -B SDK/scripts/nativebit.py pin RequestLab` 更新记录。

```sh
unzip nativebit-sdk-0.1.0.zip -d SDK
python3 -B SDK/scripts/package_sdk.py --verify nativebit-sdk-0.1.0.zip
python3 -B SDK/scripts/nativebit.py doctor RequestLab --target web --locked
python3 -B SDK/scripts/nativebit.py check RequestLab --locked
python3 -B SDK/scripts/nativebit.py package RequestLab --target web --out-dir WebBuild --locked
# 以下命令需要 macOS
python3 -B SDK/scripts/nativebit.py doctor RequestLab --target macos --locked
python3 -B SDK/scripts/nativebit.py probe RequestLab --locked
python3 -B SDK/scripts/nativebit.py package RequestLab --target macos --out-dir MacBuild --locked
```

保持本地测试服务运行，在另一终端执行网络测试。后五行仅在 macOS 上运行，临时工作区应放在两个项目之外。

```sh
node RequestLab/tests/web.mjs WebBuild
mkdir Check && cd Check
echo 'members = []' > moon.work
moon work use ../RequestLab ../SDK
bash ../SDK/scripts/build_macos_host.sh --build-root "$PWD"
moon test --target native ../RequestLab/macos
```
