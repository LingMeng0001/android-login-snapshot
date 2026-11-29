#!/system/bin/sh
# ============================================================
# t06_do_restore.sh - 正式恢复：把 acct_02 快照打回 App
# ============================================================

PKG=com.dragon.read
A="/data/data/$PKG"
SNAP="/storage/emulated/0/项目合集/登录快照项目/快照数据/LS-1781032F/$PKG/acct_02"

echo "========== 1. 确认快照 =========="
ls -lh "$SNAP" | sed 's/^/  /'
echo "--- 快照内 token ---"
tar xzOf "$SNAP/prefs.tar.gz" shared_prefs/token_shared_preference.xml 2>/dev/null | grep X-Tt-Token | cut -c1-100

echo
echo "========== 2. 停止 App =========="
am force-stop "$PKG"; sleep 2
killall -9 "$PKG" 2>/dev/null; sleep 1
echo "进程: $(pidof $PKG 2>/dev/null || echo 已停)"

echo
echo "========== 3. 清掉当前未登录数据 =========="
for d in shared_prefs databases; do
  if [ -d "$A/$d" ]; then
    rm -rf "$A/$d" && echo "$d 已删除"
  fi
done
ls "$A" | grep -E 'shared_prefs|databases' || echo "确认已清空"

echo
echo "========== 4. 解包快照 =========="
tar xzf "$SNAP/prefs.tar.gz" -C "$A" && echo "prefs 解包 OK"
tar xzf "$SNAP/db.tar.gz" -C "$A" && echo "db 解包 OK"

echo
echo "========== 5. 修属主 =========="
UID_N=$(stat -c '%u' "$A"); GID_N=$(stat -c '%g' "$A")
chown -R "$UID_N:$GID_N" "$A/shared_prefs" "$A/databases" && echo "chown OK ($UID_N:$GID_N)"
ls -l "$A/shared_prefs/token_shared_preference.xml"

echo
echo "========== 6. 修权限 =========="
find "$A/shared_prefs" -type d -exec chmod 771 {} \; 2>/dev/null
find "$A/shared_prefs" -type f -exec chmod 660 {} \; 2>/dev/null
find "$A/databases" -type d -exec chmod 771 {} \; 2>/dev/null
find "$A/databases" -type f -exec chmod 660 {} \; 2>/dev/null
echo "chmod OK"

echo
echo "========== 7. 修 SELinux 标签 =========="
restorecon -R "$A/shared_prefs" >/dev/null 2>&1
restorecon -R "$A/databases" >/dev/null 2>&1
ls -Z "$A/shared_prefs/token_shared_preference.xml" 2>/dev/null | sed 's/^/  /'

echo
echo "========== 8. 确认恢复后的 token =========="
grep X-Tt-Token "$A/shared_prefs/token_shared_preference.xml" 2>/dev/null | cut -c1-120
echo "文件数: prefs=$(find $A/shared_prefs -type f | wc -l) db=$(find $A/databases -type f | wc -l)"

echo
echo "========== 9. 启动 App =========="
monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 10
echo "进程: $(pidof $PKG 2>/dev/null || echo 未启动)"

echo
echo "========== 10. 启动后 token 状态 =========="
grep X-Tt-Token "$A/shared_prefs/token_shared_preference.xml" 2>/dev/null | cut -c1-120

echo
echo "========== DONE =========="