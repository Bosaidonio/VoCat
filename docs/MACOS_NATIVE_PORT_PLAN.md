# VoCat 原生 macOS 移植实施计划

## 1. 文档状态

- 工作分支：`codex/macos-native-port`
- 基线提交：`5daf5dabf7d4a9cc3bc203bf2b65f272b2cf8813`
- 基线版本：`v0.1.12`
- 首要硬件：Apple Silicon Mac + Quectel EC25 + BeeSIM/eUICC
- 首要交付形式：原生 macOS ARM64 命令行服务 + 现有 Web 管理界面
- 最终目标：在不依赖 Linux 虚拟机、Docker Desktop 或 Linux XFRM 的情况下完成 eSIM 管理、ePDG/IKEv2、IMS 注册、短信和通话

本文档是后续实施的唯一主计划。实现过程中如果架构、范围或验收标准发生变化，必须先更新本文档，再修改代码。

## 2. 已确认的基线事实

当前源码已经能够在 macOS ARM64 上完成以下操作：

- `GOOS=darwin GOARCH=arm64 CGO_ENABLED=0 go test ./... -run '^$'`
- `GOOS=darwin GOARCH=arm64 CGO_ENABLED=0 go build ./cmd/vocat`
- 生成可执行的 Mach-O ARM64 二进制
- `vocat version` 可以正常运行

因此移植工作不是重写整个项目。Web、数据库、认证、eSIM LPA、AT 会话、IKEv2、EAP-AKA、SIP/IMS 状态机和大部分 ESP 密码学实现已经是可移植 Go 代码。

当前非 Linux 构建的主要限制如下：

1. `internal/modem/default_discovery_stub.go` 不发现任何 modem。
2. `internal/pcsc/backend_stub.go` 禁用 PC/SC。
3. `internal/device/data_other.go` 禁用 QMI 蜂窝数据控制。
4. `internal/vowifi/ike/installer_other.go` 拒绝安装 IKE CHILD_SA。
5. `internal/vowifi/ims/security_other.go` 拒绝安装 IMS `ipsec-3gpp` SA。
6. 生命周期管理、安装、更新和日志路径仍以 systemd/OpenWrt 为中心。

## 3. 目标与非目标

### 3.1 最终目标

- 在 Apple Silicon macOS 上原生发现 EC25 的 USB 串口。
- 通过 AT 控制口读取 SIM、执行 AKA 和管理 BeeSIM/eUICC。
- 保留 BeeSIM 的 LPAd terminal capability 初始化行为及其回归测试。
- 支持直连网络和 Clash/Mihomo SOCKS5 UDP 代理。
- 在用户态完成 ePDG IKEv2、NAT-T、CHILD_SA ESP 数据传输。
- 在用户态完成 IMS `ipsec-3gpp` transport-mode ESP。
- 完成 IMS 注册、短信、自动任务和现有通话能力。
- 提供 macOS ARM64 构建、安装、卸载、升级和日志诊断方式。
- 不降低 Linux/OpenWrt 的现有能力或安全边界。

### 3.2 第一阶段非目标

- 不在第一阶段实现 QMI/MBIM 蜂窝上网。
- 不要求把 EC25 注册成 macOS 系统蜂窝网卡。
- 不接管 Mac 的全局网络流量。
- 不在第一阶段制作 App Store 应用。
- 不在第一阶段支持 Intel Mac；架构抽象完成后再增加 Darwin AMD64 构建。
- 不使用未验证的私有 macOS 内核接口模拟 Linux XFRM。
- 不修改或绕过项目现有许可、授权、完整性或反滥用控制。

## 4. 核心架构决策

### 4.1 保留现有跨平台业务核心

以下模块原则上只增加接口，不复制平台版本：

- AT、USIM/ISIM、AKA
- BeeSIM/eUICC、ISD-R、ES10、ES9+
- IKEv2、EAP-AKA、3GPP payload
- SIP/IMS 注册、短信、通话状态机
- Web API、数据库、认证、任务系统
- Clash/SOCKS5 UDP relay

平台相关代码必须放在明确的 Darwin/Linux 后端中，不允许在业务层散布大量 `runtime.GOOS` 分支。

### 4.2 macOS 完整 VoWiFi 默认采用进程内用户态网络栈

VoCat 只需要承载自己的 DNS、SIP、RTP 和相关 IMS 流量，不需要把其他 Mac 应用的流量导入 ePDG。因此默认方案是：

