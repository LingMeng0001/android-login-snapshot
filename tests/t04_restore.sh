#!/system/bin/sh
# ============================================================
# t04_restore.sh - 真实恢复测试
# 从 快照数据/LS-1781032F/com.dragon.read/acct_01/ 恢复到 App
# ============================================================

PKG=com.dragon.read
APPDIR="/data/data/$PKG"
SNAP="/storage/emulated/0/项目合集/登录快照项目/快照数据/LS-1781032F/$PKG/acct_01"

echo "========== 0. 前置检查 =========="
[ "$(id -u)" = "0" ] || { echo "!! 需要 root"; exit 1; }
[ -f "$SNAP/prefs.tar.gz" ] || { echo "!! 快照包缺失"; exit 1; }
echo "root OK, 快照包存在"

UID_N=$(stat -c '%u' "$APPDIR")
UNAME=$(stat -c '%U' "$APPDIR")
UIDG=$(stat -c '%g' "$APPDIR")
UNAMEG=$(stat -c '%G' "$APPDIR")
echo "目标属主: uid=$UID_N gid=$UIDG ($UNAME:$UNAMEG)"

echo
echo "========== 1. 停止 App =========="
am force-stop "$PKG"
sleep 2
if pidof "$PKG" >/dev/null 2>&1; then
  echo "!! 进程仍在，强杀"
  killall -9 "$PKG" 2>/dev/null
  sleep 1
fi
echo "进程状态: $(pidof $PKG 2>/dev/null || echo '已停止')"

echo
echo "========== 2. 当前数据备份到安全区（最后兜底） =========="
SAFE=/data/local/tmp/ls_rollback_$(date +%H%M)
mkdir -p "$SAFE"
cp -a "$APPDIR/shared_prefs" "$SAFE/" 2>/dev/null && echo "shared_prefs 已备份"
cp -a "$APPDIR/databases" "$SAFE/" 2>/dev/null && echo "databases 已备份"
du -sh "$SAFE" 2>/dev/null

echo
echo "========== 3. 清理旧数据 =========="
rm -rf "$APPDIR/shared_prefs" "$APPDIR/databases"
echo "旧数据已清空"

echo
echo "========== 4. 解包快照 =========="
tar xzf "$SNAP/prefs.tar.gz" -C "$APPDIR" && echo "prefs 解包 OK"
tar xzf "$SNAP/db.tar.gz" -C "$APPDIR" && echo "db 解包 OK"

echo
echo "========== 5. 修复属主 =========="
chown -R "$UID_N:$UIDG" "$APPDIR/shared_prefs" "$APPDIR/databases" 2>&1 && echo "chown OK"
echo "抽样: $(ls -l $APPDIR/shared_prefs/token_shared_preference.xml 2>&1)"

echo
echo "========== 6. 修复权限 =========="
find "$APPDIR/shared_prefs" -type d -exec chmod 771 {} \; 2>/dev/null
find "$APPDIR/shared_prefs" -type f -exec chmod 660 {} \; 2>/dev/null
find "$APPDIR/databases" -type d -exec chmod 771 {} \; 2>/dev/null
find "$APPDIR/databases" -type f -exec chmod 660 {} \; 2>/dev/null
echo "chmod OK"

echo
echo "========== 7. 修复 SELinux 标签 =========="
restorecon -R "$APPDIR/shared_prefs" 2>&1
restorecon -R "$APPDIR/databases" 2>&1
echo "restorecon 完成"
ls -Z "$APPDIR/shared_prefs/token_shared_preference.xml" 2>&1 | sed 's/^/  /'

echo
echo "========== 8. 验证 token 内容 =========="
head -c 400 "$APPDIR/shared_prefs/token_shared_preference.xml" 2>&1
echo
echo "文件数: prefs=$(find $APPDIR/shared_prefs -type f | wc -l) db=$(find $APPDIR/databases -type f | wc -l)"

echo
echo "========== 9. 启动 App =========="
am start -n "$PKG/.MainActivity" >/dev/null 2>&1 || am start -n "$(cmd package resolve-activity --brief $PKG 2>/dev/null | tail -1)" >/dev/null 2>&1
sleep 3
echo "进程: $(pidof $PKG 2>/dev/null || echo '未启动')"

echo
echo "========== DONE =========="