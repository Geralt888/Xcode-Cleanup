#!/bin/zsh

# 通用 Xcode 清理脚本
# 目标：只清理可再生的 Xcode/模拟器缓存数据，所有删除动作都需要用户确认。

set -u

typeset -a CLEANED_ITEMS
typeset -a SKIPPED_ITEMS
typeset -a FAILED_ITEMS

HOME_DIR="${HOME}"
XCODE_DEVICE_SUPPORT_DIR="${HOME_DIR}/Library/Developer/Xcode/iOS DeviceSupport"
SWIFTPM_CACHE_DIR="${HOME_DIR}/Library/Caches/org.swift.swiftpm"
COCOAPODS_REPOS_DIR="${HOME_DIR}/.cocoapods/repos"
XCODE_USERDATA_DIR="${HOME_DIR}/Library/Developer/Xcode/UserData"
IB_SUPPORT_DIR="${XCODE_USERDATA_DIR}/IB Support"
IB_SUPPORT_ENCODED_DIR="${XCODE_USERDATA_DIR}/IB%20Support"
CORE_SIMULATOR_DIR="${HOME_DIR}/Library/Developer/CoreSimulator"
SYSTEM_CORE_SIMULATOR_DIR="/Library/Developer/CoreSimulator"

print_title() {
  print ""
  print "== $1 =="
}

command_exists() {
  command -v "$1" >/dev/null 2>&1
}

app_is_running() {
  local app_name="$1"

  if ps -axo comm= 2>/dev/null | grep -E "/${app_name}$|^${app_name}$" >/dev/null 2>&1; then
    return 0
  fi

  if command_exists pgrep; then
    pgrep -x "${app_name}" >/dev/null 2>&1
    return $?
  fi

  return 1
}

check_running_apps() {
  typeset -a watched_apps
  watched_apps=("Xcode" "Simulator")

  while true; do
    typeset -a running_apps
    running_apps=()

    local app_name
    for app_name in "${watched_apps[@]}"; do
      if app_is_running "${app_name}"; then
        running_apps+=("${app_name}")
      fi
    done

    if [[ ${#running_apps[@]} -eq 0 ]]; then
      return 0
    fi

    print_title "运行状态检查"
    print "检测到以下应用正在运行："
    for app_name in "${running_apps[@]}"; do
      print "  - ${app_name}"
    done
    print ""
    print "建议先关闭这些应用，再继续清理。"
    print "这样可以避免 Xcode、Simulator 或相关服务正在读写缓存时出现异常。"
    print ""

    local answer=""
    printf "关闭后按回车重新检查；输入 c 强制继续；输入 q 退出脚本: "
    read -r answer

    case "${answer:l}" in
      c|continue)
        print "已选择强制继续。"
        return 0
        ;;
      q|quit|exit)
        print "已退出，没有清理任何数据。"
        exit 0
        ;;
      *)
        print "重新检查运行状态..."
        ;;
    esac
  done
}

dir_size() {
  local target_path="$1"
  if [[ -e "${target_path}" ]]; then
    du -sh "${target_path}" 2>/dev/null | awk '{print $1}'
  else
    print "未发现"
  fi
}

disk_available() {
  df -h "${HOME_DIR}" 2>/dev/null | awk 'NR == 2 {print $4}'
}

modified_time() {
  local target_path="$1"
  if [[ ! -e "${target_path}" ]]; then
    print "未发现"
  elif stat -f "%Sm" -t "%Y-%m-%d %H:%M:%S" "${target_path}" >/dev/null 2>&1; then
    stat -f "%Sm" -t "%Y-%m-%d %H:%M:%S" "${target_path}"
  elif stat -c "%y" "${target_path}" >/dev/null 2>&1; then
    stat -c "%y" "${target_path}" | awk '{print $1 " " $2}'
  else
    print "未知"
  fi
}

device_support_build() {
  local name="$1"
  local build="${name##*\(}"
  build="${build%\)*}"
  if [[ "${build}" == "${name}" ]]; then
    print "未知"
  else
    print "${build}"
  fi
}

