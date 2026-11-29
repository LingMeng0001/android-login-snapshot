#!/system/bin/sh
# ============================================================
# t02_backup_real.sh - 真实备份验证（只读 App 数据，不修改任何事情）
# 目标：番茄小说 com.dragon.read -> 快照数据/LS-1781032F/com.dragon.read/acct_01/
# ============================================================

PKG=com.dragon.read
APPDIR="/data/data/$PKG"
DEV_ID="LS-1781032F"
BASE="/storage/emulated/0/项目合集/登录快照项目/快照数据"
SDIR="$BASE/$DEV_ID/$PKG/acct_01"

echo "========== 0. 前置检查 =========="
[ "$(id -u)" = "0" ] || { echo "!! 需要 root"; exit 1; }
[ -d "$APPDIR" ] || { echo "!! $APPDIR 不存在"; exit 1; }
echo "root OK, $APPDIR 存在"

UID_N=$(stat -c '%u' "$APPDIR")
UNAME=$(stat -c '%U' "$APPDIR")
VER=$(dumpsys package "$PKG" 2>/dev/null | grep -m1 versionName | sed 's/.*=//' | tr -d ' ')
echo "uid=$UID_N uname=$UNAME version=${VER:-未知}"

echo
echo "========== 1. 建目录 =========="
mkdir -p "$SDIR" || { echo "!! 建目录失败"; exit 1; }
echo "目标: $SDIR"

echo
echo "========== 2. 打包 shared_prefs =========="
T0=$(date +%s)
if [ -d "$APPDIR/shared_prefs" ]; then
  tar czf "$SDIR/prefs.tar.gz" -C "$APPDIR" shared_prefs 2>&1 && echo "prefs.tar.gz OK"
else
  echo "!! 无 shared_prefs 目录"
fi

echo
echo "========== 3. 打包 databases =========="
if [ -d "$APPDIR/databases" ]; then
  tar czf "$SDIR/db.tar.gz" -C "$APPDIR" databases 2>&1 && echo "db.tar.gz OK"
else
  echo "!! 无 databases 目录"
fi
T1=$(date +%s)
echo "耗时: $((T1-T0)) 秒"

echo
echo "========== 4. 产物检查 =========="
ls -l "$SDIR" | sed 's/^/  /'

echo
echo "--- 压缩包内文件数 ---"
echo "prefs.tar.gz: $(tar tzf "$SDIR/prefs.tar.gz" 2>/dev/null | wc -l) 项"
echo "db.tar.gz   : $(tar tzf "$SDIR/db.tar.gz" 2>/dev/null | wc -l) 项"

echo
echo "--- 压缩包前 10 项内容 ---"
echo "[prefs]"
tar tzf "$SDIR/prefs.tar.gz" 2>/dev/null | head -10 | sed 's/^/  /'
echo "[db]"
tar tzf "$SDIR/db.tar.gz" 2>/dev/null | head -10 | sed 's/^/  /'

echo
echo "========== 5. 完整性验证（解开到临时目录对比） =========="
TMP=/data/local/tmp/ls_verify
rm -rf "$TMP"; mkdir -p "$TMP"
tar xzf "$SDIR/prefs.tar.gz" -C "$TMP" 2>&1 && echo "prefs 解包 OK"
tar xzf "$SDIR/db.tar.gz" -C "$TMP" 2>&1 && echo "db 解包 OK"

echo "--- 解包后文件数 ---"
echo "prefs: $(find "$TMP/shared_prefs" -type f 2>/dev/null | wc -l) 个文件"
echo "db   : $(find "$TMP/databases" -type f 2>/dev/null | wc -l) 个文件"

echo "--- 原始 vs 解包 文件数对比 ---"
O1=$(find "$APPDIR/shared_prefs" -type f 2>/dev/null | wc -l)
O2=$(find "$APPDIR/databases" -type f 2>/dev/null | wc -l)
echo "原始 prefs=$O1  db=$O2"
rm -rf "$TMP"

echo
echo "========== 6. 关键登录文件探查 =========="
echo "--- shared_prefs 中含 token/session/login 的文件 ---"
ls "$APPDIR/shared_prefs" 2>/dev/null | grep -i -E 'token|session|login|user|account|auth' | sed 's/^/  /'
echo "--- 共 $(ls "$APPDIR/shared_prefs" 2>/dev/null | wc -l) 个 xml ---"
echo "--- databases 列表 ---"
ls -l "$APPDIR/databases" 2>/dev/null | head -20 | sed 's/^/  /'

echo
echo "========== DONE =========="