#!/usr/bin/env python3
"""Send a private owner notification after TestFlight upload success or failure.

Uses only the Python standard library. The Gmail App Password is read from
GitHub Actions Secrets and is never printed or written to disk.
"""
from email.message import EmailMessage
import os
import json
import re
from pathlib import Path
from urllib.request import Request, urlopen
import smtplib
import ssl
import sys


def add_summary(message: str) -> None:
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary_path:
        with open(summary_path, "a", encoding="utf-8") as summary:
            summary.write(message + "\n")


upload_status = os.environ.get("UPLOAD_STATUS", "success").strip().lower()
if upload_status not in ("success", "failed"):
    raise ValueError("UPLOAD_STATUS must be success or failed")

password = os.environ.get("GMAIL_APP_PASSWORD", "").replace(" ", "")
if not password:
    outcome = "upload succeeded" if upload_status == "success" else "upload failed"
    warning = (
        "GMAIL_APP_PASSWORD is not configured; the " + outcome +
        " notification was skipped. Add the repository Actions secret "
        "GMAIL_APP_PASSWORD to enable automatic email."
    )
    print(f"::warning::{warning}")
    add_summary(f"### Email notification skipped\n{warning}")
    sys.exit(0)

sender = os.environ.get("GMAIL_USERNAME", "hypapril@gmail.com")
recipient = os.environ.get("MOMENTS_NOTIFY_EMAIL", "hypapril@gmail.com")
version = os.environ.get("APP_VERSION", "unknown")
build = os.environ.get("BUILD_NUMBER", "unknown")
source_sha = os.environ.get("SOURCE_SHA", "unknown")
source_branch = os.environ.get("SOURCE_BRANCH", "unknown")
run_url = os.environ.get("RUN_URL", "https://github.com/EvieHe/moments/actions")
distribution = os.environ.get("DISTRIBUTION", "internal")

def release_evidence():
    # Frozen request status, not a claim that a red candidate subsequently turned green.
    prefix = "MOMENTS_RELEASE_V1 "
    rows = [line[len(prefix):] for line in Path("TestFlightRequest.txt").read_text().splitlines()
            if line.startswith(prefix)]
    if not rows:
        return "CI 状态未记录", "无对应结果", source_sha, "未记录", "未记录"
    try:
        item = json.loads(rows[-1])
        source = item["source"]
        batch = item["batch"]
        stage = item["stage"]
        state = item["ci_state"]
        run = item["ci_run"]
        if not re.fullmatch(r"[0-9a-f]{40}", source):
            raise ValueError("invalid source")
        if not re.fullmatch(r"[A-Za-z0-9._-]{1,80}", batch) or stage not in ("initial","first_green","repair-diagnostic"):
            raise ValueError("invalid release identity")
        if state not in ("failed","pending","not_run","passed"):
            raise ValueError("invalid state")
        if run is not None and (type(run) is not int or run <= 0):
            raise ValueError("invalid run")
        link = f"https://github.com/EvieHe/moments/actions/runs/{run}" if run else "未运行"
        if state == "passed":
            # Independently verify green at exact integration source. A build-only
            # success or a skipped gate never qualifies as a passed test run.
            token = os.environ.get("CI_API_TOKEN","")
            if not token or not run:
                return "CI 结果待核实", "缺少可核实的通过证据", source, batch, link
            root = f"https://api.github.com/repos/EvieHe/moments/actions/runs/{run}"
            def get(url):
                request = Request(url, headers={"Authorization":"Bearer "+token,"Accept":"application/vnd.github+json"})
                with urlopen(request, timeout=15) as response:
                    return json.load(response)
            info = get(root)
            jobs = get(root+"/jobs?per_page=100")["jobs"]
            gate = [j for j in jobs if j.get("conclusion")=="success" and j.get("name") in (
                "Parallel checkpoint gate (not full release)", "Full regression gate and verified simulator app")]
            if info.get("head_sha")==source and info.get("head_branch")==source_branch and info.get("conclusion")=="success" and gate:
                scope = "全量" if any(j["name"].startswith("Full regression") for j in gate) else "定向"
                return "已通过 CI 测试（"+scope+"）", "对应源代码测试门禁已验证", source, batch, link
            return "CI 结果待核实", "未核实对应 SHA 的成功测试门禁", source, batch, link
        label, detail = {
            "failed": ("CI 有失败项", "继续修复并复验"),
            "pending": ("CI 未确认全量通过", "个人快速诊断包；Release 安全回归与全量 CI 异步执行，尚未确认通过" if os.environ.get("RELEASE_KIND") == "diagnostic-async" else "定向验证范围见下方模块说明"),
            "not_run": ("CI 尚未运行", "这是个人诊断包，不代表测试通过"),
        }[state]
        return label, detail, source, batch, link
    except Exception as exc:
        # Do not expose secrets, response bodies, or abort a completed upload.
        print("::warning::CI evidence unavailable: "+type(exc).__name__)
        return "CI 结果待核实", "无法核实 CI 证据", source_sha, "未核实", "未核实"

