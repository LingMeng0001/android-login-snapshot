#!/system/bin/sh
# ============================================================
# t05_simulate_drop.sh - 模拟真实"意外掉登录"（不触发注销请求）
# 步骤：冻结App -> 挪走本地登录数据 -> 冷启动(应未登录) -> 停App
#       -> 用 acct_02 快照恢复 -> 启动 -> 验证是否自动登录
# ============================================================

PKG=com.dragon.read
A="/data/data/$PKG"
SNAP="/storage/emulated/0/项目合集/登录快照项目/快照数据/LS-1781032F/$PKG/acct_02"
HIDE="/data/local/tmp/ls_hidden_$(date +%H%M%S)"

echo "========== 0. 环境 =========="
[ "$(id -u)" = "0" ] || { echo "!! need root"; exit 1; }
[ -f "$SNAP/prefs.tar.gz" ] || { echo "!! 快照缺失"; exit 1; }
UID_N=$(stat -c '%u' "$A"); GID_N=$(stat -c '%g' "$A")
echo "uid=$UID_N gid=$GID_N"

echo
echo "========== 1. 备份当前数据到安全区 =========="
SAFE="/data/local/tmp/ls_safe_$(date +%H%M%S)"
mkdir -p "$SAFE"
cp -a "$A/shared_prefs" "$SAFE/" && echo "prefs 安全区 OK"
cp -a "$A/databases" "$SAFE/" && echo "db 安全区 OK"
echo "安全区: $SAFE  ($(du -sh $SAFE | cut -f1))"

echo
echo "========== 2. 停止 App =========="
am force-stop "$PKG"; sleep 2
pidof "$PKG" >/dev/null 2>&1 && { killall -9 "$PKG"; sleep 1; }
echo "进程: $(pidof $PKG 2>/dev/null || echo 已停)"

echo
echo "========== 3. 挪走登录数据（模拟数据丢失） =========="
mkdir -p "$HIDE"
mv "$A/shared_prefs" "$HIDE/" && echo "shared_prefs 已挪走"
mv "$A/databases" "$HIDE/" && echo "databases 已挪走"
echo "藏匿处: $HIDE"
ls "$A" | head -20 | sed 's/^/  /'

echo
echo "========== 4. 冷启动（此时应显示未登录） =========="
am start -n "$PKG/.MainActivity" >/dev/null 2>&1
sleep 8
echo "进程: $(pidof $PKG 2>/dev/null || echo 未启动)"
echo "--- 启动后是否自己重建了 shared_prefs ---"
ls "$A/shared_prefs" 2>/dev/null | head -5 | sed 's/^/  /'
if [ -f "$A/shared_prefs/token_shared_preference.xml" ]; then
  echo "--- 新建的 token 文件 ---"
  head -6 "$A/shared_prefs/token_shared_preference.xml" 2>/dev/null
fi

echo
echo "========== 5. 停 App，准备恢复 =========="
am force-stop "$PKG"; sleep 2
killall -9 "$PKG" 2>/dev/null; sleep 1
echo "进程: $(pidof $PKG 2>/dev/null || echo 已停)"

echo
echo "========== 6. 清掉 App 重建的数据 =========="
rm -rf "$A/shared_prefs" "$A/databases"
echo "已清空"

echo
echo "========== 7. 用 acct_02 快照恢复 =========="
tar xzf "$SNAP/prefs.tar.gz" -C "$A" && echo "prefs 解包 OK"
tar xzf "$SNAP/db.tar.gz" -C "$A" && echo "db 解包 OK"
chown -R "$UID_N:$GID_N" "$A/shared_prefs" "$A/databases" && echo "chown OK"
find "$A/shared_prefs" -type d -exec chmod 771 {} \; 2>/dev/null
find "$A/shared_prefs" -type f -exec chmod 660 {} \; 2>/dev/null
find "$A/databases" -type d -exec chmod 771 {} \; 2>/dev/null
find "$A/databases" -type f -exec chmod 660 {} \; 2>/dev/null
restorecon -R "$A/shared_prefs" >/dev/null 2>&1
restorecon -R "$A/databases" >/dev/null 2>&1
echo "权限/标签 OK"

echo
echo "========== 8. 确认恢复的 token =========="
head -4 "$A/shared_prefs/token_shared_preference.xml" 2>/dev/null | tail -2
echo "文件数: prefs=$(find $A/shared_prefs -type f | wc -l) db=$(find $A/databases -type f | wc -l)"

echo
echo "========== 9. 启动 App =========="
am start -n "$PKG/.MainActivity" >/dev/null 2>&1
sleep 8
echo "进程: $(pidof $PKG 2>/dev/null || echo 未启动)"

echo
echo "========== 10. 启动后 token 是否被清空？ =========="
head -4 "$A/shared_prefs/token_shared_preference.xml" 2>/dev/null | tail -2

echo
echo "========== DONE =========="
echo "藏匿的原始数据: $HIDE"
echo "安全区: $SAFE"