confirm() {
  local prompt="$1"
  local answer=""
  printf "%s [y/N]: " "${prompt}"
  read -r answer
  case "${answer:l}" in
    y|yes)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

record_cleaned() {
  CLEANED_ITEMS+=("$1")
}

record_skipped() {
  SKIPPED_ITEMS+=("$1")
}

record_failed() {
  FAILED_ITEMS+=("$1")
}

remove_path() {
  local label="$1"
  local target_path="$2"

  if [[ ! -e "${target_path}" ]]; then
    print "${label}：未发现，跳过。"
    record_skipped "${label}（未发现）"
    return 0
  fi

  print "${label}：$(dir_size "${target_path}")"
  if confirm "确认删除 ${label} 吗？"; then
    rm -rf -- "${target_path}"
    if [[ -e "${target_path}" ]]; then
      print "${label}：删除失败。"
      record_failed "${label}"
      return 1
    fi
    print "${label}：已删除。"
    record_cleaned "${label}"
  else
    print "${label}：已跳过。"
    record_skipped "${label}"
  fi
}

show_environment() {
  print_title "当前环境"

  if command_exists xcode-select; then
    local developer_dir
    developer_dir="$(xcode-select -p 2>/dev/null || true)"
    if [[ -n "${developer_dir}" ]]; then
      print "Developer 目录：${developer_dir}"
    else
      print "Developer 目录：未配置"
    fi
  else
    print "Developer 目录：未发现 xcode-select"
  fi

  if command_exists xcodebuild; then
    print "Xcode 版本："
    xcodebuild -version 2>/dev/null | sed 's/^/  /'
  else
    print "Xcode 版本：未发现 xcodebuild"
  fi

  print "当前磁盘可用空间：$(disk_available)"
}

show_candidates() {
  print_title "可清理项目占用"
  print "旧模拟器设备数据：$(dir_size "${CORE_SIMULATOR_DIR}/Devices")"
  print "iOS DeviceSupport：$(dir_size "${XCODE_DEVICE_SUPPORT_DIR}")"
  print "SwiftPM 缓存：$(dir_size "${SWIFTPM_CACHE_DIR}")"
  print "CocoaPods Specs 仓库：$(dir_size "${COCOAPODS_REPOS_DIR}")"
  print "Xcode IB Support：$(dir_size "${IB_SUPPORT_DIR}")"
  print "Xcode IB%20Support：$(dir_size "${IB_SUPPORT_ENCODED_DIR}")"
  print "系统级模拟器 runtime：$(dir_size "${SYSTEM_CORE_SIMULATOR_DIR}")（脚本不会清理）"
  print "Metal Toolchain：脚本不会扫描或清理，请在 Xcode 中手动管理"
}

