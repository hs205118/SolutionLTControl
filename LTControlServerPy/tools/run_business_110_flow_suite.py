# 修改时间：2026-06-01  修改原因：生成并执行110条服务端业务流程测试（含中转、支付、卡密、WPF到服务端关键链路）并输出可追溯报告
import json
import subprocess
import sys
import time
from pathlib import Path
from typing import List, Dict

ROOT = Path(__file__).resolve().parents[1]
TEST_FILES = [
    "tests/test_auth.py",
    "tests/test_device_registry.py",
    "tests/test_entitlement.py",
    "tests/test_permissions.py",
    "tests/test_membership_payment_security.py",
    "tests/test_membership_sync_workflow.py",
    "tests/test_relay_ingest.py",
    "tests/test_dashboard.py",
]

REPORT_DIR = ROOT / "logs" / "business_110_suite"
REPORT_DIR.mkdir(parents=True, exist_ok=True)


def run_cmd(args: List[str], timeout: int | None = None) -> subprocess.CompletedProcess:
    return subprocess.run(
        args,
        cwd=str(ROOT),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
    )


def collect_nodeids() -> List[str]:
    cmd = [sys.executable, "-m", "pytest", "--collect-only", "-q", *TEST_FILES]
    proc = run_cmd(cmd)
    if proc.returncode != 0:
        raise RuntimeError(f"collect failed: {proc.stderr}\n{proc.stdout}")

    nodeids: List[str] = []
    for line in proc.stdout.splitlines():
        t = line.strip()
        if t.startswith("tests/") and "::" in t:
            nodeids.append(t)

    # 去重并保持顺序
    seen = set()
    unique_nodeids = []
    for n in nodeids:
        if n not in seen:
            seen.add(n)
            unique_nodeids.append(n)
    return unique_nodeids


def classify_case(nodeid: str) -> str:
    if "relay_ingest" in nodeid:
        return "中转设备上传与安全"
    if "membership_payment_security" in nodeid:
        return "会员支付安全与回调"
    if "membership_sync_workflow" in nodeid:
        return "会员激活与同步全流程"
    if "permissions" in nodeid:
        return "共享授权与撤销链路"
    if "entitlement" in nodeid:
        return "激活码与授权接口"
    if "device_registry" in nodeid:
        return "设备注册与绑定"
    if "dashboard" in nodeid:
        return "看板与WPF桥接链路"
    if "auth" in nodeid:
        return "鉴权与登录态"
    return "通用业务链路"


def build_steps(nodeid: str) -> List[str]:
    base_steps = [
        "初始化测试上下文（注册用户、准备token/管理员会话、准备设备或订单基础数据）。",
        f"执行目标接口链路：{nodeid}。",
        "校验返回码、业务标记（Success/flag）与关键状态变更（数据库/列表/权限/状态机）。",
    ]
    if "relay" in nodeid:
        base_steps.append("构造中转协议帧+HMAC签名并上报，校验防重放/时间窗/帧校验。")
    if "membership" in nodeid or "billing" in nodeid:
        base_steps.append("模拟支付或激活行为，验证会员状态与订单/卡密幂等及安全约束。")
    if "dashboard" in nodeid:
        base_steps.append("验证WPF桥接页面或用户流接口在登录态/过期态下的呈现与访问策略。")
    return base_steps


def build_points(nodeid: str) -> List[str]:
    points = [
        "接口返回语义正确（状态码、错误码、消息）。",
        "权限边界正确（owner/shared/admin/anonymous）。",
        "关键数据一致性正确（列表展示、状态字段、幂等性）。",
    ]
    if "relay" in nodeid:
        points.append("中转设备安全校验正确（签名、时间戳、重放、非法帧）。")
    if "payment" in nodeid or "billing" in nodeid:
        points.append("支付回调/订单状态机正确（不重复激活、不越权、不接受过期订单）。")
    if "share" in nodeid or "permission" in nodeid:
        points.append("共享邀请接受/拒绝/撤回/解除链路正确。")
    return points


