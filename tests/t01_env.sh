#!/system/bin/sh
# ============================================================
# t01_env.sh - 环境探针（只读，不改任何东西）
# 用途：确认 loginsnap.sh 依赖的工具/权限是否齐全
# ============================================================

echo "========== 1. 身份 =========="
echo "uid      : $(id -u)"
echo "user     : $(id -un 2>/dev/null)"
echo "selinux  : $(getenforce 2>/dev/null)"

echo
echo "========== 2. 设备码来源 =========="
SERIAL=$(getprop ro.serialno 2>/dev/null)
MODEL=$(getprop ro.product.model 2>/dev/null)
AID=$(settings get secure android_id 2>/dev/null)
echo "ro.serialno    : ${SERIAL:-<空>}"
echo "ro.product.model: ${MODEL:-<空>}"
echo "android_id     : ${AID:-<空>}"
if [ -n "$SERIAL" ]; then
  TAIL8=$(echo "$SERIAL" | tail -c 9)
  echo "设备码(计划)   : LS-${TAIL8}"
else
  echo "设备码(计划)   : !! serialno 为空，需改方案 !!"
fi

echo
echo "========== 3. 关键命令是否存在 =========="
for c in tar gzip cp mv rm chown chmod restorecon am getprop stat du find sed awk grep; do
  P=$(command -v "$c" 2>/dev/null)
  if [ -n "$P" ]; then
    echo "  [OK]   $c -> $P"
  else
    echo "  [MISS] $c"
  fi
done

echo
echo "========== 4. tar 类型（toybox / busybox） =========="
tar --version 2>&1 | head -2
echo "--- toybox 是否支持 tar ---"
ls -l /system/bin/toybox 2>/dev/null

echo
echo "========== 5. App 数据访问测试 =========="
PKG=com.dragon.read
if [ -d "/data/data/$PKG" ]; then
  echo "存在 /data/data/$PKG"
  stat -c '  owner=%U uid=%u  size=%s' "/data/data/$PKG" 2>/dev/null
  echo "  子目录:"
  ls "/data/data/$PKG" 2>/dev/null | head -15 | sed 's/^/    /'
  echo "  shared_prefs 大小:"
  du -sh "/data/data/$PKG/shared_prefs" 2>/dev/null | sed 's/^/    /'
  echo "  databases 大小:"
  du -sh "/data/data/$PKG/databases" 2>/dev/null | sed 's/^/    /'
else
  echo "!! /data/data/$PKG 不存在"
fi

echo
echo "========== 6. 工作区文件 =========="
BASE="/storage/emulated/0/项目合集/登录快照项目"
ls -l "$BASE/工作区/" 2>/dev/null | sed 's/^/  /'

echo
echo "========== DONE =========="
