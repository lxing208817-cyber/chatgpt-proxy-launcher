# ChatGPT 本地代理启动器

在 Windows 10/11 上，用自己的本地 HTTP 或 Mixed 代理启动 ChatGPT。适合已安装代理客户端、想给 ChatGPT 指定连接线路的用户。线路拥堵、节点位置和服务端负载都会影响响应时间。可用内置对比测试查看当前线路的表现。

## 从下载到启动

1. 在本仓库点 **Code → Download ZIP**。右键下载的 ZIP，打开「属性」。如果 Windows 显示「解除锁定」，请在确认来源后勾选，再解压整个压缩包。
2. 打开自己的代理客户端，连接节点，在客户端设置中找到 **HTTP 或 Mixed 端口**。
3. 保存工作并从托盘退出已运行的 ChatGPT。双击解压目录里的 **Start.cmd**。启动器会读取已启用的 Windows 手动代理。如果没有可用配置，会提示输入地址，例如 `127.0.0.1:7890`。请使用你自己的端口。
4. 启动器优先打开能识别的 ChatGPT 桌面版。找不到桌面版时，会通过 Edge 或 Chrome 打开独立的 ChatGPT 网页窗口。网页模式首次使用需要登录。

支持 `127.0.0.1`、`localhost`、`[::1]` 的无认证 HTTP 代理。使用 PAC、远程代理或纯 SOCKS 端口的用户，可以在客户端开启本地 HTTP/Mixed 监听并显式传入地址。需要 Windows PowerShell 5.1。无需管理员权限。

## 固定端口或创建快捷方式

右键 **Start.cmd**，选择「发送到 → 桌面快捷方式」。在快捷方式属性的「目标」末尾加上空格和参数。以下示例也可在解压目录的 PowerShell 中运行，路径和端口按实际值替换。

```powershell
.\Start.cmd -ProxyUrl http://127.0.0.1:7890
.\Start.cmd -ProxyUrl http://127.0.0.1:7890 -ProxyClient "C:\Apps\Proxy Client\client.exe"
.\Start.cmd -ProxyUrl http://127.0.0.1:7890 -ChatGPTExe "C:\Apps\ChatGPT\ChatGPT.exe"
.\Start.cmd -ProxyUrl http://127.0.0.1:7890 -Web
```

指定 `-ProxyClient` 后，如果本地端口尚未就绪，会尝试打开该客户端并等待最多 45 秒。请自行选择可用节点。网页模式使用单独的浏览器数据目录。更换代理地址或浏览器后可能需要再次登录。

## 比较连接时间

在解压目录打开 PowerShell，运行下列命令。需要系统可用的 `curl.exe`。

```powershell
.\Start.cmd -ProxyUrl http://127.0.0.1:7890 -Measure
```

该命令分别通过直连和指定代理对 ChatGPT 首页发起一次 HTTPS HEAD 请求，每次最多等待 15 秒。输出包含 HTTP 状态、首字节时间（TTFB）和总耗时。可换节点后重复几次，在相同成功状态下比较。HTTP 000 表示没有收到 HTTP 响应，403 等状态可能是站点访问检查。首页耗时无法预测登录是否成功、模型排队时间或生成速度。

## 常见问题

- **端口无法连接**：检查客户端是否运行，再核对 HTTP/Mixed 端口。启动器检测的是本地监听状态，远端连通性可用 `-Measure` 单独检查。
- **桌面版仍无法连接**：确认已完全退出旧进程。不同桌面版本和网络组件对代理参数的支持有差异，可用 `-Web` 单独启动浏览器测试。
- **提示脚本被阻止**：确认下载来源，按上面的步骤解除 ZIP 锁定后重新解压。受组织管理的设备请遵循本机执行策略。
- **清理**：关闭工具启动的窗口，删除解压目录和自己创建的快捷方式。若要一并清除独立网页登录数据，可在关闭相应浏览器窗口后删除 `%LOCALAPPDATA%\ChatGPTProxyLauncher`。

## 实现与许可

启动器向新进程传入 HTTP_PROXY、HTTPS_PROXY、NO_PROXY 和 Chromium 的 --proxy-server 参数。它只设置启动进程及其子进程的环境。代理客户端自己的系统代理和分流配置由用户管理。

进程级代理启动的思路参考 [Antigravity-China-Access](https://github.com/Molly1116/Antigravity-China-Access)。本项目为独立的 Windows 启动工具，采用 [MIT 许可证](LICENSE)。