```text
IMS/SIP/RTP
    ↓ 可注入的 Dial/Listen/Packet API
进程内 TCP/IP 网络栈
    ↓ 明文内层 IP 包
IMS ipsec-3gpp transport ESP
    ↓
IKE CHILD_SA tunnel ESP
    ↓
UDP/4500 或 SOCKS5 UDP relay
    ↓
ePDG
```

这样做的收益：

- 不依赖 Linux XFRM、`ip`、`/dev/net/tun`。
- 不必默认接管 Mac 全局网络。
- 核心实现可继续复用于 Windows 和其他非 Linux 平台。
- Clash/SOCKS5 模式可以继续复用现有 NAT-T relay。
- 单元测试可以完全在进程内完成，不要求修改宿主机路由。

候选网络栈依赖必须先做隔离式技术验证。优先评估成熟、可嵌入的 Go TCP/IP 栈；在引入依赖前检查：

- 许可证兼容性和 NOTICE 要求
- 依赖体积与维护活跃度
- TCP、UDP、IPv4、IPv6、MTU 和 checksum 行为
- 自定义链路 endpoint 和包注入能力
- macOS ARM64 构建稳定性
- 是否会显著扩大供应链攻击面

候选依赖只能存在于单独包内，业务层不得直接引用第三方网络栈类型。

### 4.3 Network Extension 是可选的后续适配器

如果未来需要系统级路由、原生 VPN 状态或 App Bundle，可以增加 `NEPacketTunnelProvider` 适配器。该适配器不是首个完整 VoWiFi 版本的前置条件。

任何 Network Extension 实现都必须：

- 使用公开 Apple API。
- 使用独立 Xcode target 和 entitlement。
- 与 Go 核心通过受限 IPC 或稳定 C ABI 交互。
- 不把管理员权限或系统扩展要求引入纯命令行版本。

### 4.4 Linux 后端保持默认行为

- Linux 直连模式继续优先使用 XFRM。
- Linux NAT-T/SOCKS5 模式继续保留现有用户态 ESP + TUN 后端。
- macOS 新后端不得改变 Linux 路由表、SA 选择或默认配置。
- 公共逻辑抽取必须先有 Linux 回归测试。

## 5. 建议的包和接口边界

具体文件名允许在实现时微调，但职责不可混淆。

### 5.1 平台能力

新增统一能力描述，例如：

```go
type Capabilities struct {
    ModemDiscovery       bool
    AT                   bool
    PCSC                 bool
    QMIData              bool
    KernelXFRM           bool
    UserspaceChildSA     bool
    UserspaceIMSIPSec    bool
    ServiceManagement    bool
    SelfUpdate           bool
}
```

用途：

- 后端启动时明确报告支持状态。
- Web UI 隐藏或禁用不可用操作并显示原因。
- 避免请求执行后才返回模糊的“only supported on Linux”。
- 测试可以断言 Linux 和 Darwin 的能力矩阵。

建议位置：`internal/platform` 或现有配置层中的小型独立包。

### 5.2 Modem 发现

新增：

- `internal/modem/default_discovery_darwin.go`
- `internal/modem/discovery_darwin.go`
- 对应 Darwin 单元测试

要求：

- 枚举 `/dev/cu.*`，避免默认使用 `/dev/tty.*` 的阻塞打开语义。
- 读取 USB VID、PID、序列号、产品名和接口信息。
- 优先使用现有 serial 库可提供的跨平台枚举元数据。
- 元数据不足时使用受控的 IOKit 适配器，不解析不稳定的界面文本。
- 生成跨重启稳定的设备 ID；禁止仅使用瞬时 `/dev/cu.*` 名称作为数据库主键。
- 识别 Quectel VID `2c7c`，同时允许手动指定其他兼容 AT 设备。
- 同一 EC25 暴露多个串口时，通过 USB 接口号、历史映射和只读 AT 探测选择控制口。
- 热插拔第一版采用现有轮询发现；后续再考虑 IOKit 事件通知。
- 支持手动 AT 端口作为自动发现失败时的恢复路径。

### 5.3 PC/SC

Darwin PC/SC 放在 AT/eSIM MVP 之后实施。

新增 `internal/pcsc/backend_darwin.go`，优先使用系统 PC/SC/SmartCard 服务。实现前先决定：

- CGO 链接系统 PCSC framework；或
- 一个极小的签名 helper/XPC 服务；或
- 经安全审查的纯 Go 动态调用层。