def module_notes(request_text, expected_source):
    """Read the frozen, source-bound owner acceptance notes; never invent changes."""
    prefix = "MOMENTS_RELEASE_V1 "
    rows = [line[len(prefix):] for line in request_text.splitlines() if line.startswith(prefix)]
    fallback = "本版模块更新/验收清单尚未记录；研发 Agent 将按实际版本补发，不以旧版清单代替。"
    try:
        item = json.loads(rows[-1])
        if item.get("source") != expected_source or not re.fullmatch(r"[0-9a-f]{40}", expected_source):
            return fallback
        modules = item.get("modules")
        if not isinstance(modules, list) or not 1 <= len(modules) <= 8:
            return fallback
        result = []
        seen = set()
        for module in modules:
            values = [module[k] for k in ("name", "change", "check")]
            if any(not isinstance(v, str) or not v.strip() or len(v) > limit
                   or any(ord(c) < 32 or ord(c) == 127 for c in v)
                   for v, limit in zip(values, (30, 120, 160))):
                return fallback
            name, change, check = (v.strip() for v in values)
            if name in seen:
                return fallback
            seen.add(name)
            result.append(f"【{name}】更新：{change}\n验收：{check}")
        return "\n\n".join(result)
    except (ValueError, TypeError, KeyError, IndexError, AttributeError):
        return fallback


ci_label, ci_detail, integration_sha, batch, ci_link = release_evidence()
failure_stage = os.environ.get("FAILURE_STAGE", "Archive / signing / upload")
if upload_status == "success":
    try:
        notes = module_notes(Path("TestFlightRequest.txt").read_text(encoding="utf-8"), integration_sha)
    except OSError:
        notes = "本版验收清单缺失；研发 Agent 需按实际版本补发。"
    subject = f"[Moments TestFlight] {version} ({build}) · {ci_label}"
    body = f"""墨漫 Moments {version} ({build}) 已成功上传 TestFlight（{distribution}）。
CI：{ci_label} — {ci_detail}
当前状态：上传成功，但仍需 Apple 处理、出口合规及测试组确认；请收到精确版本的 ready-to-test 通知后安装。

本次更新与真机验收（按模块）
{notes}

批次：{batch} · 源码：{integration_sha}
CI：{ci_link}
发布：{run_url}
— Moments
"""
else:
    subject = f"[Moments TestFlight] {version} ({build}) · 上传失败"
    body = f"""墨漫 Moments {version} ({build}) 本次 TestFlight 上传失败，未产生新的可安装版本。
失败阶段：{failure_stage}
CI：{ci_label} — {ci_detail}
源码：{source_sha} · 分支：{source_branch}
请查看本次 Action 日志中的首个真实错误；签名/证书/Provisioning Profile 问题需先核实可复用资产，不要盲目重试或撤销证书。

发布任务：{run_url}
批次：{batch} · 集成源：{integration_sha}
CI：{ci_link}
— Moments
"""

message = EmailMessage()
message["From"] = sender
message["To"] = recipient
message["Subject"] = subject
message.set_content(body)

try:
    context = ssl.create_default_context()
    with smtplib.SMTP_SSL("smtp.gmail.com", 465, context=context, timeout=30) as smtp:
        smtp.login(sender, password)
        smtp.send_message(message)
except Exception as exc:  # Never mask the actual upload outcome.
    safe_error = type(exc).__name__
    if upload_status == "failed":
        warning = f"TestFlight upload failed; failure email notification also failed: {safe_error}"
        summary = f"### Failure notification failed\nUpload failed; Gmail notification failed: {safe_error}"
    else:
        warning = f"TestFlight upload succeeded, but Gmail notification failed: {safe_error}"
        summary = f"### Email notification failed\nUpload succeeded; Gmail notification failed: {safe_error}"
    print(f"::warning::{warning}")
    add_summary(summary)
    sys.exit(0)

print(f"Owner notification sent to {recipient}.")
add_summary(f"### Email notification sent\nSent TestFlight upload details to {recipient}.")
