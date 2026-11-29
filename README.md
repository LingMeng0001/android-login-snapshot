# Android Login Snapshot

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-Android%2010%2B-green.svg)]()
[![Root](https://img.shields.io/badge/Root-required-red.svg)]()
[![Shell](https://img.shields.io/badge/Language-Shell-blue.svg)]()

App 登录态快照工具。**换机、刷机、多账号切换**时，不用重新走一遍登录流程。

> ⚠️ **仅供个人数据备份与迁移使用。** 请勿用于任何违反服务条款的场景，详见[免责声明](#七免责声明)。

---

## 一、它解决什么问题

### 场景 1：刷机前想保住登录态

十多个 App 挨个重新登录，每个都要收验证码、过风控、可能还被要求短信验证。**半小时就没了。**

### 场景 2：多账号来回切换

账号 A 和账号 B 交替用，每次都要退出登录再输密码。**同一个 App 存两份快照，切换时一键恢复。**

### 场景 3：应用更新后登录掉了

更新后登录态莫名失效，但旧快照还在，**恢复一下就能用。**

---

## 二、核心原理

### 2.1 登录态到底存在哪

Android App 的登录凭据**不在一个统一的地方**，各家实现差异很大。但绝大多数落在这些位置：

| 位置 | 内容 | 占比 |
|---|---|---|
| `/data/data/<pkg>/shared_prefs/*.xml` | Token、Cookie、用户 ID、登录标志位 | **约 70%** |
| `/data/data/<pkg>/databases/*.db` | 账号表、会话表、SQLite 持久化 | **约 25%** |
| `/data/data/<pkg>/files/` | 自定义凭据文件、device_id | 少量 |
| Android Keystore | 加密的密钥（**无法迁移**） | 少量 |

**本工具备份前两类**（占绝大多数情况），后两类有意跳过：

| 为什么不备份 | 原因 |
|---|---|
| `files/` | 里面混着缓存、日志、用户文件，全打包会非常大且容易出问题 |
| Keystore | 与设备的硬件密钥绑定，**换设备必然失效**，拷了也没用 |

### 2.2 一个关键前提：目录属主

`/data/data/<pkg>` 的属主是 App 自己的 UID：

```sh
$ ls -ld /data/data/com.tencent.mm
drwx------ 20 u0_a123 u0_a123 4096 ...  com.tencent.mm
        ↑          ↑
```

**恢复时必须把属主改回去**，否则 App 读不到自己的数据（会报权限错误或直接闪退）。

所以备份时会记录：

```sh
UNAME=$(stat -c '%U' "$d")   # u0_a123
UID=$(stat -c '%u' "$d")     # 10123
```

恢复时：

```sh
chown -R "$UNAME:$UNAME" "$d"    # 或 chown -R "$UID:$UID"
restorecon -R "$d"               # SELinux 上下文也要修
```

> 💡 **`restorecon` 这一步很多人会漏。** Android 的 SELinux 会检查文件上下文标签，只改属主不改 context 的话，App 依然无权访问。

### 2.3 备份流程

```
[1/4] am force-stop <pkg>
         ↓  ── 必须先停，否则 SQLite 可能写到一半
[2/4] tar -czf prefs.tar.gz shared_prefs/
         ↓  ── 打包轻量数据（通常几十 KB）
[3/4] tar -czf db.tar.gz databases/
         ↓  ── 打包 SQLite（可能几 MB）
[4/4] 写入 meta.txt（UNAME / UID / VER / TIME / PKG / NAME）
```

**为什么要 `force-stop`？**

SQLite 有 WAL（Write-Ahead Log）机制，如果 App 正在运行，数据库可能处于"已写入 WAL 但未合并到主库"的状态。这时候打包会拿到不一致的数据。

停掉 App 后，SQLite 会正常关闭并合并 WAL。

### 2.4 快照结构

```
$BASE/snap_<包名>/
├── acct_1/                  ← 账号 1
│   ├── prefs.tar.gz
│   ├── db.tar.gz
│   └── meta.txt
├── acct_2/                  ← 账号 2
│   ├── prefs.tar.gz
│   ├── db.tar.gz
│   └── meta.txt
└── ...
```

**同一个 App 可以存多份快照**，用 `acct_N` 编号区分。这就是多账号切换的基础。

`meta.txt` 内容：

```ini
UNAME=u0_a123
UID=10123
VER=8.0.49
TIME=2026-11-20 15:30:12
PKG=com.tencent.mm
NAME=微信
```

### 2.5 恢复流程

```
[1/4] am force-stop <pkg>
[2/4] 清空 shared_prefs 和 databases（先删后还原，避免残留旧文件）
[3/4] tar -xzf 解包
[4/4] chown + restorecon + 重启 App
```

**注意"先删后还原"**：如果不清空，旧文件会和旧数据混在一起，可能出现"登录态串号"或者 App 检测到数据不一致而强制登出。

---

## 三、交互设计：彩色 TUI

整个工具是一个交互式菜单，不是命令行参数模式。

```sh
======================================
  LoginSnap - 登录态快照
======================================
  1) 备份某个 App 的登录态
  2) 恢复某个 App 的登录态
  3) 查看所有快照
  4) 编辑 App 清单
  0) 退出
======================================
>
```

**颜色定义：**

```sh
R='\033[31m'   # 红 - 错误
G='\033[32m'   # 绿 - 成功
Y='\033[33m'   # 黄 - 提示
C='\033[36m'   # 青 - 主输出
N='\033[0m'    # 重置
```

**要做的事很简单，但能让人不手抖**——毕竟涉及 `/data/data`，一个路径打错就可能误删。

---

## 四、App 清单配置

`apps.conf` 格式：

```ini
# 格式：包名|显示名称
com.dragon.read|番茄小说
tv.danmaku.bili|哔哩哔哩
com.zhihu.android|知乎
com.tencent.mm|微信
```

**加载时用的技巧：**

```sh
load_apps() {
  i=0
  while IFS='|' read -r pkg name; do
    case "$pkg" in '#'*|'') continue ;; esac    # 跳过注释和空行
    i=$((i+1))
    eval "PKG_$i=\"\$pkg\""
    eval "NAME_$i=\"\$name\""
  done < "$LIST"
}
```

用 `eval "PKG_$i=..."` 动态创建变量 `PKG_1`、`PKG_2`……避免用数组（部分 Android sh 不支持数组）。

---

## 五、测试体系

项目带 6 个分层测试脚本，跑通顺序有依赖关系：

| 脚本 | 测什么 |
|---|---|
| `t01_env.sh` | 环境检查：root、tar、目标 App 是否存在 |
| `t02_backup_real.sh` | 真实备份一个 App，验证 tar 包完整性 |
| `t03_device_id.sh` | 检查 device_id 相关文件，确认是否影响登录 |
| `t04_restore.sh` | 从备份恢复，验证属主与 SELinux 上下文 |
| `t05_simulate_drop.sh` | 手动清掉登录态，模拟"掉登录" |
| `t06_do_restore.sh` | 从模拟掉落状态恢复，验证是否真的登回去 |

> 💡 **这套测试的设计思路值得借鉴**：不是"跑一次看结果"，而是先主动制造故障（t05 模拟掉登录），再验证恢复能力（t06）。

---

## 六、使用

### 6.1 环境要求

| 项目 | 要求 |
|---|---|
| Android | 10+ |
| Root | **必需**（要读 `/data/data`） |
| 依赖命令 | `tar`、`am`、`dumpsys`、`stat`、`chown`、`restorecon` |
| 空间 | 每个快照几十 KB ~ 几 MB |

### 6.2 运行

```sh
su -c 'sh /path/to/loginsnap.sh'
```

### 6.3 基本流程

```sh
# 备份
选 1 → 选 App → 确认 → 自动完成

# 恢复
选 2 → 选 App → 选 acct_N → 确认 → 自动完成

# 查看
选 3 → 列出所有快照及大小、时间
```

---

## 七、免责声明

**本项目仅供个人数据备份与迁移使用。**

| 限制 | 说明 |
|---|---|
| **不要用于绕过风控** | 频繁恢复登录态可能触发平台风控，导致账号被限制 |
| **不要用于账号共享** | 多人共用一份快照违反多数平台的服务条款 |
| **不保证恢复成功** | 部分 App 会用 Android Keystore 加密凭据，换设备必然失效 |
| **数据安全自负** | 快照里含明文凭据，请存放在安全位置，不要上传公开网盘 |

**使用本工具产生的一切后果由使用者自行承担。**

---

## 八、文件说明

| 文件 | 行数 | 作用 |
|---|---:|---|
| `loginsnap.sh` | 256 | 主程序（交互菜单 + 备份 + 恢复） |
| `apps.conf` | 8 | App 清单模板 |
| `tests/t01_env.sh` | ~60 | 环境检查 |
| `tests/t02_backup_real.sh` | ~90 | 真实备份测试 |
| `tests/t03_device_id.sh` | ~45 | device_id 检查 |
| `tests/t04_restore.sh` | ~85 | 恢复测试 |
| `tests/t05_simulate_drop.sh` | ~100 | 模拟掉登录 |
| `tests/t06_do_restore.sh` | ~70 | 恢复验证 |

---

## 九、许可

[MIT](LICENSE) © 2026 LM

---

## 相关项目

| 项目 | 说明 |
|---|---|
| [android-memory-recycle](https://github.com/LingMeng0001/android-memory-recycle) | 内存回收模块（KernelSU LKM） |
| [android-device-spoof](https://github.com/LingMeng0001/android-device-spoof) | 机型伪装模块（KernelSU LKM） |
| [android-spoof-restore](https://github.com/LingMeng0001/android-spoof-restore) | 伪装备份与还原工具 |
| [android-login-snapshot](https://github.com/LingMeng0001/android-login-snapshot) | App 登录态快照 |
| [android-remote-actions](https://github.com/LingMeng0001/android-remote-actions) | 服务端下发指令框架 |
| [dex-toolkit](https://github.com/LingMeng0001/dex-toolkit) | DEX 静态分析工具集 |