验收必须覆盖：读卡器枚举、ATR、共享连接、事务、APDU、reset-on-close、PIN 错误和 BeeSIM terminal capability。

### 5.4 可注入网络 API

现有 IMS 代码中直接使用 `net.Dialer`、`net.ListenTCP`、`net.ListenUDP` 的位置需要收口到项目接口，例如：

```go
type Network interface {
    DialContext(ctx context.Context, network, address string) (net.Conn, error)
    Listen(ctx context.Context, network, address string) (net.Listener, error)
    ListenPacket(ctx context.Context, network, address string) (net.PacketConn, error)
    LocalAddresses() []net.IP
    Close() error
}
```

要求：

- Linux 默认实现继续使用宿主机 `net` 包。
- Darwin VoWiFi 实现使用进程内网络栈。
- 所有连接都必须遵守 context 取消和会话关闭。
- 监听端口和远端地址必须继续执行现有来源校验。
- 不允许全局替换 `net.DefaultResolver` 或改变宿主机 DNS。

### 5.5 用户态 CHILD_SA

现有 `internal/vowifi/ike/esp.go` 的密码学和 anti-replay 逻辑继续作为唯一实现。

重构目标：

- 把 Linux TUN 文件描述符读写与通用 ESP tunnel 分离。
- 定义明文 IP packet endpoint。
- Linux TUN 是一个 endpoint。
- 进程内网络栈是另一个 endpoint。
- NAT-T/SOCKS5 relay 继续实现外层 ESP 传输。

验收必须覆盖：

- AES-CBC、HMAC-SHA1/SHA256
- sequence number 和 anti-replay window
- padding、next-header、IPv4/IPv6
- traffic selector 过滤
- MTU、分片策略和超长包失败方式
- 无效 ICV、重放包和乱序包不会终止整个服务
- session 取消后 goroutine、socket 和密钥全部释放

### 5.6 用户态 IMS `ipsec-3gpp`

新增平台无关的 transport-mode ESP 实现，不能简单跳过 Security-Server。

必须实现并测试：

- 四条 SA 的 SPI、端口和方向映射
- outbound/inbound selector
- `hmac-md5-96`、`hmac-sha-1-96`
- `null`、`des-ede3-cbc`、`aes-cbc`
- transport-mode ESP header、padding、ICV、sequence 和 anti-replay
- TCP 与 UDP 的 protected client/server port
- Security-Client、Security-Server、Security-Verify 一致性
- 重新注册、断线、profile 切换时密钥和 SA 的清理

该实现应作为 `IPSecSAInstaller` 的用户态后端。Linux 默认仍使用 XFRM，测试可选择用户态后端验证协议一致性。

### 5.7 macOS 生命周期与路径

第一版使用用户级 launchd 服务，不要求 root：

- 数据库：`~/Library/Application Support/VoCat/vocat.db`
- 配置：`~/Library/Application Support/VoCat/`
- 日志：`~/Library/Logs/VoCat/`
- 缓存和临时文件：使用 macOS 标准用户目录
- Web 默认只监听 `127.0.0.1:7575`

新增 Darwin 生命周期实现：

- 安装/卸载用户级 LaunchAgent
- 启动、停止、重启和状态查询
- 防止同一用户重复实例
- 优雅退出和数据库关闭
- 不调用 systemctl、OpenWrt init 或 Linux updater

正式 App Bundle 阶段再评估 `SMAppService`、LaunchDaemon、签名和管理员审批。

## 6. 分阶段实施

## 阶段 0：可移植性护栏

目标：建立后续移植不会破坏 Linux 的基础。

任务：

1. 增加 Darwin 编译 CI。
2. 增加平台能力模型和 API。
3. 在 Web UI 展示运行平台和能力状态。
4. 把硬编码 Linux 错误统一为结构化 capability error。
5. 为平台默认后端增加构造测试。
6. 确认 Linux 全量测试、vet 和发布矩阵仍通过。

验收：

- Linux 和 Darwin 都能完成全量编译。
- Darwin 启动后不会伪装支持 QMI、XFRM 或 PC/SC。
- Linux 行为和页面无退化。

建议 PR：`macOS portability foundation and capability reporting`

## 阶段 1：原生 macOS 服务壳

目标：让用户在 Mac 上启动完整 Web 后台，不依赖虚拟机。

任务：

