# Android Login Snapshot

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-Android%2010%2B-green.svg)]()
[![Root](https://img.shields.io/badge/Root-required-red.svg)]()
[![Shell](https://img.shields.io/badge/Language-Shell-blue.svg)]()

Android 应用登录态快照工具。用于在换机、刷机、多账号切换场景下保留登录状态，避免重复执行登录流程。

> **仅限个人数据备份与迁移用途。** 不得用于任何违反服务条款的场景，详见[免责声明](#七免责声明)。

---

## 一、适用场景

| 场景 | 说明 |
|---|---|
| 刷机前保留登录态 | 多个应用逐一重新登录需接收验证码、通过风控校验，部分应用还会要求短信验证，流程耗时较长 |
| 多账号交替使用 | 同一应用的两个账号可各存一份快照，切换时直接恢复 |
| 应用更新后登录态失效 | 旧快照仍可用，恢复后即可继续使用原有登录状态 |

---

## 二、核心原理

### 2.1 登录态的存储位置

Android 应用的登录凭据没有统一存放位置，各应用实现差异较大，但绝大多数落在以下路径：

| 位置 | 内容 | 占比 |
|---|---|---|
| `/data/data/<pkg>/shared_prefs/*.xml` | Token、Cookie、用户 ID、登录标志位 | 约 70% |
| `/data/data/<pkg>/databases/*.db` | 账号表、会话表、SQLite 持久化 | 约 25% |
| `/data/data/<pkg>/files/` | 自定义凭据文件、device_id | 少量 |
| Android Keystore | 加密密钥 | 少量 |

本工具备份前两类，后两类不予备份：

| 不备份的原因 | 说明 |
|---|---|
| `files/` | 目录内容混合了缓存、日志与用户文件，整体打包体积大且易引入无关数据 |
| Keystore | 密钥与设备硬件绑定，跨设备必然失效，无迁移价值 |

### 2.2 目录属主是恢复的前提

`/data/data/<pkg>` 的属主为该应用自身的 UID：

```sh
$ ls -ld /data/data/com.tencent.mm
drwx------ 20 u0_a123 u0_a123 4096 ...  com.tencent.mm
```

恢复时必须将属主改回原值，否则应用无法访问自身数据，表现为权限错误或启动崩溃。

因此备份时记录属主信息：

```sh
UNAME=$(stat -c '%U' "$d")
UID=$(stat -c '%u' "$d")
```

恢复时执行：

```sh
chown -R "$UNAME:$UNAME" "$d"
restorecon -R "$d"
```

`restorecon` 这一步容易遗漏。Android 的 SELinux 会校验文件上下文标签，仅修改属主而不修复 context 时，应用仍然无权访问。

### 2.3 备份流程

```
[1/4] am force-stop <pkg>
         ↓  必须先停止应用，否则 SQLite 可能处于未完成写入状态
[2/4] tar -czf prefs.tar.gz shared_prefs/
         ↓  打包轻量数据，通常数十 KB
[3/4] tar -czf db.tar.gz databases/
         ↓  打包 SQLite 数据，通常数 MB
[4/4] 写入 meta.txt（UNAME / UID / VER / TIME / PKG / NAME）
```

必须先执行 `force-stop` 的原因：SQLite 采用 WAL（Write-Ahead Log）机制，应用运行期间数据库可能处于已写入 WAL 但未合并到主库的状态，此时打包会得到不一致的数据。停止应用后，SQLite 会正常关闭并合并 WAL。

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

同一应用支持多份快照，以 `acct_N` 编号区分，多账号切换即基于此结构。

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
[2/4] 清空 shared_prefs 与 databases
[3/4] tar -xzf 解包
[4/4] chown + restorecon + 重启应用
```

第 2 步采用先删除后还原的顺序。若不清空目标目录，旧文件会与新数据混合，可能导致账号数据错乱，或触发应用的数据一致性校验而强制登出。

---

## 三、交互界面

工具以交互式菜单运行，不使用命令行参数模式。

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

颜色定义：

```sh
R='\033[31m'   # 红 - 错误
G='\033[32m'   # 绿 - 成功
Y='\033[33m'   # 黄 - 提示
C='\033[36m'   # 青 - 主输出
N='\033[0m'    # 重置
```

菜单式交互的作用是降低误操作概率：操作对象为 `/data/data` 下的目录，路径输入错误可能导致误删。

---

## 四、应用清单配置

`apps.conf` 格式：

```ini
# 格式：包名|显示名称
com.dragon.read|番茄小说
tv.danmaku.bili|哔哩哔哩
com.zhihu.android|知乎
com.tencent.mm|微信
```

加载实现：

```sh
load_apps() {
  i=0
  while IFS='|' read -r pkg name; do
    case "$pkg" in '#'*|'') continue ;; esac
    i=$((i+1))
    eval "PKG_$i=\"\$pkg\""
    eval "NAME_$i=\"\$name\""
  done < "$LIST"
}
```

使用 `eval "PKG_$i=..."` 动态创建变量 `PKG_1`、`PKG_2` 等，规避部分 Android sh 不支持数组的限制。

---

## 五、测试体系

项目包含 6 个分层测试脚本，需按顺序执行：

| 脚本 | 测试内容 |
|---|---|
| `t01_env.sh` | 环境检查：root 权限、tar 可用性、目标应用是否存在 |
| `t02_backup_real.sh` | 真实备份一个应用，校验 tar 包完整性 |
| `t03_device_id.sh` | 检查 device_id 相关文件，确认其对登录态的影响 |
| `t04_restore.sh` | 从备份恢复，校验属主与 SELinux 上下文 |
| `t05_simulate_drop.sh` | 手动清除登录态，模拟失效状态 |
| `t06_do_restore.sh` | 从失效状态恢复，验证登录态能否还原 |

测试设计采用先构造故障再验证恢复的顺序：t05 主动清除登录态，t06 验证恢复能力，而非仅执行一次备份并观察结果。

---

## 六、使用

### 6.1 环境要求

| 项目 | 要求 |
|---|---|
| Android | 10+ |
| Root | 必需，需读取 `/data/data` |
| 依赖命令 | `tar`、`am`、`dumpsys`、`stat`、`chown`、`restorecon` |
| 存储空间 | 每个快照数十 KB 至数 MB |

### 6.2 运行

```sh
su -c 'sh /path/to/loginsnap.sh'
```

### 6.3 操作流程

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

本工具仅用于个人数据备份与迁移。

| 限制 | 说明 |
|---|---|
| 不得用于绕过风控 | 频繁恢复登录态可能触发平台风控机制，导致账号受限 |
| 不得用于账号共享 | 多人共用同一份快照违反多数平台的服务条款 |
| 不保证恢复成功 | 部分应用使用 Android Keystore 加密凭据，跨设备必然失效 |
| 数据安全自负 | 快照内含明文凭据，应存放于受控位置，不得上传公开网盘 |

使用本工具产生的一切后果由使用者自行承担。

---

## 八、文件说明

| 文件 | 行数 | 作用 |
|---|---:|---|
| `loginsnap.sh` | 256 | 主程序（交互菜单 + 备份 + 恢复） |
| `apps.conf` | 8 | 应用清单模板 |
| `tests/t01_env.sh` | 约 60 | 环境检查 |
| `tests/t02_backup_real.sh` | 约 90 | 真实备份测试 |
| `tests/t03_device_id.sh` | 约 45 | device_id 检查 |
| `tests/t04_restore.sh` | 约 85 | 恢复测试 |
| `tests/t05_simulate_drop.sh` | 约 100 | 模拟登录态失效 |
| `tests/t06_do_restore.sh` | 约 70 | 恢复验证 |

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