cleanup_unavailable_simulators() {
  print_title "旧模拟器设备数据"

  if ! command_exists xcrun; then
    print "未发现 xcrun，无法检查或清理不可用模拟器设备。"
    record_skipped "旧模拟器设备数据（未发现 xcrun）"
    return 0
  fi

  local unavailable_output=""
  unavailable_output="$(xcrun simctl list devices unavailable 2>&1)"
  local simctl_status=$?

  if [[ ${simctl_status} -ne 0 ]]; then
    print "无法检查不可用模拟器设备："
    print "${unavailable_output}" | sed 's/^/  /'
    record_skipped "旧模拟器设备数据（simctl 检查失败）"
    return 0
  fi

  local unavailable_count
  unavailable_count="$(print "${unavailable_output}" | grep -c "(unavailable" || true)"

  if [[ "${unavailable_count}" -eq 0 ]]; then
    print "未发现不可用模拟器设备。"
    record_skipped "旧模拟器设备数据（无不可用设备）"
    return 0
  fi

  print "发现 ${unavailable_count} 个不可用模拟器设备。"
  print "这些设备通常来自已卸载或已不存在的 simulator runtime。"

  if confirm "确认执行 xcrun simctl delete unavailable 吗？"; then
    xcrun simctl delete unavailable
    local delete_status=$?
    if [[ ${delete_status} -eq 0 ]]; then
      print "旧模拟器设备数据：已请求 simctl 清理。"
      record_cleaned "旧模拟器设备数据"
    else
      print "旧模拟器设备数据：清理失败。"
      record_failed "旧模拟器设备数据"
    fi
  else
    print "旧模拟器设备数据：已跳过。"
    record_skipped "旧模拟器设备数据"
  fi
}

cleanup_device_support() {
  print_title "iOS DeviceSupport"

  if [[ ! -d "${XCODE_DEVICE_SUPPORT_DIR}" ]]; then
    print "未发现 ${XCODE_DEVICE_SUPPORT_DIR}。"
    record_skipped "iOS DeviceSupport（未发现）"
    return 0
  fi

  typeset -a entries
  entries=()
  local item
  for item in "${XCODE_DEVICE_SUPPORT_DIR}"/*(N/); do
    entries+=("${item}")
  done

  if [[ ${#entries[@]} -eq 0 ]]; then
    print "没有可清理的 DeviceSupport 目录。"
    record_skipped "iOS DeviceSupport（为空）"
    return 0
  fi

  print "请选择要删除的 DeviceSupport："
  print "同一设备和系统版本出现多项时，括号中的 Build 号和修改时间可帮助判断新旧。"
  local index=1
  for item in "${entries[@]}"; do
    local item_name="${item:t}"
    print "  ${index}) ${item_name}"
    print "     大小：$(dir_size "${item}")  Build：$(device_support_build "${item_name}")  修改时间：$(modified_time "${item}")"
    ((index++))
  done

  local selection=""
  print ""
  printf "输入编号（可多个，如 1 3）、all 删除全部、none 跳过 [none]: "
  read -r selection
  selection="${selection:-none}"
  selection="${selection:l}"

  if [[ "${selection}" == "none" || "${selection}" == "n" ]]; then
    print "iOS DeviceSupport：已跳过。"
    record_skipped "iOS DeviceSupport"
    return 0
  fi

  typeset -a selected_indexes
  selected_indexes=()

  if [[ "${selection}" == "all" ]]; then
    local i
    for i in {1..${#entries[@]}}; do
      selected_indexes+=("${i}")
    done
  else
    local token
    for token in ${(z)selection}; do
      if [[ "${token}" == <-> && "${token}" -ge 1 && "${token}" -le ${#entries[@]} ]]; then
        selected_indexes+=("${token}")
      else
        print "忽略无效选择：${token}"
      fi
    done
  fi

  if [[ ${#selected_indexes[@]} -eq 0 ]]; then
    print "没有有效选择，已跳过。"
    record_skipped "iOS DeviceSupport（无有效选择）"
    return 0
  fi

  print "将删除以下 DeviceSupport："
  local selected_index
  for selected_index in "${selected_indexes[@]}"; do
    item="${entries[${selected_index}]}"
    print "  - ${item:t}  $(dir_size "${item}")"
  done

  if ! confirm "确认删除以上 DeviceSupport 吗？"; then
    print "iOS DeviceSupport：已跳过。"
    record_skipped "iOS DeviceSupport"
    return 0
  fi

  local deleted_any=0
  local failed_any=0
  for selected_index in "${selected_indexes[@]}"; do
    item="${entries[${selected_index}]}"
    rm -rf -- "${item}"
    if [[ -e "${item}" ]]; then
      print "删除失败：${item:t}"
      failed_any=1
    else
      print "已删除：${item:t}"
      deleted_any=1
    fi
  done

  if [[ ${deleted_any} -eq 1 ]]; then
    record_cleaned "iOS DeviceSupport"
  fi
  if [[ ${failed_any} -eq 1 ]]; then
    record_failed "iOS DeviceSupport（部分失败）"
  fi
}

cleanup_swiftpm_cache() {
  print_title "SwiftPM 缓存"
  remove_path "SwiftPM 缓存" "${SWIFTPM_CACHE_DIR}"
}

cleanup_cocoapods_repos() {
  print_title "CocoaPods Specs 仓库"
  remove_path "CocoaPods Specs 仓库" "${COCOAPODS_REPOS_DIR}"
}

cleanup_xcode_userdata() {
  print_title "Xcode UserData"
  print "脚本只清理可再生的 Interface Builder 支持缓存，不删除整个 UserData。"
  print "这样可以避免影响快捷键、代码片段、主题、Provisioning Profiles 等个人配置。"

  typeset -a ib_paths
  ib_paths=("${IB_SUPPORT_DIR}" "${IB_SUPPORT_ENCODED_DIR}")

  local total_found=0
  local target_path
  for target_path in "${ib_paths[@]}"; do
    if [[ -e "${target_path}" ]]; then
      total_found=1
      print "${target_path}：$(dir_size "${target_path}")"
    else
      print "${target_path}：未发现"
    fi
  done

  if [[ ${total_found} -eq 0 ]]; then
    record_skipped "Xcode UserData IB 缓存（未发现）"
    return 0
  fi

  if ! confirm "确认删除以上 IB Support 缓存吗？"; then
    print "Xcode UserData IB 缓存：已跳过。"
    record_skipped "Xcode UserData IB 缓存"
    return 0
  fi

  local deleted_any=0
  local failed_any=0
  for target_path in "${ib_paths[@]}"; do
    if [[ -e "${target_path}" ]]; then
      rm -rf -- "${target_path}"
      if [[ -e "${target_path}" ]]; then
        print "删除失败：${target_path}"
        failed_any=1
      else
        print "已删除：${target_path}"
        deleted_any=1
      fi
    fi
  done

  if [[ ${deleted_any} -eq 1 ]]; then
    record_cleaned "Xcode UserData IB 缓存"
  fi
  if [[ ${failed_any} -eq 1 ]]; then
    record_failed "Xcode UserData IB 缓存（部分失败）"
  fi
}

show_runtime_notice() {
  print_title "系统级组件"
  print "脚本不会清理 ${SYSTEM_CORE_SIMULATOR_DIR}。"
  print "如需卸载已安装的 simulator runtime，请在 Xcode 中操作："
  print "  Xcode > Settings（或 Preferences）> Platforms"
  print "  选择不需要的 iOS/tvOS/watchOS/visionOS simulator runtime，然后点击删除或卸载。"
  print ""
  print "脚本也不会清理 Metal Toolchain。"
  print "如果 Xcode 里出现多个 Metal Toolchain 版本，请在 Xcode 的 Downloads/Platforms 等管理界面中手动删除。"
}

show_summary() {
  print_title "清理汇总"
  print "清理前磁盘可用空间：${START_AVAILABLE}"
  print "清理后磁盘可用空间：$(disk_available)"

  print ""
  print "已清理："
  if [[ ${#CLEANED_ITEMS[@]} -eq 0 ]]; then
    print "  - 无"
  else
    local item
    for item in "${CLEANED_ITEMS[@]}"; do
      print "  - ${item}"
    done
  fi

  print ""
  print "已跳过："
  if [[ ${#SKIPPED_ITEMS[@]} -eq 0 ]]; then
    print "  - 无"
  else
    local item
    for item in "${SKIPPED_ITEMS[@]}"; do
      print "  - ${item}"
    done
  fi

  print ""
  print "失败："
  if [[ ${#FAILED_ITEMS[@]} -eq 0 ]]; then
    print "  - 无"
  else
    local item
    for item in "${FAILED_ITEMS[@]}"; do
      print "  - ${item}"
    done
  fi
}

main() {
  print "Xcode 清理助手"
  print "所有删除动作都会先询问确认，直接回车默认跳过。"

  check_running_apps

  START_AVAILABLE="$(disk_available)"

  show_environment
  show_candidates
  cleanup_unavailable_simulators
  cleanup_device_support
  cleanup_swiftpm_cache
  cleanup_cocoapods_repos
  cleanup_xcode_userdata
  show_runtime_notice
  show_summary
}

main "$@"