1. 增加 Darwin 路径解析。
2. 增加用户级单实例锁。
3. 增加 LaunchAgent 安装、卸载和重启命令。
4. 调整 updater：未签名 CLI 版本使用安全的整包替换策略；App Bundle 模式禁止原地覆盖内部二进制。
5. 增加 Darwin ARM64 构建产物，但暂不标记为完整 VoWiFi 支持。
6. 文档明确功能状态和恢复方式。

验收：

- 首次启动创建正确目录和数据库。
- 重启 Mac 或重新登录后服务按配置启动。
- Web 登录、配置、日志和数据库持久化正常。
- 默认不向局域网开放端口。

建议 PR：`run VoCat web service natively on macOS`

## 阶段 2：EC25 AT 与 BeeSIM/eSIM MVP

目标：在 macOS 上完成最有价值且风险较低的硬件功能。

任务：

1. 实现 Darwin modem discovery。
2. 支持手动 AT 端口配置和自动恢复。
3. 支持 EC25 多串口角色识别。
4. 验证 SIM snapshot、IMSI、ICCID、IMEI、USIM/ISIM。
5. 验证 `AT+CCHO`、`AT+CGLA`、`AT+CSIM` 路径。
6. 验证 BeeSIM terminal capability 和 ISD-R 选择。
7. 验证 profile 列表、下载、启用、停用和删除。
8. 非 Linux 上明确禁用 QMI 数据按钮，不阻塞 AT/eSIM 功能。
9. 增加硬件断开、重连和端口变化恢复测试。

验收：

- EC25 插入后在一个发现周期内显示。
- 重启应用和重新插拔后仍映射到同一设备记录。
- BeeSIM profile 能被识别并执行受支持的管理操作。
- 失败时不会遗留逻辑通道、锁死 UIM 或泄露 activation code。
- Linux BeeSIM 回归继续通过。

建议 PR：`support EC25 AT and BeeSIM management on macOS`

## 阶段 3：Darwin PC/SC

目标：支持 USB 智能卡读卡器和不经过 EC25 的 eUICC。

任务：

1. 完成 PC/SC backend 技术选型。
2. 实现读卡器发现和稳定 ID。
3. 实现 APDU 和事务生命周期。
4. 复用现有 BeeSIM/eSIM LPA。
5. 增加 framework/helper 的签名和打包测试。

验收：

- 至少一个受支持读卡器可以完成 BeeSIM profile 枚举。
- AT 和 PC/SC 两种 transport 的功能和错误语义一致。

建议 PR：`add native macOS PCSC backend`

## 阶段 4：跨平台用户态 CHILD_SA

目标：在 macOS 上完成 ePDG 隧道并提供可用的内层 IP 网络。

任务：

1. 抽取通用 packet endpoint。
2. 引入经过审查的进程内 TCP/IP 栈适配器。
3. 将现有 ESP tunnel 接入该 endpoint。
4. 实现内层 IPv4/IPv6 地址、P-CSCF 路由和 MTU。
5. 实现 UDP/4500 直连和 SOCKS5 UDP relay。
6. 将连接生命周期绑定到现有 IKE session。
7. 增加可重复的 fake ePDG/packet fixture 测试。

验收：

- macOS 能达到 `Tunnel Ready`。
- 直连和 Clash SOCKS5 UDP 两种模式均能交换内层数据包。
- 不修改 Mac 全局默认路由或 DNS。
- 断线和切换代理后没有残留 goroutine、端口或密钥。
- Linux XFRM 和 Linux userspace TUN 回归通过。

建议拆分为两个 PR：

1. `extract platform-neutral ESP packet endpoint`
2. `add in-process network stack for non-Linux CHILD_SA`

## 阶段 5：用户态 IMS `ipsec-3gpp`

目标：在 macOS 上完成受保护 IMS 注册。

任务：

1. 抽取 IMS socket provider。
2. 实现用户态 transport ESP SA set。
3. 将 SIP TCP/UDP 连接绑定到进程内网络栈。
4. 覆盖算法组合、SPI、端口、selector 和 replay。
5. 与现有 Security-Client/Server/Verify 状态机集成。
6. 验证重新注册、401 challenge、连接切换和关闭。

验收：

- 安全模式为 `required` 时成功达到 `IMS Ready`。
- 不通过关闭 `ipsec-3gpp` 或降级安全策略来获得成功。
- 明文 SIP 不会错误发送到要求 IPsec 的 P-CSCF。
- 密钥不会写入普通日志、数据库或错误响应。

建议 PR：`implement cross-platform userspace IMS ipsec-3gpp`

