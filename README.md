# RequestLab · Phase 7.18

[NativeBit](https://github.com/z23cc/nativebit) 的独立 HTTP 客户端示例。可以在最多四个标签页中并发发送 GET 和 JSON POST 请求，分别取消请求，搜索响应，或用命令面板切换草稿。

本版固定到 NativeBit 7.18 的源码快照。RequestLab 的四个请求标签仍在同一窗口中。需要独立的 macOS 或 Windows 窗口时，可参考 SDK 的[双窗口示例](https://github.com/z23cc/nativebit/blob/f6fa9189e989b9e4e946c8ca2e60e6da09d66604/examples/peers_app/app.mbt)。macOS 使用系统 libcurl 和后台队列，Web 使用 Fetch。两端共享 `app/` 下的请求状态、响应列表和复制命令。Windows 用户可以运行 Web 版，原生 D3D11 测试见 [NativeBit 工作台验收](https://github.com/z23cc/nativebit/blob/main/docs/windows-acceptance.md#局部重绘对照)。

[从 GitHub 开始](#从-github-开始) · [运行交付包](#运行交付包) · [严格复建](#从源码复建) · [UI 回放](#ui-回放) · [验证传输](#本机网络测试) · [更换快照](#开发与升级)

## 从 GitHub 开始

RequestLab 支持 macOS 和 Web。仓库只包含源码、测试和 [SDK 锁文件](nativebit.lock)。请在一个空目录中使用 Git、MoonBit、Python 3、Node.js 和 C 编译器执行以下命令。若已克隆 RequestLab，从它的父目录开始，跳过第一行。

```sh
git clone https://github.com/z23cc/RequestLab.git
git clone https://github.com/z23cc/nativebit.git
git -C nativebit checkout --detach f6fa9189e989b9e4e946c8ca2e60e6da09d66604
python3 -B nativebit/scripts/package_sdk.py
cp nativebit/_build/dist/nativebit-sdk-0.1.0.zip .
```

接着在同一目录执行[从源码复建](#从源码复建)中的命令。Web 打包完成后，运行 `python3 RequestLab/tests/fixture.py --site WebBuild`，打开 [本地页面](http://127.0.0.1:36491/)，点 **Send** 查看回显。按 Ctrl+C 停止服务。

## 运行交付包

如果拿到的是含有 `RequestLab/`、`macOS/`、`Web/` 和 SDK ZIP 的交付包，从解压后的根目录启动本机测试服务。需要 Python 3，端口 36491 须空闲。若端口已有相同的测试服务，复用该服务即可测试接口。要查看本次打包的界面，请确认服务指向本次解压的 `Web` 目录。

```sh
python3 RequestLab/tests/fixture.py --site Web
```

浏览器打开 [本地页面](http://127.0.0.1:36491/)，或在 Apple Silicon、macOS 27 及以上系统打开 `macOS/RequestLab.app`。本地开发构建未经发布者签名和公证。测试服务仅监听本机，按 Ctrl+C 退出。使用自己的接口时，macOS 版无需启动测试服务。

按 **Send** 或回车发送默认请求。预期出现 HTTP 200、耗时和中文正文。改用以下路径检查其他状态。

- `/slow` 延迟 4 秒，可点 **Cancel**，随后重新发送。
- `/missing` 返回 404 和正文。另有 `/empty` 返回 204。
- `/large` 超过 256 KiB，`/timeout` 超过 15 秒。两者均显示错误。

## 请求标签与命令

窗口宽度达到 720 点时，标签同时显示 GET 或 POST 和请求名称。窄屏隐藏方法，低于 530 点时名称缩写为 R1、R2 等。标签和相应面板的无障碍名称始终包含请求方法，切换 GET 和 POST 后同步更新。

点 **+ New** 打开新草稿，最多四个标签。每个标签保留地址、请求头、正文、响应和搜索条件。历史和外观由窗口共享。草稿只在内存中保存，点 **Close** 会丢弃当前草稿，最后一个标签无法关闭。

每个标签可独立发送一个请求，窗口最多同时等待四个请求。切换标签后原请求可以继续，带省略号的标签表示正在等待。此时可以在其他标签编辑并发送。试着先发送 /slow，再新建标签发送 /status，后发的请求可先完成。回到原标签按 **Cancel** 或 Escape 可停止等待，关闭该标签也会停止等待。迟到的响应不会写入新标签。

点 **Jump to** 按请求名称、GET 或 POST、地址片段定位草稿。列表仅显示通过校验的地址，省略查询串和片段。按上下键选择，回车切换，或直接点击选项。Esc 和点击面板外部都会关闭搜索并清空查询，不切换草稿。搜索期间暂停底层命令，并从无障碍树中隐藏暂时不可用的编辑区、请求标签和外观开关。后台请求仍可完成。

点 **Commands** 搜索当前可执行操作，按方向键选择，回车运行，Escape 返回。面板打开时底层快捷键暂停。若请求在此期间完成，面板会更新，选中的命令消失后需要重新选择。

- F2 新建，Shift+F2 关闭，F6 切到下一份请求。焦点在标签上时可用左右方向键切换。
- Primary+Shift+P 打开命令面板，Primary+Enter 发送。
- Primary+Shift+F 在编辑区格式化 POST JSON。Primary+F 聚焦响应搜索，Primary+Shift+C 在响应区复制全文。

Primary 在 Mac 上为 Command，其他桌面浏览器为 Ctrl。部分键盘要按住 Fn 使用功能键。系统和浏览器可能保留快捷键，按钮和命令面板也可执行对应操作。

### 工作区订阅

[工作区](app/workspace.mbt)用 `ModuleSet::subscribed` 声明标签需要接收的消息。每份草稿订阅窗口状态和视口尺寸。外观和历史记录保存在共享的不可变快照里。发送请求或复制响应时，草稿分别认领 `http`、`clipboard` 通道上的编号。回执只交给当前唯一的接收者，两个通道使用相同编号时互不影响。关闭草稿会撤销其订阅。平台适配器仍按当前的在途集合取消网络请求。

### 局部更新

工作区为请求编辑区和响应区分别保留一份视图。改变 URL 时，可以复用这两个区域。切换标签或主题时，两者都按新状态构建。后台请求完成时，当前标签只有在显示历史记录等相关内容时才需要更新对应卡片。

下方的 UI 回放示例带有 `--updates`，可以从 `inspect.json` 的 `updates` 数组读取 `editor` 和 `response` 的构建次数、复用次数与最近一次决定。交付包的 `Evidence/updates.json` 记录两个浏览器分别启动、执行 `Evidence/edits.json` 和执行并发请求脚本后的统计。各次检查从新会话开始，计数对应视图调用次数。

### 布局复用

`--layout` 在同一份报告里给出布局调用次数（`passes`）、计算位置的节点数（`computed`）和复用位置的节点数（`reused`）。用 `tests/edits.json` 连续替换 URL 20 次，最后断言地址正确。这个脚本不会发送请求。交付包的 `Evidence/layout.json` 包含同一 SDK 开启复用与在临时副本禁用复用的对照结果。节点数按所有布局累计，不能直接推算整帧耗时。

### Web 局部重绘

加上 `--damage` 后，可以同时查看视图构建、布局和最终画布更新。交付包的 `Evidence/damage.json` 分别记录首次显示、连续编辑 URL、并发请求三个场景。每个场景从新会话开始。

在 1024 × 768 的测试视口连续替换 URL 20 次，两端各接受 42 帧，首次全屏提交，随后局部更新 41 次。Chromium 的 `paintedPixels` 为 936,778，WebKit 为 937,408。全部整帧提交时各为 33,030,144 像素。这里计算的是写入显示画布的面积，不能用它推算帧率或功耗。macOS 默认按整帧绘制。

### macOS 局部重绘

从交付包根目录运行 `NATIVEBIT_METAL_DAMAGE=1 macOS/RequestLab.app/Contents/MacOS/RequestLab`。退出窗口后可在终端查看 `NB_METAL_DAMAGE`。计数对应场景绘制区域，使用保留纹理时仍要整张复制到显示目标。去掉环境变量恢复默认路径。

`Evidence/metal-bench.json` 保存 NativeBit 7.14 工作台和 4K 网格基准的五轮原始数据。每个场景的第一个数组为默认路径，第二个数组为局部重绘。W5 测量 5K 输入，W2 测量长列表滚动。结果反映这台 Mac 的基准负载，不能直接推算 RequestLab 的帧率。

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

锁定的 SDK 来自 NativeBit 7.18 提交 [`f6fa918`](https://github.com/z23cc/nativebit/commit/f6fa9189e989b9e4e946c8ca2e60e6da09d66604)。`nativebit-sdk-0.1.0.zip` 的 SHA-256 为 `b36ae671727a4ab7046d8ce047000412a9e97b6160f0e5a33c5fd354866eba21`。可用 `shasum -a 256 nativebit-sdk-0.1.0.zip` 核对文件。

本次使用 MoonBit `0.1.20261207`、Python `3.14.7`、Node.js `24.22.2` 和 C 编译器。macOS 构建另需 Xcode。把上面生成或随包提供的 ZIP 解压到新目录，`WebBuild` 与 `MacBuild` 也须是新路径。`doctor` 只检查文件、入口与工具路径。`check` 在 Wasm、Wasm-GC、JS、Native 各运行 28 项共享测试。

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

## UI 回放

在交付包根目录按上文解压 SDK。首次安装需要 npm 和网络，运行回放无需启动本地测试服务。外置工具目录使 SDK 保持只读。

```sh
mkdir tools
cp SDK/bench/web/package*.json tools/
npm ci --prefix tools --ignore-scripts --no-audit --no-fund
tools/node_modules/.bin/playwright install chromium webkit
export NODE_PATH="$PWD/tools/node_modules"
cli=SDK/scripts/nativebit.py
python3 -B "$cli" actions RequestLab --locked
python3 -B "$cli" inspect RequestLab --locked --actions --updates --layout --damage --script RequestLab/tests/workspace.json --out inspect.json
python3 -B "$cli" inspect RequestLab --locked --updates --layout --damage --script RequestLab/tests/edits.json --out edits-report.json
python3 -B "$cli" replay RequestLab --locked --script RequestLab/tests/workspace.json --out-dir tabs
python3 -B "$cli" replay RequestLab --locked --script RequestLab/tests/jump.json --out-dir jump
python3 -B "$cli" replay RequestLab --locked --script RequestLab/tests/concurrent.json --out-dir concurrent
# macOS 上使用 Meta 组合键
python3 -B "$cli" replay RequestLab --locked --script RequestLab/tests/keyboard-macos.json --out-dir keys
python3 -B "$cli" replay RequestLab --locked --script RequestLab/tests/ui.json --out-dir run
python3 -B "$cli" replay RequestLab --locked --script RequestLab/tests/ui.json --browser webkit
# 以下两步分别用于审阅后录制和后续对比
python3 -B "$cli" test-ui RequestLab --locked --record
python3 -B "$cli" test-ui RequestLab --locked
# macOS 离屏首帧
python3 -B "$cli" snapshot RequestLab --locked --target macos --out native.png
```

[20 步脚本](tests/ui.json)用含 emoji 的长正文触发 JSON 诊断，检查 Send 和 Format 后编辑器是否聚焦在 UTF-16 偏移 7。随后用键盘修正正文，验证格式、深色主题、POST 状态与中文响应。浏览器内的固定响应不测真实耗时。三张画布快照及语义树分别命名为 error、corrected、response。请分别审阅每种浏览器和环境的基线，拒绝重复写入。失败时查看输出目录的 report.json、当前画面和差异图。交付包的 Evidence 提供本次生成的示例，不能代替本机审阅。

[工作区脚本](tests/workspace.json)在 24 步内创建、切换和关闭两个标签，调用 `body.format` 和 `request.send`，检查 GET、POST 两份响应互相独立。[Mac 键盘脚本](tests/keyboard-macos.json)在 33 步内检验命令搜索、格式化、发送、查找、焦点恢复和输入框聚焦时关闭标签。[跳转脚本](tests/jump.json)在 34 步内验证筛选、焦点、空结果、键盘与指针选择、重复选择当前请求、取消和保留原始地址。`Evidence/actions.json` 为初始动作目录。[并发脚本](tests/concurrent.json)用 35 步检查同时等待、后发先到、单独取消和迟到结果。两种浏览器的五个场景各有单独的报告、截图和语义树。

## 本机网络测试

保持本地测试服务运行，在另一终端从交付包根目录执行以下命令。若仅有源码，先运行 `python3 RequestLab/tests/fixture.py` 提供接口。Node.js 直接加载 `WebBuild/js/http_client.mjs`，覆盖请求、错误状态、空响应、超限、取消、超时和释放。界面交互需另在浏览器中验证。

```sh
node RequestLab/tests/web.mjs WebBuild
```

macOS 另有 5 项传输测试。在项目和 SDK 之外使用新建的工作区，运行结束后返回交付包根目录。

```sh
mkdir Check && cd Check
echo 'members = []' > moon.work
moon work use ../RequestLab ../SDK
bash ../SDK/scripts/build_macos_host.sh --build-root "$PWD"
moon test --target native --deny-warn ../RequestLab/macos
cd ..
```

## 自定义控件

[工作区视图](app/work_view.mbt) 用 `@headless.button` 和 `@headless.tab_parts` 管理交互。工具栏按钮使用 Small 尺寸。活动页签使用 Outline，其他页签使用 Ghost 并保留相同的边框空间。切换选中项不会改变同组标签的排布。标签内的方法和名称是装饰文本，由控件统一提供无障碍名称。修改外观时保留原有键和消息映射。解压 SDK 后可阅读 `SDK/docs/headless.md`。

## 开发与升级

从交付包根目录运行 `python3 -B SDK/scripts/nativebit.py dev RequestLab --target web --locked`，打开终端打印的地址。保存后重新构建，地址可能改变。用 Ctrl+C 停止。macOS 原生开发省略 `--target web`。

同为 `0.1.0` 的源码包可能包含不同接口或文档。锁文件记录 SDK 清单摘要，和 ZIP 文件本身的摘要用途不同。复现原版时，遇到快照不匹配请先恢复项目对应的 SDK 和锁文件。不要用重新固定来掩盖差异。

试用新版时，保留旧目录，将新版解压至 `NextSDK`。先执行 `python3 -B SDK/scripts/nativebit.py doctor RequestLab --sdk NextSDK` 比较快照。随后使用 `NextSDK/scripts/nativebit.py` 运行普通 `check`、目标构建和网络测试。确认通过后，才执行 `python3 -B NextSDK/scripts/nativebit.py pin RequestLab` 并提交锁文件。重新用 `--locked` 复建，保留新版 ZIP 和工具链版本。