def write_catalog(nodeids: List[str]) -> Path:
    path = REPORT_DIR / "business_110_test_catalog.md"
    lines: List[str] = []
    lines.append("# 服务端业务110流程测试清单")
    lines.append("")
    lines.append("- 修改时间：2026-06-01")
    lines.append("- 修改原因：为会员管理、用户数据、中转设备、WPF到服务端链路提供逐条可执行测试台账")
    lines.append(f"- 总用例数：{len(nodeids)}")
    lines.append("")

    for i, nodeid in enumerate(nodeids, start=1):
        cid = f"BIZ-{i:03d}"
        lines.append(f"## {cid} {nodeid}")
        lines.append(f"- 类别：{classify_case(nodeid)}")
        lines.append("- 步骤：")
        for step in build_steps(nodeid):
            lines.append(f"  - {step}")
        lines.append("- 测试点：")
        for p in build_points(nodeid):
            lines.append(f"  - {p}")
        lines.append("- 预期：用例执行通过，且关键业务状态符合断言。")
        lines.append("")

    path.write_text("\n".join(lines), encoding="utf-8")
    return path


def run_cases(nodeids: List[str]) -> Dict[str, object]:
    results = []
    failed = 0
    for i, nodeid in enumerate(nodeids, start=1):
        start = time.time()
        timeout_hit = False
        try:
            proc = run_cmd([sys.executable, "-m", "pytest", nodeid, "-q"], timeout=120)
        except subprocess.TimeoutExpired as exc:
            timeout_hit = True
            stdout = (exc.stdout or "")
            stderr = (exc.stderr or "")
            proc = subprocess.CompletedProcess(
                args=exc.cmd,
                returncode=124,
                stdout=stdout,
                stderr=stderr,
            )
        duration = round(time.time() - start, 3)
        ok = proc.returncode == 0
        if not ok:
            failed += 1

        results.append(
            {
                "case_id": f"BIZ-{i:03d}",
                "nodeid": nodeid,
                "category": classify_case(nodeid),
                "passed": ok,
                "timeout": timeout_hit,
                "duration_sec": duration,
                "stdout_tail": "\n".join(proc.stdout.splitlines()[-20:]),
                "stderr_tail": "\n".join(proc.stderr.splitlines()[-20:]),
            }
        )

    summary = {
        "total": len(nodeids),
        "passed": len(nodeids) - failed,
        "failed": failed,
        "generated_at": time.strftime("%Y-%m-%d %H:%M:%S"),
        "results": results,
    }
    return summary


def write_result(summary: Dict[str, object]) -> Path:
    json_path = REPORT_DIR / "business_110_result.json"
    json_path.write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")

    md_path = REPORT_DIR / "business_110_result.md"
    lines = [
        "# 服务端业务110流程执行结果",
        "",
        f"- 总数：{summary['total']}",
        f"- 通过：{summary['passed']}",
        f"- 失败：{summary['failed']}",
        f"- 生成时间：{summary['generated_at']}",
        "",
        "## 明细",
        "",
    ]
    for item in summary["results"]:
        status = "PASS" if item["passed"] else "FAIL"
        if item.get("timeout"):
            status = "TIMEOUT"
        lines.append(f"- {item['case_id']} {status} {item['nodeid']} ({item['duration_sec']}s)")
        if not item["passed"]:
            if item["stdout_tail"]:
                lines.append("  - stdout_tail:")
                for line in str(item["stdout_tail"]).splitlines():
                    lines.append(f"    - {line}")
            if item["stderr_tail"]:
                lines.append("  - stderr_tail:")
                for line in str(item["stderr_tail"]).splitlines():
                    lines.append(f"    - {line}")
    md_path.write_text("\n".join(lines), encoding="utf-8")
    return md_path


def main() -> int:
    nodeids = collect_nodeids()
    if len(nodeids) < 100:
        print(f"[ERROR] 业务用例不足100条，当前仅{len(nodeids)}条")
        return 2

    catalog = write_catalog(nodeids)
    summary = run_cases(nodeids)
    result_md = write_result(summary)

    print(f"[INFO] catalog: {catalog}")
    print(f"[INFO] result:  {result_md}")
    print(f"[INFO] total={summary['total']} passed={summary['passed']} failed={summary['failed']}")
    return 0 if summary["failed"] == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