## 阶段 6：短信、自动任务与通话回归

目标：补齐 macOS 上完整用户功能。

任务：

1. 验证 protected TCP/UDP 入站和出站短信。
2. 验证自动任务选择 eSIM profile。
3. 验证注册保活和重连。
4. 验证 SIP 呼叫建立、取消、挂断和 DTMF。
5. 确认音频路径：浏览器 WebRTC/现有实现不得依赖 Linux 音频设备。
6. 覆盖睡眠、唤醒、网络切换、代理切换和 USB 热插拔。

验收：

- SMS 和自动任务达到与 Linux 相同的可观察结果。
- 实机呼叫成功且能正常释放所有会话资源。
- Mac 睡眠唤醒后能够自动恢复，而不是保持假 `Ready`。

建议 PR：`complete macOS IMS feature parity`

## 阶段 7：签名、安装和发布

目标：提供可维护的正式 macOS 发行物。

任务：

1. 决定 CLI tarball 与 App Bundle 的正式发布组合。
2. 增加 Darwin ARM64 Release 资产和 SHA256SUMS。
3. 增加代码签名、公证和 stapling 流程。
4. 如采用 Network/System Extension，增加 entitlement 和 Developer ID profile。
5. 增加安装、升级、回滚、卸载和数据保留策略。
6. 增加第三方依赖 NOTICE/SBOM。
7. 更新多语言 README 和故障排查文档。

验收：

- 在干净 Mac 上可以安装、首次批准、启动和卸载。
- Gatekeeper 不报警，签名和公证可验证。
- 更新失败可以恢复上一版本。
- Release 资产与标签提交完全对应。
- 未完成硬件回归前不创建正式 Release 标签。

## 7. 测试策略

### 7.1 每个 PR 的固定检查

```bash
cd web
npm ci --no-audit --no-fund
npm run build
cd ..
go test ./... -count=1
go vet ./...
git diff --check
```

另外执行：

- Linux 发布矩阵交叉编译。
- Darwin ARM64 编译和无硬件单元测试。
- 变更 shell 脚本时执行 `bash -n`。
- 新增 Swift/Objective-C 时执行对应 Xcode build/test。

### 7.2 协议测试

- 使用合成密钥和脱敏 packet fixtures。
- 不提交真实 IMSI、ICCID、Ki、OPc、activation code、SIP 凭据或运营商私有证书。
- 测试 ESP 算法、padding、ICV、replay、selector 和 sequence rollover。
- fake ePDG、fake P-CSCF 和 fake pcscd 必须只在测试进程内监听。

### 7.3 macOS 实机矩阵

至少覆盖：

- Apple Silicon Mac
- 当前受支持 macOS 主版本和前一主版本
- EC25 AT transport
- BeeSIM/eUICC
- 直连网络
- Clash/Mihomo SOCKS5 UDP
- USB 断开/重连
- 睡眠/唤醒
- IMS 注册、短信和呼叫

### 7.4 Linux 回归矩阵

- Ubuntu ARM64 EC25
- Linux XFRM 直连
- Linux userspace TUN + SOCKS5
- BeeSIM AT transport
- PC/SC transport
- 自动任务和现有 Web API

## 8. 安全审查清单

每个涉及 modem、eUICC、网络栈、更新和系统权限的 PR 必须回答：

- 是否新增持久凭据或密钥存储？
- 是否会把 SIM/eSIM 标识发送到新的进程或服务？
- 是否引入远程下载、动态库、helper 或高权限进程？
- 是否扩大 Web 监听范围或降低认证要求？
- 是否会把 IKE/IMS 密钥写入日志、panic、core dump 或数据库？
- 是否正确清零或及时释放会话密钥？
- 是否允许不受信任网络包导致无限分配、panic 或 goroutine 泄漏？
- 是否存在 downgrade、明文 SIP 或绕过 `ipsec-3gpp` 的路径？
- 是否新增第三方依赖并完成许可证和供应链审查？

## 9. 数据迁移与兼容性

- 数据库 schema 应继续跨 Linux/macOS 兼容。
- 设备稳定 ID 不得直接依赖平台设备路径。
- 从 Linux VM 导出的配置导入 macOS 时，必须重新解析硬件路径和网络能力。
- 不自动复制系统密码、GitHub token、Clash 凭据或浏览器 session。
- 不允许 Darwin 默认值覆盖现有 Linux 用户配置。

## 10. CI 与发布工作流调整

