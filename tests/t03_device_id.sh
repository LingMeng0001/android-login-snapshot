#!/system/bin/sh
# ============================================================
# t03_device_id.sh - 设备码生成函数单测
# 目标输出：LS-81781032F
# 附带测：取后8位的多种写法是否一致（tail -c 9 的换行坑）
# ============================================================

ls_device_id() {
  _s=$(getprop ro.serialno 2>/dev/null)
  if [ -z "$_s" ]; then
    echo "LS-UNKNOWN"
    return 1
  fi
  # 取最后 8 位（用 printf+sed 避免 tail -c 把换行算进去）
  _t=$(printf '%s' "$_s" | sed 's/.*\(.\{8\}\)$/\1/')
  echo "LS-$_t"
  return 0
}

echo "========== 原始值 =========="
S=$(getprop ro.serialno)
echo "serialno = [$S]"
echo "长度     = ${#S}"

echo
echo "========== 方法对比 =========="
M1=$(echo "$S" | tail -c 9)
M2=$(printf '%s' "$S" | sed 's/.*\(.\{8\}\)$/\1/')
M3=$(echo "$S" | rev | cut -c1-8 | rev)
echo "A. tail -c 9        = [$M1]  (可能多带换行/字符)"
echo "B. sed 取末8位      = [$M2]"
echo "C. rev+cut1-8+rev   = [$M3]"

echo
echo "========== 最终函数输出 =========="
ID=$(ls_device_id)
echo "设备码 = $ID"
case "$ID" in
  LS-81781032F) echo "结果：与预期一致 OK" ;;
  *)            echo "结果：与预期不符，需检查" ;;
esac

echo
echo "========== 文件夹名可用性 =========="
echo "服务器目录将为: ~/loginsnap/data/$ID/"
echo "字符检查: $(echo "$ID" | grep -q '^[A-Za-z0-9_-]*$' && echo '仅含字母数字下划线连字符 OK' || echo '含特殊字符，风险')"

echo
echo "========== DONE =========="