建议新增独立 `macos.yml`，不要在初期扩大正式 Release matrix：

1. `macos-14` 或当前 GitHub 支持的 Apple Silicon/交叉构建 runner。
2. Node 构建嵌入 Web UI。
3. Go Darwin ARM64 编译。
4. Darwin 单元测试。
5. 上传非正式 CI artifact。

在阶段 2 实机通过后，Release workflow 才加入：

- `vocat-darwin-arm64`

在完整 VoWiFi 实机通过前，Release Notes 必须明确其功能级别，不能把 eSIM 管理版标记为完整 macOS VoWiFi 版。

## 11. PR 与提交规范

- 每个阶段使用独立 `codex/macos-*` 子分支和 PR。
- 不在一个 PR 中同时加入第三方网络栈、Darwin discovery 和 IMS IPsec。
- 每个行为变化同步更新 `MODIFICATIONS.md`。
- 每个新平台功能必须有 capability、测试和用户可见错误说明。
- 不重写已发布历史，不 force-push `master`。
- 上游同步仍使用仓库规定的 `$sync-fork-upstream` 流程。
- macOS 移植期间如上游触碰相同模块，先模拟合并并运行双平台测试。

推荐 PR 顺序：

1. portability foundation
2. native service shell
3. EC25 AT/BeeSIM
4. PC/SC
5. generic ESP packet endpoint
6. in-process network stack
7. userspace IMS IPsec
8. IMS feature parity
9. signed packaging and release

## 12. 风险与应对

### 风险：EC25 在 macOS 上暴露的串口名称和接口元数据不稳定

应对：稳定 USB 身份 + 历史映射 + 受控 AT 探测 + 手动恢复入口，不依赖单一 `/dev/cu.*` 名称。

### 风险：引入用户态 TCP/IP 栈导致依赖过大

应对：先做技术 spike；用项目接口隔离；完成许可证、SBOM、fuzz 和资源限制审查后再合并。

### 风险：双层 ESP 的 selector、MTU 和重放处理复杂

应对：把 CHILD_SA 与 IMS transport SA 分层测试；使用脱敏 fixture；逐算法启用，不一次开放全部组合。

### 风险：macOS 睡眠和网络切换使状态机保持假 Ready

应对：订阅网络路径变化或用可测试的连接健康信号触发 teardown/reconnect；所有 Ready 状态必须有数据面证据。

### 风险：为了尽快注册而降低 IMS 安全

应对：生产默认继续 `SecurityRequired`；不接受跳过 Security-Server、明文 SIP 或静默算法降级。

### 风险：Linux 回归

应对：先抽象、后实现；Linux 默认后端保持不变；所有公共重构在加入 Darwin 行为前通过 Linux 全量测试。

## 13. 阶段性完成定义

### macOS eSIM Preview

- Web 后台原生运行。
- EC25 自动或手动识别。
- BeeSIM profile 可见并可管理。
- 明确标记 QMI 和 VoWiFi 尚不可用。
- 有 Darwin ARM64 CI artifact。

### macOS VoWiFi Preview

- ePDG/IKE/CHILD_SA 成功。
- 直连与 Clash SOCKS5 UDP 可用。
- IMS `ipsec-3gpp` required 模式注册成功。
- 短信和自动任务通过。
- 尚可采用 CLI/launchd 形式。

### macOS Stable

- 通话、短信、自动任务和 profile 切换完成实机回归。
- 睡眠、唤醒、网络切换和 USB 热插拔恢复可靠。
- 签名、公证、安装、升级、回滚和卸载完整。
- Linux 无回归。
- 文档、Release 资产、校验和和许可说明完整。

## 14. 新对话的默认执行指令

新对话开始时应先执行：

```bash
cd /Users/mengruitong/Documents/esim/VoCat
git switch codex/macos-native-port
git status --short --branch
git rev-parse HEAD
```

然后完整阅读：

1. `AGENTS.md`
2. `MODIFICATIONS.md`
3. `docs/MACOS_NATIVE_PORT_PLAN.md`

默认从“阶段 0：可移植性护栏”开始，不直接实现 Network Extension、用户态 IMS IPsec 或发布正式版本。

第一轮实施建议只完成以下内容：

1. 平台 capability 模型。
2. Linux/Darwin capability 单元测试。
3. Darwin 编译 CI。
4. Web/API 中的平台能力报告。
5. Linux 全量回归。

完成后提交一个范围单一的 PR，再进入阶段 1。
